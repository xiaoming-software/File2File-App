import 'dart:async';

import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/chat_models.dart';
import '../services/auth_controller.dart';
import '../services/chat_controller.dart';
import '../theme/app_theme.dart';
import '../utils/app_snack.dart';
import '../utils/webrpc_qr.dart';
import '../utils/ecosystem_links.dart';
import '../widgets/connection_form_sheet.dart';
import '../widgets/eco_link_row.dart';
import 'chat_screen.dart';
import 'peer_qr_enlarge_screen.dart';
import 'peer_qr_scan_screen.dart';

class SessionsTab extends StatelessWidget {
  const SessionsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    final account = context.watch<AuthController>().account;
    final token = account?.token ?? '';
    final passphrase = account?.passphrase ?? '';

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'sessions-tab-fab',
        onPressed: () => _showCreate(context),
        icon: const Icon(Icons.add),
        label: Text('新建会话'.tr),
      ),
      body: chat.loading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: _MyConnectionCard(
                      token: token,
                      passphrase: passphrase,
                    ),
                  ),
                ),
                if (chat.sessions.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Empty(onCreate: () => _showCreate(context)),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
                    sliver: SliverList.separated(
                      itemCount: chat.sessions.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final session = chat.sessions[index];
                        return _SessionTile(
                          session: session,
                          onOpen: () {
                            chat.selectSession(session.id);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ChatScreen(sessionId: session.id),
                              ),
                            );
                          },
                          onMenu: (action) =>
                              _onMenu(context, session, action),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }

  /// Fire-and-forget: menu closes immediately; list shows「连接中…」via session.connecting.
  void _connectChat(BuildContext context, ChatSession session) {
    if (session.connecting || session.connected) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    unawaited(() async {
      try {
        await chat.healAfterForeground(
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
    final result = await showModalBottomSheet<_CreateResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _CreateSessionSheet(),
    );
    if (result == null || !context.mounted) return;
    final chat = context.read<ChatController>();
    try {
      final session = await chat.createSession(
        peerToken: result.peerToken,
        peerPass: result.peerPass,
        remark: result.remark,
      );
      if (result.connectNow) {
        _connectChat(context, session);
      }
      if (!context.mounted) return;
      chat.selectSession(session.id);
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ChatScreen(sessionId: session.id)),
      );
    } catch (e) {
      if (!context.mounted) return;
      showAppSnack(context, e, fallback: '连接失败，请重试'.tr);
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    ChatSession session,
    String action,
  ) async {
    final chat = context.read<ChatController>();
    switch (action) {
      case 'connect':
        _connectChat(context, session);
      case 'disconnect':
        await chat.disconnect(session);
      case 'remark':
        await _editMeta(context, session);
      case 'clear':
        final ok = await _confirm(context, '清空聊天内容？会话本身会保留。'.tr);
        if (ok) await chat.clearChat(session);
      case 'delete':
        final ok = await _confirm(context, '删除该会话及本地聊天记录？'.tr);
        if (ok) await chat.deleteSession(session);
    }
  }

  Future<void> _editMeta(BuildContext context, ChatSession session) async {
    final result = await showDialog<_EditMetaResult>(
      context: context,
      builder: (ctx) => _EditSessionMetaDialog(
        initialRemark: session.remark,
        initialPeerPass: session.peerPass,
      ),
    );
    if (result == null || !context.mounted) return;
    await context.read<ChatController>().updateSessionMeta(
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
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('取消'.tr)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('确定'.tr)),
        ],
      ),
    );
    return ok == true;
  }
}

class _MyConnectionCard extends StatelessWidget {
  const _MyConnectionCard({
    required this.token,
    required this.passphrase,
  });

  final String token;
  final String passphrase;

  String get _bundle {
    final passLine = passphrase.isEmpty ? '（未设置）'.tr : passphrase;
    return AppL10n.current.fill(r'Token：$token\n认证口令：$passLine', {r'$token': token, r'$passLine': passLine});
  }

