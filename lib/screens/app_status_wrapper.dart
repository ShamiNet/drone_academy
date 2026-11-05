import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/maintenance_screen.dart';

class AppStatusWrapper extends StatefulWidget {
  final Widget child;

  const AppStatusWrapper({super.key, required this.child});

  @override
  State<AppStatusWrapper> createState() => _AppStatusWrapperState();
}

class _AppStatusWrapperState extends State<AppStatusWrapper> {
  final ApiService _apiService = ApiService();

  bool _isVersionSupported(String currentVersion, String minVersion) {
    if (minVersion.isEmpty) return true;
    try {
      final cleanCurrent = currentVersion
          .toLowerCase()
          .replaceAll('v', '')
          .trim();
      final cleanMin = minVersion.toLowerCase().replaceAll('v', '').trim();

      List<int> current = cleanCurrent
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();
      List<int> min = cleanMin
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();

      while (current.length < 3) {
        current.add(0);
      }
      while (min.length < 3) {
        min.add(0);
      }

      for (int i = 0; i < 3; i++) {
        if (current[i] < min[i]) return false;
        if (current[i] > min[i]) return true;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      // استخدام قيمة افتراضية فورية لمنع تعليق شاشة التحميل
      initialData: _apiService.getDefaultAppConfig(),
      stream: _apiService.streamAppConfig(),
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
          future: PackageInfo.fromPlatform(),
          builder: (context, pkgSnapshot) {
            if (!pkgSnapshot.hasData) {
              return widget.child;
            }

            final currentVersion = pkgSnapshot.data!.version;
            final String minVersion = config['minVersion'] ?? '1.0.0';
            final String updateUrl = config['updateUrl'] ?? '';

            if (!_isVersionSupported(currentVersion, minVersion)) {
              return _buildForceUpdateScreen(context, updateUrl);
            }

            return widget.child;
          },
        );
      },
    );
  }

  Widget _buildForceUpdateScreen(BuildContext context, String url) {
    return Scaffold(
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
              ElevatedButton.icon(
                icon: const Icon(Icons.download_rounded),
                label: const Text("تنزيل التحديث الآن"),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  backgroundColor: const Color(0xFFFF9800),
                  foregroundColor: Colors.black,
                ),
                onPressed: () async {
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
    );
  }
}
