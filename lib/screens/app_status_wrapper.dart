import '../utils/update_delivery.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../utils/app_version.dart';
import '../services/reload_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/maintenance_screen.dart';

class AppStatusWrapper extends StatefulWidget {
  final Widget child;
  final Stream<Map<String, dynamic>>? configStream;
  final Future<PackageInfo>? packageInfo;

  const AppStatusWrapper({
    super.key,
    required this.child,
    this.configStream,
    this.packageInfo,
  });

  @override
  State<AppStatusWrapper> createState() => _AppStatusWrapperState();
}

class _AppStatusWrapperState extends State<AppStatusWrapper> {
  final ApiService _apiService = ApiService();

  late final Stream<Map<String, dynamic>> _config =
      widget.configStream ?? _apiService.streamAppConfig();
  late final Future<PackageInfo> _packageInfo =
      widget.packageInfo ?? PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      // استخدام قيمة افتراضية فورية لمنع تعليق شاشة التحميل
      initialData: _apiService.getDefaultAppConfig(),
      stream: _config,
      builder: (context, snapshot) {
        final config = snapshot.data ?? _apiService.getDefaultAppConfig();
        final bool isEnabled = config['isEnabled'] ?? true;

        if (!isEnabled) {
          return const MaintenanceScreen(
            title: "التطبيق في الصيانة",
            message:
                "نقوم حالياً بإجراء تحسينات على المنظومة، سنعود للعمل قريباً.",
          );
        }

        return FutureBuilder<PackageInfo>(
          future: _packageInfo,
          builder: (context, pkgSnapshot) {
            if (!pkgSnapshot.hasData) {
              return widget.child;
            }

            final currentVersion = pkgSnapshot.data!.version;
            final String minVersion = config['minVersion'] ?? '1.0.0';
            final String updateUrl = UpdateDelivery.memberUrl(config);

            final package = pkgSnapshot.data!;
            final belowMinimum = AppVersion.below(
              currentVersion,
              package.buildNumber,
              minVersion,
              config['minBuildNumber'],
            );
            final requiresLatest =
                config['updateRequired'] == true &&
                AppVersion.below(
                  currentVersion,
                  package.buildNumber,
                  config['latestVersion']?.toString() ?? minVersion,
                  config['latestBuildNumber'],
                );
            if (belowMinimum || requiresLatest) {
              return _buildForceUpdateScreen(context, updateUrl);
            }

            return widget.child;
          },
        );
      },
    );
  }

  Widget _buildForceUpdateScreen(BuildContext context, String url) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(30.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.system_update_rounded,
                  size: 80,
                  color: Color(0xFFFF9800),
                ),
                const SizedBox(height: 20),
                const Text(
                  "تحديث إجباري مطلوب",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "يتطلب النظام تحديث التطبيق إلى الإصدار المعتمد لمتابعة العمليات.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 30),
                if (!kIsWeb && url.isEmpty)
                  const Text(
                    'احصل على ملف الإصدار الجديد من المشرف. رابط تنزيل الأعضاء غير مفعّل حاليًا.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                if (kIsWeb || url.isNotEmpty)
                  ElevatedButton.icon(
                    icon: const Icon(Icons.download_rounded),
                    label: Text(
                      kIsWeb ? "تحديث الصفحة الآن" : "تنزيل التحديث الآن",
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 12,
                      ),
                      backgroundColor: const Color(0xFFFF9800),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () async {
                      if (kIsWeb) {
                        reloadWebApp();
                        return;
                      }
                      if (url.isNotEmpty) {
                        final uri = Uri.parse(url);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
