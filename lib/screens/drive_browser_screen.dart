import 'dart:async';

import 'package:file2file/l10n/app_l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/drive_models.dart';
import '../models/nas_file_kind.dart';
import '../services/auth_controller.dart';
import '../services/drive_controller.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../widgets/nas_entry_leading.dart';
import '../widgets/nas_storage_header.dart';
import '../widgets/token_renew_banner.dart';
import 'drive_move_screen.dart';
import 'drive_preview_screen.dart';
import 'drive_tasks_screen.dart';

class DriveBrowserScreen extends StatefulWidget {
  const DriveBrowserScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<DriveBrowserScreen> createState() => _DriveBrowserScreenState();
}

class _DriveBrowserScreenState extends State<DriveBrowserScreen>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _selectMode = false;
  bool _gridMode = false;
  final Set<String> _selected = {};
  final _searchCtrl = TextEditingController();
  final _picker = ImagePicker();
  Timer? _scrollIdleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Stale「已连接」+ empty list (session timeout) — heal once on open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_healAfterForeground(onlyIfStale: true));
    });
  }

  @override
  void dispose() {
    _scrollIdleTimer?.cancel();
    try {
      context.read<DriveController>().setThumbScrollPaused(false);
    } catch (_) {}
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onBrowseScroll(ScrollNotification n) {
    if (n is! ScrollStartNotification &&
        n is! ScrollUpdateNotification &&
        n is! OverscrollNotification) {
      return;
    }
    final drive = context.read<DriveController>();
    drive.setThumbScrollPaused(true);
    _scrollIdleTimer?.cancel();
    _scrollIdleTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      context.read<DriveController>().setThumbScrollPaused(false);
    });
  }

  Widget _wrapScrollPause(Widget child) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        _onBrowseScroll(n);
        return false;
      },
      child: child,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_healAfterForeground());
    }
  }

  /// After switch-app / lock / session timeout: soft probe, then reconnect NAS.
  /// Escalates to full webrpc Login when needed (keeps HomeShell).
  Future<void> _healAfterForeground({bool onlyIfStale = false}) async {
    if (!mounted) return;
    final drive = context.read<DriveController>();
    final auth = context.read<AuthController>();
    final session = drive.sessionById(widget.sessionId);
    if (session == null) return;
    // Open-screen: only when「已连接」but list empty (avoid 5s probe every visit).
    if (onlyIfStale && !(session.connected && session.entries.isEmpty)) {
      return;
    }
    try {
      await drive.healAfterForeground(
        session,
        ensureWebrpc: ({bool forceRelogin = false}) =>
            auth.ensureWebrpcAlive(forceRelogin: forceRelogin),
      );
    } catch (e) {
      if (mounted) showAppSnack(context, e, fallback: '恢复连接失败，请重试'.tr);
    }
  }

  DriveSession? _session(DriveController drive) =>
      drive.sessionById(widget.sessionId);

  /// Connect / repair: always go through heal (auto webrpc Login if dropped).
  /// Does not set screen-wide `_busy` — uses session.connecting + top banner.
  Future<void> _ensureConnected(DriveSession session) async {
    if (session.connecting) return;
    final auth = context.read<AuthController>();
    final drive = context.read<DriveController>();
    try {
      await drive.healAfterForeground(
        session,
        ensureWebrpc: ({bool forceRelogin = false}) =>
            auth.ensureWebrpcAlive(forceRelogin: forceRelogin),
      );
      if (!session.connected) {
        final tip = session.connectError.isNotEmpty
            ? session.connectError
            : '连接失败，请重试'.tr;
        if (mounted) showAppSnack(context, tip);
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(
          context,
          session.connectError.isNotEmpty ? session.connectError : e,
          fallback: '连接失败，请重试'.tr,
        );
      }
    }
  }

  void _toggleSelect(String name) {
    setState(() {
      if (_selected.contains(name)) {
        _selected.remove(name);
      } else {
        _selected.add(name);
      }
      if (_selected.isEmpty) _selectMode = false;
    });
  }

  Future<void> _openEntry(DriveSession session, NasEntry entry) async {
    final drive = context.read<DriveController>();
    if (entry.isDir) {
      try {
        await drive.listPath(
          session,
          joinNasPath(session.currentPath, entry.name),
        );
      } catch (e) {
        if (mounted) {
          showAppSnack(context, e);
        }
      }
      return;
    }
    if (entry.previewKind != DrivePreviewKind.none) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DrivePreviewScreen(
            sessionId: session.id,
            entry: entry,
            remoteDir: session.currentPath,
          ),
        ),
      );
      return;
    }
    // Non-previewable: offer download via sheet
    await _showItemActions(session, entry);
  }

  Future<void> _showItemActions(DriveSession session, NasEntry entry) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(entry.name),
              subtitle: Text(entry.isDir ? '文件夹'.tr : formatBytes(entry.size)),
            ),
            if (!entry.isDir)
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text('下载'.tr),
                onTap: () => Navigator.pop(ctx, 'download'),
              ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text('重命名'.tr),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline),
              title: Text('移动'.tr),
              onTap: () => Navigator.pop(ctx, 'move'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
              title: Text('删除'.tr, style: TextStyle(color: Colors.red.shade700)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    await _runAction(session, [entry.name], action, entry: entry);
  }

  Future<void> _runAction(
    DriveSession session,
    List<String> names,
    String action, {
    NasEntry? entry,
  }) async {
    final drive = context.read<DriveController>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await _ensureConnected(session);
      if (!mounted) return;
      switch (action) {
        case 'download':
          final entries = names
              .map((n) {
                for (final e in session.entries) {
                  if (e.name == n) return e;
                }
                return NasEntry(name: n, isDir: false, size: entry?.size ?? 0);
              })
              .where((e) => !e.isDir)
              .toList();
          drive.enqueueDownloads(session, entries);
          final mediaCount = entries
              .where((e) =>
                  e.previewKind == DrivePreviewKind.image ||
                  e.previewKind == DrivePreviewKind.video)
              .length;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                mediaCount > 0
                    ? AppL10n.current.fill(
                        r'已加入下载（${entries.length}），图片/视频将保存到相册',
                        {r'${entries.length}': '${entries.length}'},
                      )
                    : AppL10n.current.fill(
                        r'已加入下载队列（${entries.length}）',
                        {r'${entries.length}': '${entries.length}'},
                      ),
              ),
            ),
          );
        case 'rename':
          if (names.length != 1) return;
          final next = await _promptName('重命名'.tr, names.first);
          if (next == null || next.trim().isEmpty || !mounted) return;
          await drive.rename(session, name: names.first, newName: next.trim());
        case 'delete':
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              content: Text(AppL10n.current.fill(r'删除 ${names.length} 项？不可恢复。', {r'${names.length}': '${names.length}'})),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('取消'.tr),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('删除'.tr),
                ),
              ],
            ),
          );
          if (ok == true && mounted) {
            await drive.deleteNames(session, names);
          }
        case 'move':
          if (!mounted) return;
          final moved = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => DriveMoveScreen(
                sessionId: session.id,
                names: names,
              ),
            ),
          );
          if (moved == true && mounted) {
            messenger.showSnackBar(
              SnackBar(content: Text('移动完成'.tr)),
            );
          }
        case 'preview':
          if (!mounted) return;
          if (entry != null && entry.previewKind != DrivePreviewKind.none) {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DrivePreviewScreen(
                  sessionId: session.id,
                  entry: entry,
                  remoteDir: session.currentPath,
                ),
              ),
            );
          }
      }
      if (_selectMode && mounted) {
        setState(() {
          _selected.clear();
          _selectMode = false;
        });
      }
    } catch (e) {
      showAppSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _promptName(String title, String initial) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => _NamePromptDialog(title: title, initial: initial),
    );
  }

  Future<void> _createFolder(DriveSession session) async {
    final name = await _promptName('新建文件夹'.tr, '');
    if (name == null || name.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<DriveController>().createFolder(session, name.trim());
    } catch (e) {
      if (mounted) {
        showAppSnack(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadMenu(DriveSession session) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('相册（可多选）'.tr),
              onTap: () => Navigator.pop(ctx, 'album'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text('选择文件'.tr),
              onTap: () => Navigator.pop(ctx, 'files'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final drive = context.read<DriveController>();
    setState(() => _busy = true);
    try {
      await _ensureConnected(session);
      final paths = <String>[];
      if (action == 'album') {
        final media = await _picker.pickMultipleMedia();
        for (final m in media) {
          paths.add(m.path);
        }
      } else {
        final files = await FilePicker.pickFiles();
        for (final f in files) {
          final path = f.path;
          if (path != null) paths.add(path);
        }
      }
      if (paths.isEmpty) return;
      drive.enqueueUploads(session, paths);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppL10n.current.fill(r'已加入上传队列（${paths.length}）', {r'${paths.length}': '${paths.length}'}))),
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onSearch(DriveSession session, String kw) async {
    try {
      await context.read<DriveController>().search(session, kw);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, e);
      }
    }
  }

  Future<void> _openSearchHit(DriveSession session, NasSearchHit hit) async {
    final drive = context.read<DriveController>();
    drive.clearSearch(session);
    _searchCtrl.clear();
    await drive.listPath(session, hit.filePath);
    if (hit.isDir) return;
    NasEntry? entry;
    for (final e in session.entries) {
      if (e.name == hit.name) {
        entry = e;
        break;
      }
    }
    entry ??= NasEntry(name: hit.name, isDir: false);
    if (!mounted) return;
    if (entry.previewKind != DrivePreviewKind.none) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DrivePreviewScreen(
            sessionId: session.id,
            entry: entry!,
            remoteDir: hit.filePath,
          ),
        ),
      );
    } else {
      await _showItemActions(session, entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drive = context.watch<DriveController>();
    final session = _session(drive);
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: Text('网盘'.tr)),
        body: Center(child: Text('会话不存在'.tr)),
      );
    }

    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    final searching = session.searchKeyword.isNotEmpty || session.searching;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.displayTitle, style: const TextStyle(fontSize: 17)),
            Text(
              session.connected ? '已连接'.tr : '未连接'.tr,
              style: TextStyle(
                fontSize: 12,
                color: session.connected ? const Color(0xFF2E7D32) : Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          if (_selectMode) ...[
            IconButton(
              tooltip: '下载'.tr,
              onPressed: _selected.isEmpty || _busy
                  ? null
                  : () => _runAction(session, _selected.toList(), 'download'),
              icon: const Icon(Icons.download_outlined),
            ),
            IconButton(
              tooltip: '移动'.tr,
              onPressed: _selected.isEmpty || _busy
                  ? null
                  : () => _runAction(session, _selected.toList(), 'move'),
              icon: const Icon(Icons.drive_file_move_outline),
            ),
            IconButton(
              tooltip: '删除'.tr,
              onPressed: _selected.isEmpty || _busy
                  ? null
                  : () => _runAction(session, _selected.toList(), 'delete'),
              icon: const Icon(Icons.delete_outline),
            ),
            IconButton(
              tooltip: '取消多选'.tr,
              onPressed: () => setState(() {
                _selectMode = false;
                _selected.clear();
              }),
              icon: const Icon(Icons.close),
            ),
          ] else ...[
            IconButton(
              tooltip: _gridMode ? '列表'.tr : '网格'.tr,
              onPressed: !session.connected
                  ? null
                  : () => setState(() => _gridMode = !_gridMode),
              icon: Icon(_gridMode ? Icons.view_list_rounded : Icons.grid_view_rounded),
            ),
            IconButton(
              tooltip: '多选'.tr,
              onPressed: !session.connected
                  ? null
                  : () => setState(() => _selectMode = true),
              icon: const Icon(Icons.checklist),
            ),
            IconButton(
              tooltip: '任务'.tr,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DriveTasksScreen(sessionId: session.id),
                  ),
                );
              },
              icon: Badge(
                isLabelVisible: session.activeTaskCount > 0,
                label: Text('${session.activeTaskCount}'),
                child: const Icon(Icons.swap_vert_circle_outlined),
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'connect':
                    await _ensureConnected(session);
                  case 'disconnect':
                    await drive.disconnect(session);
                  case 'mkdir':
                    await _createFolder(session);
                  case 'upload':
                    await _uploadMenu(session);
                  case 'refresh':
                    await drive.refresh(session);
                }
              },
              itemBuilder: (ctx) => [
                if (!session.connected)
                  PopupMenuItem(value: 'connect', child: Text('连接'.tr)),
                if (session.connected)
                  PopupMenuItem(value: 'disconnect', child: Text('断开'.tr)),
                PopupMenuItem(value: 'refresh', child: Text('刷新'.tr)),
                PopupMenuItem(value: 'mkdir', child: Text('新建文件夹'.tr)),
                PopupMenuItem(value: 'upload', child: Text('上传'.tr)),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: session.connected && !_selectMode
          ? FloatingActionButton(
              heroTag: 'drive-browser-upload-fab',
              onPressed: _busy ? null : () => _uploadMenu(session),
              child: const Icon(Icons.upload),
            )
          : null,
      body: Column(
        children: [
          const TokenRenewBanner(),
          Expanded(
            child: !session.connected
                ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (session.connecting ||
                        context.watch<AuthController>().webrpcRecovering) ...[
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.watch<AuthController>().webrpcRecovering
                            ? '正在恢复账号连接…'.tr
                            : '正在连接网盘…'.tr,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.ink.withValues(alpha: 0.65),
                        ),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => unawaited(_ensureConnected(session)),
                        icon: const Icon(Icons.link),
                        label: Text('连接网盘'.tr),
                      ),
                      if (session.connectError.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          session.connectError,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      if (session.nasInfo != null) ...[
                        NasStorageHeader(info: session.nasInfo!),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: '搜索全盘'.tr,
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: AppTheme.ink.withValues(alpha: 0.4),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
                            ),
                            suffixIcon: _searchCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.clear_rounded, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      drive.clearSearch(session);
                                      setState(() {});
                                    },
                                  ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.92),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: AppTheme.accent.withValues(alpha: 0.45),
                                width: 1.5,
                              ),
                            ),
                          ),
                          style: const TextStyle(fontSize: 14),
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (v) => _onSearch(session, v),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Material(
                  color: Colors.white.withValues(alpha: 0.55),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '上级目录'.tr,
                          onPressed:
                              session.currentPath == '/' || session.listing
                              ? null
                              : () => drive.goUp(session),
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                        Expanded(
                          child: Text(
                            session.currentPath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              color: AppTheme.ink.withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                        if (session.listing || session.searching)
                          const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (searching)
                  Expanded(child: _buildSearch(session))
                else
                  Expanded(child: _buildList(session, dateFmt)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearch(DriveSession session) {
    if (session.searchError.isNotEmpty) {
      return Center(child: Text(session.searchError));
    }
    if (session.searching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (session.searchHits.isEmpty) {
      return Center(
        child: Text(
          '无结果'.tr,
          style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.45)),
        ),
      );
    }
    return ListView.separated(
      itemCount: session.searchHits.length + (session.searchTruncated ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        if (session.searchTruncated && index == session.searchHits.length) {
          return ListTile(
            title: Text('结果过多，已截断'.tr, style: TextStyle(fontSize: 13)),
          );
        }
        final hit = session.searchHits[index];
        final asEntry = NasEntry(name: hit.name, isDir: hit.isDir);
        return ListTile(
          leading: NasEntryLeading(
            sessionId: session.id,
            entry: asEntry,
            remoteDir: hit.filePath,
            size: 44,
          ),
          title: Text(hit.name),
          subtitle: Text(hit.filePath),
          onTap: () => _openSearchHit(session, hit),
        );
      },
    );
  }

  Widget _buildList(DriveSession session, DateFormat dateFmt) {
    if (session.listError.isNotEmpty) {
      return Center(child: Text(session.listError));
    }
    if (session.entries.isEmpty && !session.listing) {
      return Center(
        child: Text(
          '此目录为空'.tr,
          style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.45)),
        ),
      );
    }
    if (_gridMode) {
      return _buildGrid(session, dateFmt);
    }
    return _wrapScrollPause(
      ListView.separated(
        itemCount: session.entries.length,
        // Smaller cache = fewer offscreen Image.file decodes while flinging.
        cacheExtent: 240,
        addAutomaticKeepAlives: false,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final entry = session.entries[index];
          final selected = _selected.contains(entry.name);
          final kind = classifyNasName(entry.name, isDir: entry.isDir);
          final subtitle = entry.isDir
              ? kind.label
              : [
                  kind.label,
                  formatBytes(entry.size),
                  if (entry.lastDateMs > 0)
                    dateFmt.format(
                      DateTime.fromMillisecondsSinceEpoch(entry.lastDateMs),
                    ),
                ].join(' · ');
          return ListTile(
            selected: selected,
            leading: _selectMode
                ? Checkbox(
                    value: selected,
                    onChanged: (_) => _toggleSelect(entry.name),
                  )
                : NasEntryLeading(
                    sessionId: session.id,
                    entry: entry,
                    remoteDir: session.currentPath,
                    size: 44,
                  ),
            title: Text(entry.name),
            subtitle: Text(subtitle),
            trailing: entry.isDir ? const Icon(Icons.chevron_right) : null,
            onTap: _busy
                ? null
                : () {
                    if (_selectMode) {
                      _toggleSelect(entry.name);
                    } else {
                      _openEntry(session, entry);
                    }
                  },
            onLongPress: _busy
                ? null
                : () {
                    if (_selectMode) {
                      _toggleSelect(entry.name);
                    } else {
                      _showItemActions(session, entry);
                    }
                  },
          );
        },
      ),
    );
  }

  Widget _buildGrid(DriveSession session, DateFormat dateFmt) {
    return _wrapScrollPause(
      GridView.builder(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 88),
      cacheExtent: 240,
      addAutomaticKeepAlives: false,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.78,
      ),
      itemCount: session.entries.length,
      itemBuilder: (context, index) {
        final entry = session.entries[index];
        final selected = _selected.contains(entry.name);
        final kind = classifyNasName(entry.name, isDir: entry.isDir);
        return Material(
          color: selected
              ? AppTheme.accent.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _busy
                ? null
                : () {
                    if (_selectMode) {
                      _toggleSelect(entry.name);
                    } else {
                      _openEntry(session, entry);
                    }
                  },
            onLongPress: _busy
                ? null
                : () {
                    if (_selectMode) {
                      _toggleSelect(entry.name);
                    } else {
                      _showItemActions(session, entry);
                    }
                  },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        NasEntryLeading(
                          sessionId: session.id,
                          entry: entry,
                          remoteDir: session.currentPath,
                          size: 72,
                        ),
                        if (_selectMode)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Icon(
                              selected
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              size: 22,
                              color: selected
                                  ? AppTheme.accent
                                  : AppTheme.ink.withValues(alpha: 0.35),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    entry.isDir ? kind.label : formatBytes(entry.size),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.ink.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
    );
  }
}

class _NamePromptDialog extends StatefulWidget {
  const _NamePromptDialog({required this.title, required this.initial});
  final String title;
  final String initial;

  @override
  State<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends State<_NamePromptDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(border: OutlineInputBorder()),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: Text('确定'.tr),
        ),
      ],
    );
  }
}
