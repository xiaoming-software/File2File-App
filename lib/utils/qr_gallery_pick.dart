import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Pick a photo and decode QR payload(s). Returns null if canceled / none / dialog dismissed.
///
/// When the image contains multiple QR codes, shows a chooser dialog.
Future<String?> pickQrRawFromGallery({
  required BuildContext context,
  required MobileScannerController controller,
  required void Function(String message) tip,
}) async {
  final image = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (image == null) return null;

  BarcodeCapture? capture;
  try {
    capture = await controller.analyzeImage(
      image.path,
      formats: const [BarcodeFormat.qrCode],
    );
  } catch (_) {
    tip('未识别到二维码'.tr);
    return null;
  }

  final raws = <String>[];
  final seen = <String>{};
  for (final barcode in capture?.barcodes ?? const <Barcode>[]) {
    final raw = barcode.rawValue?.trim();
    if (raw == null || raw.isEmpty) continue;
    if (seen.add(raw)) raws.add(raw);
  }

  if (raws.isEmpty) {
    tip('未识别到二维码'.tr);
    return null;
  }
  if (raws.length == 1) return raws.first;
  if (!context.mounted) return null;

  return showDialog<String>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text('图片中有多个二维码'.tr),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: raws.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final raw = raws[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _previewQrRaw(raw),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
                subtitle: Text(
                  '${'二维码'.tr} ${i + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(raw),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('取消'.tr),
          ),
        ],
      );
    },
  );
}

String _previewQrRaw(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length <= 72) return text;
  return '${text.substring(0, 72)}…';
}
