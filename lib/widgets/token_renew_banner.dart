import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_controller.dart';

/// 首页 / 会话 / 网盘顶部：Token 剩余 ≤3 天或已过期时的续费横幅。
class TokenRenewBanner extends StatelessWidget {
  const TokenRenewBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (!auth.shouldShowRenewBanner) return const SizedBox.shrink();

    final days = auth.tokenDaysRemaining ?? 0;
    final expired = auth.isTokenExpired;
    final expireMs = auth.tokenExpireTimeMs;
    final dateLabel = expireMs > 0
        ? _formatDate(DateTime.fromMillisecondsSinceEpoch(expireMs))
        : '—';

    final message = expired
        ? AppL10n.current.fill(
            r'试用/套餐已于 {date} 过期，续费后可继续使用。',
            {r'{date}': dateLabel},
          )
        : AppL10n.current.fill(
            r'Token 将于 {date} 过期（剩余 {days} 天），请及时续费。',
            {
              r'{date}': dateLabel,
              r'{days}': '${days < 1 ? 1 : days}',
            },
          );

    return Material(
      color: expired ? const Color(0xFFC62828) : const Color(0xFFE65100),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              expired ? Icons.error_outline : Icons.schedule,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(width: 6),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.18),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: auth.busy
                  ? null
                  : () async {
                      try {
                        final tip = await auth.openRenewOrManageTokens();
                        if (!context.mounted) return;
                        if (tip != null && tip.isNotEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(tip)),
                          );
                        }
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              auth.errorMessage ?? '无法打开续费页面'.tr,
                            ),
                          ),
                        );
                      }
                    },
              child: Text(
                '续费'.tr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}
