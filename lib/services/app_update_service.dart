// lib/services/app_update_service.dart

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class AppUpdateService {
  static Future<void> checkAppUpdate(
    BuildContext context, {
    bool silent = true,
  }) async {
    try {
      final dio = Dio();
      final baseUrl = ApiService().baseUrl;
      final response = await dio.get('$baseUrl/app/version-check');

      if (response.statusCode != 200 || response.data == null) return;

      final data = Map<String, dynamic>.from(response.data);
      final String latestVersion = data['latestVersion'] ?? '1.0.0';
      final int latestBuild =
          int.tryParse(data['buildNumber']?.toString() ?? '0') ?? 0;
      final String apkUrl = data['apkUrl'] ?? '';
      final String notes =
          data['releaseNotes'] ?? 'تحسينات جديدة وتحديثات أمنية للنظام.';
      final bool forceUpdate = data['forceUpdate'] ?? false;

      final packageInfo = await PackageInfo.fromPlatform();
      final int currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;
      final String currentVersion = packageInfo.version;

      // المقارنة بالـ Build Number والـ Version
      final bool hasUpdate =
          latestBuild > currentBuild ||
          _isVersionGreater(latestVersion, currentVersion);

      if (hasUpdate && context.mounted) {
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
          ),
        );
      }
    } catch (e) {
      debugPrint("❌ [UPDATE_CHECK] خطأ في فحص التحديث: $e");
    }
  }

  static bool _isVersionGreater(String newVer, String oldVer) {
    List<int> newParts = newVer
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    List<int> oldParts = oldVer
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    for (int i = 0; i < newParts.length && i < oldParts.length; i++) {
      if (newParts[i] > oldParts[i]) return true;
      if (newParts[i] < oldParts[i]) return false;
    }
    return newParts.length > oldParts.length;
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

        return StatefulBuilder(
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
                    isDownloading ? 'جاري التحميل...' : 'تحديث وتثبيت الآن',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: isDownloading
                      ? null
                      : () async {
                          setDialogState(() {
                            isDownloading = true;
                            statusText = 'جاري تنزيل الحزمة...';
                          });

                          try {
                            final dir =
                                await getExternalStorageDirectory() ??
                                await getApplicationDocumentsDirectory();
                            final savePath =
                                '${dir.path}/drone_academy_update.apk';

                            final dio = Dio();
                            await dio.download(
                              apkUrl,
                              savePath,
                              onReceiveProgress: (received, total) {
                                if (total != -1) {
                                  setDialogState(() {
                                    progress = received / total;
                                  });
                                }
                              },
                            );

                            setDialogState(() {
                              statusText = 'اكتمل التحميل، جاري فتح المثبت...';
                            });

                            final file = File(savePath);
                            if (await file.exists()) {
                              await OpenFilex.open(savePath);
                            }
                          } catch (e) {
                            setDialogState(() {
                              isDownloading = false;
                              statusText = 'فشل التحميل!';
                            });
                            debugPrint("Download error: $e");
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
