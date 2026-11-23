import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_service.dart';
import '../utils/admin_access.dart';

Future<void> showReleaseShareDialog(BuildContext context) async {
  if (!AdminAccess.isAdmin(ApiService.currentUser)) return;
  final config = await ApiService().fetchAppConfig();
  if (!context.mounted) return;
  final url = (config['latestApkUrl'] ?? config['updateUrl'] ?? '').toString();
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('لا يوجد ملف منشور متاح للمشاركة بعد.')),
    );
    return;
  }
  final message =
      'أكاديمية الدرون — الإصدار ${config['latestVersion'] ?? ''}\n$url';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('مشاركة تنزيل التطبيق'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'رابط مباشر لأحدث ملف APK. مشاركته مستقلة عن سياسة تحديث الأعضاء.',
          ),
          const SizedBox(height: 12),
          SelectableText(url, textDirection: TextDirection.ltr),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إغلاق'),
        ),
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('نسخ الرابط'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (dialogContext.mounted) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('نُسخ رابط التنزيل')),
              );
            }
          },
        ),
        Builder(
          builder: (buttonContext) => FilledButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('مشاركة'),
            onPressed: () async {
              try {
                final box = buttonContext.findRenderObject() as RenderBox;
                await SharePlus.instance.share(
                  ShareParams(
                    text: message,
                    sharePositionOrigin:
                        box.localToGlobal(Offset.zero) & box.size,
                  ),
                );
              } catch (_) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('تعذرت المشاركة؛ يمكنك نسخ الرابط.'),
                    ),
                  );
                }
              }
            },
          ),
        ),
      ],
    ),
  );
}
