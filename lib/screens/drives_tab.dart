import 'dart:async';

import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/drive_models.dart';
import '../services/auth_controller.dart';
import '../services/drive_controller.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../utils/webrpc_qr.dart';
import '../utils/ecosystem_links.dart';
import '../widgets/connection_form_sheet.dart';
import '../widgets/eco_link_row.dart';
import 'drive_browser_screen.dart';
import 'peer_qr_scan_screen.dart';

class DrivesTab extends StatelessWidget {
  const DrivesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final drive = context.watch<DriveController>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'drives-tab-fab',
        onPressed: () => _showCreate(context),
        icon: const Icon(Icons.add),
        label: Text('新建网盘'.tr),
      ),
      body: drive.loading
          ? const Center(child: CircularProgressIndicator())
          : drive.sessions.isEmpty
              ? _Empty(onCreate: () => _showCreate(context))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  itemCount: drive.sessions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final session = drive.sessions[index];
                    return _DriveTile(
                      session: session,
                      onOpen: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                DriveBrowserScreen(sessionId: session.id),
                          ),
                        );
                      },
                      onMenu: (action) => _onMenu(context, session, action),
                    );
                  },
                ),
    );
  }

  void _connectDrive(BuildContext context, DriveSession session) {
    if (session.connecting || session.connected) return;
    final auth = context.read<AuthController>();
    final drive = context.read<DriveController>();
    unawaited(() async {
      try {
        await drive.healAfterForeground(
          session,
          ensureWebrpc: ({bool forceRelogin = false}) =>
              auth.ensureWebrpcAlive(forceRelogin: forceRelogin),
        );
        if (!session.connected && context.mounted) {
          showAppSnack(
            context,
            session.connectError.isNotEmpty
                ? session.connectError
                : '连接失败，请重试'.tr,
          );
        }
      } catch (e) {
        if (context.mounted) {
          showAppSnack(
            context,
            session.connectError.isNotEmpty ? session.connectError : e,
            fallback: '连接失败，请重试'.tr,
          );
        }
      }
    }());
  }

  Future<void> _showCreate(BuildContext context) async {
    final result = await showModalBottomSheet<_CreateDriveResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _CreateDriveSheet(),
    );
    if (result == null || !context.mounted) return;
    final drive = context.read<DriveController>();
    try {
      final session = await drive.createSession(
        peerToken: result.peerToken,
        peerPass: result.peerPass,
        remark: result.remark,
      );
      if (result.connectNow) {
        _connectDrive(context, session);
      }
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DriveBrowserScreen(sessionId: session.id),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, e, fallback: '连接失败，请重试'.tr);
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    DriveSession session,
    String action,
  ) async {
    final drive = context.read<DriveController>();
    switch (action) {
      case 'connect':
        _connectDrive(context, session);
      case 'disconnect':
        await drive.disconnect(session);
      case 'remark':
        await _editMeta(context, session);
      case 'delete':
        final ok = await _confirm(context, '删除该网盘会话？本地下载缓存也会清除。'.tr);
        if (ok) await drive.deleteSession(session);
    }
  }

  Future<void> _editMeta(BuildContext context, DriveSession session) async {
    final result = await showDialog<_EditDriveMetaResult>(
      context: context,
      builder: (ctx) => _EditDriveMetaDialog(
        initialRemark: session.remark,
        initialPeerPass: session.peerPass,
      ),
    );
    if (result == null || !context.mounted) return;
    await context.read<DriveController>().updateMeta(
          session,
          remark: result.remark,
          peerPass: result.peerPass,
        );
  }

  Future<bool> _confirm(BuildContext context, String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('确定'.tr),
          ),
        ],
      ),
    );
    return ok == true;
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_outlined, size: 56, color: AppTheme.accent),
            const SizedBox(height: 16),
            Text(
              '还没有网盘'.tr,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              '远端需先安装并运行 mywebdisk-server，再用其 Token 与口令连接（须与登录 Token 不同）'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.55)),
            ),
            EcoLinkRow(
              text: '服务端开源仓库与启动说明：'.tr,
              linkLabel: '打开 mywebdisk GitHub'.tr,
              uri: EcosystemLinks.mywebdiskRepo,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text('新建网盘'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _DriveTile extends StatelessWidget {
  const _DriveTile({
    required this.session,
    required this.onOpen,
    required this.onMenu,
  });

  final DriveSession session;
  final VoidCallback onOpen;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final statusColor = session.connected
        ? const Color(0xFF2E7D32)
        : session.connecting
            ? Colors.orange
            : AppTheme.ink.withValues(alpha: 0.35);
    final statusText = session.connected
        ? '已连接'.tr
        : session.connecting
            ? '连接中…'.tr
            : '未连接'.tr;

    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                child: Icon(Icons.cloud, color: AppTheme.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.displayTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusText,
                      style: TextStyle(color: statusColor, fontSize: 12.5),
                    ),
                    if (session.connectError.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        session.connectError,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: onMenu,
                itemBuilder: (ctx) => [
                  if (!session.connected)
                    PopupMenuItem(value: 'connect', child: Text('连接'.tr)),
                  if (session.connected)
                    PopupMenuItem(value: 'disconnect', child: Text('断开'.tr)),
                  PopupMenuItem(value: 'remark', child: Text('备注/口令'.tr)),
                  PopupMenuItem(value: 'delete', child: Text('删除'.tr)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateDriveResult {
  const _CreateDriveResult({
    required this.peerToken,
    required this.peerPass,
    required this.remark,
    required this.connectNow,
  });
  final String peerToken;
  final String peerPass;
  final String remark;
  final bool connectNow;
}

class _CreateDriveSheet extends StatefulWidget {
  const _CreateDriveSheet();

  @override
  State<_CreateDriveSheet> createState() => _CreateDriveSheetState();
}

class _CreateDriveSheetState extends State<_CreateDriveSheet> {
  final _token = TextEditingController();
  final _pass = TextEditingController();
  final _remark = TextEditingController();
  bool _connectNow = true;

  @override
  void dispose() {
    _token.dispose();
    _pass.dispose();
    _remark.dispose();
    super.dispose();
  }

  Future<void> _scanPeerQr() async {
    final result = await Navigator.of(context).push<PeerQrCredentials>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const PeerQrScanScreen(),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _token.text = result.token;
      _pass.text = result.permission;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已填入网盘 Token 与口令'.tr)),
    );
  }

  void _submit() {
    final token = _token.text.trim();
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请填写网盘 Token'.tr)),
      );
      return;
    }
    Navigator.pop(
      context,
      _CreateDriveResult(
        peerToken: token,
        peerPass: _pass.text.trim(),
        remark: _remark.text.trim(),
        connectNow: _connectNow,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ConnectionFormSheet(
      icon: Icons.cloud_rounded,
      title: '新建网盘'.tr,
      subtitle: '先在电脑运行 mywebdisk-server，再扫码或填写其 Token（须与登录 Token 不同）'.tr,
      primaryLabel: _connectNow ? '创建并连接'.tr : '创建'.tr,
      onPrimary: _submit,
      children: [
        EcoLinkRow(
          text: '还不了解服务端？查看安装与启动说明：'.tr,
          linkLabel: '打开 mywebdisk GitHub'.tr,
          uri: EcosystemLinks.mywebdiskRepo,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _scanPeerQr,
          icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
          label: Text('扫一扫填入'.tr),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.accent,
            side: BorderSide(color: AppTheme.accent.withValues(alpha: 0.35)),
            minimumSize: const Size.fromHeight(44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FormFieldBlock(
          label: '网盘 Token'.tr,
          controller: _token,
          hint: '粘贴服务器 Token'.tr,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        FormFieldBlock(
          label: '网盘口令'.tr,
          controller: _pass,
          hint: '对应 --permission 口令'.tr,
          helper: '与服务器启动参数中的 permission 一致'.tr,
          textInputAction: TextInputAction.next,
        ),
        FormFieldBlock(
          label: '备注名'.tr,
          controller: _remark,
          hint: '例如：办公室 NAS'.tr,
          optional: true,
          textInputAction: TextInputAction.done,
        ),
        ConnectNowToggle(
          value: _connectNow,
          onChanged: (v) => setState(() => _connectNow = v),
          subtitle: '创建后立刻连接并打开目录'.tr,
        ),
      ],
    );
  }
}

class _EditDriveMetaResult {
  const _EditDriveMetaResult({required this.remark, required this.peerPass});
  final String remark;
  final String peerPass;
}

class _EditDriveMetaDialog extends StatefulWidget {
  const _EditDriveMetaDialog({
    required this.initialRemark,
    required this.initialPeerPass,
  });
  final String initialRemark;
  final String initialPeerPass;

  @override
  State<_EditDriveMetaDialog> createState() => _EditDriveMetaDialogState();
}

class _EditDriveMetaDialogState extends State<_EditDriveMetaDialog> {
  late final TextEditingController _remark;
  late final TextEditingController _pass;

  @override
  void initState() {
    super.initState();
    _remark = TextEditingController(text: widget.initialRemark);
    _pass = TextEditingController(text: widget.initialPeerPass);
  }

  @override
  void dispose() {
    _remark.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('备注 / 口令'.tr),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _remark,
            decoration: InputDecoration(labelText: '备注'.tr),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pass,
            decoration: InputDecoration(labelText: '网盘口令'.tr),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _EditDriveMetaResult(
              remark: _remark.text,
              peerPass: _pass.text,
            ),
          ),
          child: Text('保存'.tr),
        ),
      ],
    );
  }
}