  Future<void> _copy(BuildContext context, String value, String tip) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tip),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  String _ellipsize(String text, {int head = 10, int tail = 4}) {
    if (text.length <= head + tail + 1) return text;
    return '${text.substring(0, head)}…${text.substring(text.length - tail)}';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '我的连接信息'.tr,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                  ),
                ),
                TextButton.icon(
                  onPressed: token.isEmpty
                      ? null
                      : () => _copy(context, _bundle, '已复制 Token 和口令'.tr),
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: Text('复制全部'.tr),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '发给对方即可连你（不含 Token 密码）'.tr,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.ink.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _CopyRow(
                        label: 'Token',
                        value: token.isEmpty ? '—' : _ellipsize(token),
                        dimmed: token.isEmpty,
                        onCopy: () => _copy(
                          context,
                          token,
                          token.isEmpty ? 'Token 为空'.tr : '已复制 Token'.tr,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _CopyRow(
                        label: '口令'.tr,
                        value: passphrase.isEmpty
                            ? '未设置'.tr
                            : _ellipsize(passphrase, head: 8, tail: 2),
                        dimmed: passphrase.isEmpty,
                        onCopy: () => _copy(
                          context,
                          passphrase,
                          passphrase.isEmpty ? '已复制空口令'.tr : '已复制认证口令'.tr,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _MyPeerQrThumb(
                  token: token,
                  passphrase: passphrase,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MyPeerQrThumb extends StatelessWidget {
  const _MyPeerQrThumb({
    required this.token,
    required this.passphrase,
  });

  final String token;
  final String passphrase;

  bool get _ready => token.isNotEmpty && passphrase.trim().isNotEmpty;

  void _open(BuildContext context) {
    if (!_ready) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请先设置认证口令后再生成二维码'.tr)),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PeerQrEnlargeScreen(
          token: token,
          permission: passphrase,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payload = _ready
        ? encodePeerQr(token: token, permission: passphrase)
        : null;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 86,
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _ready
                  ? AppTheme.accent.withValues(alpha: 0.28)
                  : AppTheme.ink.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 72,
                height: 72,
                child: _ready
                    ? QrImageView(
                        data: payload!,
                        version: QrVersions.auto,
                        size: 72,
                        padding: EdgeInsets.zero,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: Color(0xFF0B6E4F),
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: Color(0xFF12241C),
                        ),
                      )
                    : ColoredBox(
                        color: AppTheme.mist.withValues(alpha: 0.85),
                        child: Center(
                          child: Icon(
                            Icons.qr_code_2_rounded,
                            size: 34,
                            color: AppTheme.ink.withValues(alpha: 0.28),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                _ready ? '点开扫码'.tr : '先设口令'.tr,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _ready
                      ? AppTheme.accent
                      : AppTheme.ink.withValues(alpha: 0.38),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
    this.dimmed = false,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.mist.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onCopy,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink.withValues(alpha: 0.5),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: dimmed
                        ? AppTheme.ink.withValues(alpha: 0.35)
                        : AppTheme.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: '复制'.tr,
                onPressed: onCopy,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.copy_outlined,
                  size: 18,
                  color: AppTheme.accent.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, size: 56, color: AppTheme.accent.withValues(alpha: 0.8)),
            const SizedBox(height: 16),
            Text(
              '还没有会话'.tr,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              '添加对方 Token 与认证口令后即可文字聊天、传文件。连电脑请使用 File2File-Desktop。'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.65)),
            ),
            EcoLinkRow(
              text: '桌面端开源仓库：'.tr,
              linkLabel: '打开 File2File-Desktop GitHub'.tr,
              uri: EcosystemLinks.desktopRepo,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text('新建会话'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.onOpen,
    required this.onMenu,
  });

  final ChatSession session;
  final VoidCallback onOpen;
  final void Function(String action) onMenu;

  @override
  Widget build(BuildContext context) {
    final last = session.lastMessage;
    String preview = '暂无消息'.tr;
    if (last != null) {
      if (last.kind == ChatMsgKind.text) {
        preview = last.content;
      } else {
        preview = '[${last.title.isEmpty ? last.kind.name : last.title}]';
      }
    }

    return Material(
      color: Colors.white.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Badge(
                isLabelVisible: session.unreadCount > 0,
                label: Text(
                  session.unreadCount > 99 ? '99+' : '${session.unreadCount}',
                ),
                child: _Avatar(
                  connected: session.connected,
                  connecting: session.connecting,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.ink.withValues(alpha: 0.55),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      session.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: session.connected
                            ? AppTheme.accent
                            : AppTheme.ink.withValues(alpha: 0.4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: onMenu,
                itemBuilder: (ctx) => [
                  if (!session.connected)
                    PopupMenuItem(value: 'connect', child: Text('连接'.tr)),
                  if (session.connected)
                    PopupMenuItem(value: 'disconnect', child: Text('断开连接'.tr)),
                  PopupMenuItem(value: 'remark', child: Text('备注 / 口令'.tr)),
                  PopupMenuItem(value: 'clear', child: Text('清空内容'.tr)),
                  PopupMenuItem(value: 'delete', child: Text('删除会话'.tr)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.connected, required this.connecting});
  final bool connected;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final color = connecting
        ? Colors.orange
        : connected
            ? AppTheme.accent
            : AppTheme.ink.withValues(alpha: 0.25);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        connecting ? Icons.sync : Icons.chat_bubble_rounded,
        color: color,
      ),
    );
  }
}

class _EditMetaResult {
  const _EditMetaResult({required this.remark, required this.peerPass});
  final String remark;
  final String peerPass;
}

class _EditSessionMetaDialog extends StatefulWidget {
  const _EditSessionMetaDialog({
    required this.initialRemark,
    required this.initialPeerPass,
  });

  final String initialRemark;
  final String initialPeerPass;

  @override
  State<_EditSessionMetaDialog> createState() => _EditSessionMetaDialogState();
}

class _EditSessionMetaDialogState extends State<_EditSessionMetaDialog> {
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
      title: Text('会话设置'.tr),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _remark,
              decoration: InputDecoration(labelText: '备注名'.tr),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pass,
              decoration: InputDecoration(labelText: '对方认证口令'.tr),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'.tr),
        ),
        FilledButton(
          onPressed: _save,
          child: Text('保存'.tr),
        ),
      ],
    );
  }

  void _save() {
    Navigator.pop(
      context,
      _EditMetaResult(remark: _remark.text, peerPass: _pass.text),
    );
  }
}

class _CreateResult {
  const _CreateResult({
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

class _CreateSessionSheet extends StatefulWidget {
  const _CreateSessionSheet();

  @override
  State<_CreateSessionSheet> createState() => _CreateSessionSheetState();
}

class _CreateSessionSheetState extends State<_CreateSessionSheet> {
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
      SnackBar(content: Text('已填入对方 Token 与口令'.tr)),
    );
  }

  void _submit() {
    final token = _token.text.trim();
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请填写对方 Token'.tr)),
      );
      return;
    }
    Navigator.pop(
      context,
      _CreateResult(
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
      icon: Icons.chat_bubble_rounded,
      title: '新建会话'.tr,
      subtitle: '可连接另一台手机 App，或电脑上的 File2File-Desktop'.tr,
      primaryLabel: _connectNow ? '创建并连接'.tr : '创建'.tr,
      onPrimary: _submit,
      children: [
        EcoLinkRow(
          text: '还没有电脑端？下载并运行 File2File-Desktop：'.tr,
          linkLabel: '打开 File2File-Desktop GitHub'.tr,
          uri: EcosystemLinks.desktopRepo,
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
          label: '对方 Token'.tr,
          controller: _token,
          hint: '粘贴对方的 Token'.tr,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        FormFieldBlock(
          label: '对方认证口令'.tr,
          controller: _pass,
          hint: '对方未设置则可留空'.tr,
          optional: true,
          textInputAction: TextInputAction.next,
        ),
        FormFieldBlock(
          label: '备注名'.tr,
          controller: _remark,
          hint: '例如：家里电脑'.tr,
          optional: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) {},
        ),
        ConnectNowToggle(
          value: _connectNow,
          onChanged: (v) => setState(() => _connectNow = v),
          subtitle: '创建后立刻发起会话连接'.tr,
        ),
      ],
    );
  }
}
