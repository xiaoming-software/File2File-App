import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/ecosystem_links.dart';

/// 集中展示 File2File 生态：webrpc / App / Desktop / mywebdisk。
class EcosystemScreen extends StatelessWidget {
  const EcosystemScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    final ok = await EcosystemLinks.open(uri);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法打开浏览器'.tr)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.mist,
      appBar: AppBar(title: Text('生态与下载'.tr)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(
            'File2File 基于 webrpc。Token 在官网管理；电脑端与网盘服务端均为开源项目。'.tr,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: AppTheme.ink.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 14),
          _EcoTile(
            icon: Icons.hub_outlined,
            title: 'webrpc',
            subtitle: 'Token 领取、续费与控制台管理'.tr,
            onTap: () => _open(context, EcosystemLinks.webrpcHome),
          ),
          _EcoTile(
            icon: Icons.phone_android,
            title: 'File2File-App',
            subtitle: '本手机客户端开源仓库；安卓可从 Releases 下载 APK'.tr,
            onTap: () => _open(context, EcosystemLinks.appRepo),
            secondaryLabel: '打开 Releases'.tr,
            onSecondary: () => _open(context, EcosystemLinks.appReleases),
          ),
          _EcoTile(
            icon: Icons.desktop_windows_outlined,
            title: 'File2File-Desktop',
            subtitle: 'Windows / macOS / Linux 桌面端，与手机互通聊天与传文件'.tr,
            onTap: () => _open(context, EcosystemLinks.desktopRepo),
          ),
          _EcoTile(
            icon: Icons.dns_outlined,
            title: 'mywebdisk-server',
            subtitle: '自建个人网盘服务端；在存放文件的电脑上运行后再用本 App 连接'.tr,
            onTap: () => _open(context, EcosystemLinks.mywebdiskRepo),
          ),
        ],
      ),
    );
  }
}

class _EcoTile extends StatelessWidget {
  const _EcoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppTheme.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: AppTheme.ink.withValues(alpha: 0.58),
                        ),
                      ),
                      if (secondaryLabel != null && onSecondary != null) ...[
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: onSecondary,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            foregroundColor: AppTheme.accent,
                          ),
                          child: Text(secondaryLabel!),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new,
                  size: 18,
                  color: AppTheme.ink.withValues(alpha: 0.35),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
