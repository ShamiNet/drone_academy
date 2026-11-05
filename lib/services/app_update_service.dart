// lib/services/app_update_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppUpdateService {
  static Future<void> checkAppUpdate(
    BuildContext context, {
    bool silent = true,
  }) async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = packageInfo.version;

      final configDoc = await FirebaseFirestore.instance
          .collection('app_status')
          .doc('config')
          .get();
      if (!configDoc.exists) {
        if (!silent && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('لا توجد إعدادات تحديث مُعرّفة حاليًا.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      final data = configDoc.data() ?? {};
      final String latestVersion = (data['latestVersion'] ?? currentVersion)
          .toString();
      final String apkUrl = (data['updateUrl'] ?? '').toString();
      final bool forceUpdate = data['updateRequired'] == true;
      final bool hasNewVersion =
          data['hasNewVersion'] == true ||
          _isVersionGreater(latestVersion, currentVersion);

      String notes =
          data['updateMessage'] ?? 'تحسينات جديدة وتحديثات أمنية للنظام.';
      if (data['releaseLog'] is Map) {
        final releaseLog = Map<String, dynamic>.from(data['releaseLog']);
        final highlights = releaseLog['highlights'];
        if (highlights is List && highlights.isNotEmpty) {
          notes = highlights.map((e) => '• $e').join('\n');
        }
      }

      if (hasNewVersion && apkUrl.isNotEmpty && context.mounted) {
        _showUpdateDialog(
          context: context,
          latestVersion: latestVersion,
          apkUrl: apkUrl,
          releaseNotes: notes,
          forceUpdate: forceUpdate,
        );
      } else if (!silent && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أنت تستخدم أحدث إصدار من التطبيق بالفعل.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint("❌ [UPDATE_CHECK] خطأ في فحص التحديث: $e");
      if (!silent && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر التحقق من التحديثات.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  static bool _isVersionGreater(String newVer, String oldVer) {
    List<int> newParts = newVer
        .replaceAll(RegExp(r'[^\d.]'), '')
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    List<int> oldParts = oldVer
        .replaceAll(RegExp(r'[^\d.]'), '')
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();

    int length = newParts.length > oldParts.length
        ? newParts.length
        : oldParts.length;
    for (int i = 0; i < length; i++) {
      int n = i < newParts.length ? newParts[i] : 0;
      int o = i < oldParts.length ? oldParts[i] : 0;
      if (n > o) return true;
      if (n < o) return false;
    }
    return false;
  }

  static void _showUpdateDialog({
    required BuildContext context,
    required String latestVersion,
    required String apkUrl,
    required String releaseNotes,
    required bool forceUpdate,
  }) {
    showDialog(
      context: context,
      barrierDismissible: !forceUpdate,
      builder: (ctx) {
        double progress = 0.0;
        bool isDownloading = false;
        String statusText = 'جاهز للتحميل';

        return PopScope(
          canPop: !forceUpdate,
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                backgroundColor: const Color(0xFF1E2230),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Row(
                  children: [
                    const Icon(
                      Icons.system_update_rounded,
                      color: Color(0xFFFF9800),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'تحديث متاح (v$latestVersion)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ملاحظات الإصدار الجديد:',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        releaseNotes,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (isDownloading) ...[
                      LinearProgressIndicator(
                        value: progress > 0 ? progress : null,
                        backgroundColor: Colors.white12,
                        color: const Color(0xFFFF9800),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            statusText,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                          Text(
                            '${(progress * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Color(0xFFFF9800),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                actions: [
                  if (!forceUpdate && !isDownloading)
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text(
                        'لاحقاً',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF9800),
                      foregroundColor: Colors.black,
                    ),
                    icon: isDownloading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.download_rounded),
                    label: Text(
                      apkUrl.isNotEmpty && !isDownloading
                          ? 'تحديث وتثبيت الآن'
                          : 'تم التحديث محلياً',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: isDownloading
                        ? null
                        : () async {
                            if (apkUrl.isEmpty) {
                              Navigator.pop(ctx);
                              return;
                            }

                            setDialogState(() {
                              isDownloading = true;
                              statusText = 'جارٍ تجهيز رابط التحديث...';
                            });

                            try {
                              await OpenFilex.open(apkUrl);
                              setDialogState(() {
                                isDownloading = false;
                                statusText = 'تم فتح رابط التحديث في المتصفح.';
                              });
                            } catch (e) {
                              setDialogState(() {
                                isDownloading = false;
                                statusText =
                                    'تمت الإشارة إلى رابط التحديث، ولكن فتحه فشل.';
                              });
                              debugPrint("Update URL open error: $e");
                            }
                          },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
