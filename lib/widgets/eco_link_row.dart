import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/ecosystem_links.dart';

/// 表单/空态里可点的 GitHub / 官网说明行。
class EcoLinkRow extends StatelessWidget {
  const EcoLinkRow({
    super.key,
    required this.text,
    required this.linkLabel,
    required this.uri,
  });

  final String text;
  final String linkLabel;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: AppTheme.ink.withValues(alpha: 0.55),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                final ok = await EcosystemLinks.open(uri);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('无法打开浏览器'.tr)),
                  );
                }
              },
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                foregroundColor: AppTheme.accent,
              ),
              child: Text(
                linkLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
