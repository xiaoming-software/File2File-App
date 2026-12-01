import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/auth_controller.dart';
import '../theme/app_theme.dart';
import '../utils/ecosystem_links.dart';

/// 账号中心：展示 Portal 登录账号/密码、过期时间，并跳转 webrpc 续费。
class AccountCenterScreen extends StatefulWidget {
  const AccountCenterScreen({super.key});

  @override
  State<AccountCenterScreen> createState() => _AccountCenterScreenState();
}

class _AccountCenterScreenState extends State<AccountCenterScreen> {
  bool _obscurePassword = true;
  bool _refreshing = false;

  Future<void> _copy(String label, String value) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppL10n.current.fill(r'已复制{label}', {r'{label}': label}))),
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final account = auth.account;
    final email = (account?.email ?? '').trim();
    final portalPassword = (account?.portalPassword ?? '').trim();
    final hasPortal = auth.hasPortalCredentials;
    final expireMs = auth.tokenExpireTimeMs;
    final days = auth.tokenDaysRemaining;

    String expiryText;
    if (expireMs <= 0) {
      expiryText = '未知（可点下方刷新，或前往 webrpc 查看）'.tr;
    } else {
      final dt = DateTime.fromMillisecondsSinceEpoch(expireMs);
      final formatted =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      if (days == null) {
        expiryText = formatted;
      } else if (days <= 0) {
        expiryText = AppL10n.current.fill(r'{date}（已过期）', {r'{date}': formatted});
      } else {
        expiryText = AppL10n.current.fill(
          r'{date}（剩余 {days} 天）',
          {r'{date}': formatted, r'{days}': '$days'},
        );
      }
    }

    return Scaffold(
      backgroundColor: AppTheme.mist,
      appBar: AppBar(
        title: Text('账号中心'.tr),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _SectionCard(
            title: 'webrpc 账号'.tr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '账号与 Token 在 webrpc.cn 维护管理；本页凭证仅保存在本机，仅本 App 可读写。'.tr,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppTheme.ink.withValues(alpha: 0.62),
                  ),
                ),
                const SizedBox(height: 14),
                if (hasPortal) ...[
                  _LabeledValue(
                    label: '登录账号'.tr,
                    value: email,
                    onCopy: () => _copy('登录账号'.tr, email),
                  ),
                  const SizedBox(height: 12),
                  _LabeledValue(
                    label: '登录密码'.tr,
                    value: portalPassword,
                    obscure: _obscurePassword,
                    trailing: IconButton(
                      tooltip: _obscurePassword ? '显示密码'.tr : '隐藏密码'.tr,
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                    onCopy: () => _copy('登录密码'.tr, portalPassword),
                  ),
                ] else ...[
                  Text(
                    '当前为手动 Token 登录，未绑定 webrpc 控制台账号。续费请自行登录 webrpc.cn。'.tr,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: AppTheme.ink.withValues(alpha: 0.7),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _LabeledValue(
                  label: 'Token 过期时间'.tr,
                  value: expiryText,
                  mono: false,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: auth.busy ? null : _renew,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text('前往 webrpc 续费 / 管理 Token'.tr),
                ),
                if (hasPortal) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: (_refreshing || auth.busy) ? null : _refreshExpiry,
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
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => EcosystemLinks.open(EcosystemLinks.webrpcHome),
                  child: Text('打开 webrpc 官网'.tr),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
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

class _LabeledValue extends StatelessWidget {
  const _LabeledValue({
    required this.label,
    required this.value,
    this.obscure = false,
    this.mono = true,
    this.trailing,
    this.onCopy,
  });

  final String label;
  final String value;
  final bool obscure;
  final bool mono;
  final Widget? trailing;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final display = obscure ? '•' * (value.isEmpty ? 8 : value.length.clamp(8, 24)) : value;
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
        const SizedBox(height: 6),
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
            if (trailing != null) trailing!,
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
