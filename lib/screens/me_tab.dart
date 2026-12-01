import 'package:file2file/l10n/app_l10n.dart';
import 'package:file2file/l10n/locale_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/auth_controller.dart';
import '../services/chat_controller.dart';
import '../services/drive_controller.dart';
import '../theme/app_theme.dart';
import '../utils/ecosystem_links.dart';
import 'ecosystem_screen.dart';

/// 底部导航「我的」：账号凭证、续费、语言、生态、退出。
class MeTab extends StatefulWidget {
  const MeTab({super.key});

  @override
  State<MeTab> createState() => _MeTabState();
}

class _MeTabState extends State<MeTab> {
  bool _obscurePortalPassword = true;
  bool _obscureTokenPassword = true;
  bool _refreshing = false;

  Future<void> _copy(String label, String value) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppL10n.current.fill(r'已复制{label}', {r'{label}': label}),
        ),
      ),
    );
  }

  Future<void> _renew() async {
    final auth = context.read<AuthController>();
    try {
      final tip = await auth.openRenewOrManageTokens();
      if (!mounted) return;
      if (tip != null && tip.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tip)));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? '无法打开续费页面'.tr)),
      );
    }
  }

  Future<void> _refreshExpiry() async {
    final auth = context.read<AuthController>();
    if (!auth.hasPortalCredentials) return;
    setState(() => _refreshing = true);
    try {
      await auth.refreshTokenExpiry(silent: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已更新过期时间'.tr)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? '刷新失败'.tr)),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _logout() async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('退出登录'.tr),
        content: Text('是否同时忘记本机保存的该账号？'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('仅退出'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('退出并忘记'.tr),
          ),
        ],
      ),
    );
    if (clear == null || !mounted) return;
    final auth = context.read<AuthController>();
    final chat = context.read<ChatController>();
    final drive = context.read<DriveController>();
    await drive.unbind();
    await chat.unbind();
    await auth.logout(clearSaved: clear);
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除账号与本机数据'.tr),
        content: Text(
          '将作废当前 webrpc 设备 Token（之后无法再用该 Token 登录），'.tr
          + r'并清除本机保存的账号、会话与网盘缓存。\n\n'.tr
          + '此操作不可撤销。webrpc 控制台邮箱账号不会一并删除；'.tr
          + '如需处理请前往 webrpc.cn。'.tr,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('确认删除'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final auth = context.read<AuthController>();
    try {
      await auth.deleteAccountAndLocalData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('账号已删除，本机数据已清除'.tr)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage ?? '删除失败，请稍后重试'.tr)),
      );
    }
  }

  String _formatExpiry(int expireMs, int? days) {
    if (expireMs <= 0) {
      return '未知（可点下方刷新，或前往 webrpc 查看）'.tr;
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(expireMs);
    final formatted =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (days == null) return formatted;
    if (days <= 0) {
      return AppL10n.current.fill(r'{date}（已过期）', {r'{date}': formatted});
    }
    return AppL10n.current.fill(
      r'{date}（剩余 {days} 天）',
      {r'{date}': formatted, r'{days}': '$days'},
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final localeCtrl = context.watch<LocaleController>();
    final account = auth.account;
    final email = (account?.email ?? '').trim();
    final portalPassword = (account?.portalPassword ?? '').trim();
    final hasPortal = auth.hasPortalCredentials;
    final deviceToken = (account?.token ?? '').trim();
    final devicePassword = (account?.password ?? '').trim();

    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _Card(
            title: 'webrpc 控制台账号'.tr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '账号与 Token 在 webrpc.cn 维护。以下凭证仅保存在本机，仅本 App 可读。'.tr,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppTheme.ink.withValues(alpha: 0.62),
                  ),
                ),
                const SizedBox(height: 12),
                if (hasPortal) ...[
                  _SecretRow(
                    label: '登录账号（邮箱）'.tr,
                    value: email,
                    obscure: false,
                    onCopy: () => _copy('登录账号'.tr, email),
                  ),
                  const SizedBox(height: 10),
                  _SecretRow(
                    label: '登录密码'.tr,
                    value: portalPassword,
                    obscure: _obscurePortalPassword,
                    onToggleObscure: () => setState(
                      () => _obscurePortalPassword = !_obscurePortalPassword,
                    ),
                    onCopy: () => _copy('登录密码'.tr, portalPassword),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '本机未保存 webrpc 控制台邮箱/密码。一键注册后请直接设置口令登录（不要清除本机账号）。续费时需手动登录 webrpc.cn。'
                          .tr,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: AppTheme.ink.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _SecretRow(
                  label: 'Token 过期时间'.tr,
                  value: _formatExpiry(
                    auth.tokenExpireTimeMs,
                    auth.tokenDaysRemaining,
                  ),
                  obscure: false,
                  mono: false,
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: auth.busy ? null : _renew,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text('前往 webrpc 续费 / 管理 Token'.tr),
                ),
                if (hasPortal) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed:
                        (_refreshing || auth.busy) ? null : _refreshExpiry,
                    icon: _refreshing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 18),
                    label: Text('刷新过期时间'.tr),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            title: '设备 Token（连 webrpc 网络）'.tr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SecretRow(
                  label: 'Token'.tr,
                  value: deviceToken,
                  obscure: false,
                  onCopy: () => _copy('Token'.tr, deviceToken),
                ),
                const SizedBox(height: 10),
                _SecretRow(
                  label: 'Token 密码'.tr,
                  value: devicePassword,
                  obscure: _obscureTokenPassword,
                  onToggleObscure: () => setState(
                    () => _obscureTokenPassword = !_obscureTokenPassword,
                  ),
                  onCopy: () => _copy('Token 密码'.tr, devicePassword),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            title: '语言'.tr,
            child: Column(
              children: [
                for (final item in [
                  (AppLanguagePreference.system, '跟随系统'.tr),
                  (AppLanguagePreference.zh, '中文'),
                  (AppLanguagePreference.en, 'English'),
                ])
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.$2),
                    trailing: localeCtrl.preference == item.$1
                        ? const Icon(Icons.check, color: AppTheme.accent)
                        : null,
                    onTap: () => localeCtrl.setPreference(item.$1),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            title: '更多'.tr,
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.apps_outlined),
                  title: Text('生态与下载'.tr),
                  subtitle: Text('webrpc / Desktop / 网盘 / App 仓库'.tr),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const EcosystemScreen(),
                      ),
                    );
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.public),
                  title: Text('打开 webrpc 官网'.tr),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => EcosystemLinks.open(EcosystemLinks.webrpcHome),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: auth.busy ? null : _logout,
            icon: const Icon(Icons.logout),
            label: Text('退出登录'.tr),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: auth.busy ? null : _deleteAccount,
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text('删除账号与本机数据'.tr),
          ),
        ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _SecretRow extends StatelessWidget {
  const _SecretRow({
    required this.label,
    required this.value,
    required this.obscure,
    this.mono = true,
    this.onToggleObscure,
    this.onCopy,
  });

  final String label;
  final String value;
  final bool obscure;
  final bool mono;
  final VoidCallback? onToggleObscure;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final display = obscure
        ? '•' * (value.isEmpty ? 8 : value.length.clamp(8, 24))
        : (value.isEmpty ? '—' : value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                display,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.ink,
                  fontFamily: mono ? 'Menlo' : null,
                  height: 1.3,
                ),
              ),
            ),
            if (onToggleObscure != null)
              IconButton(
                tooltip: obscure ? '显示密码'.tr : '隐藏密码'.tr,
                onPressed: onToggleObscure,
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            if (onCopy != null)
              IconButton(
                tooltip: '复制'.tr,
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
          ],
        ),
      ],
    );
  }
}
