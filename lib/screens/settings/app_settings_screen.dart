import 'package:flutter/material.dart';
import 'package:animate_do/animate_do.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/offline_evaluation_sync_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:drone_academy/widgets/language_selector.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:drone_academy/services/app_data_exporter.dart';

class AppSettingsScreen extends StatefulWidget {
  final Function(Locale) setLocale;
  final Function(ThemeMode) setThemeMode;

  const AppSettingsScreen({
    super.key,
    required this.setLocale,
    required this.setThemeMode,
  });

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  String _version = '1.2.0';
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadAppInfo();
  }

  Future<void> _loadAppInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = '${info.version}+${info.buildNumber}');
      }
    } catch (_) {}
  }

  Future<void> _handleManualSync() async {
    setState(() => _isSyncing = true);
    await OfflineEvaluationSyncService().syncPendingEvaluations();
    if (mounted) {
      setState(() => _isSyncing = false);
      AppNotifications.showSuccess(
        context,
        'تمت مزامنة البيانات والتقييمات المحلية بنجاح',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser ?? {};
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();
    final String displayName =
        user['displayName'] ?? user['email'] ?? 'مشغل جوي';
    final String affiliation = user['affiliation'] ?? 'غير محدد';
    final bool isOwner = role == 'owner';
    final bool isAdmin = role == 'admin' || isOwner;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E2230),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'الإعدادات والضبط',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: Colors.white,
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // بطاقة المستخدم الحالية
            FadeInDown(
              duration: const Duration(milliseconds: 400),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2230),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: const Color(0xFF0F172A),
                      child: Icon(
                        isOwner
                            ? Icons.shield_rounded
                            : (isAdmin
                                  ? Icons.military_tech_rounded
                                  : Icons.person_rounded),
                        color: isOwner
                            ? const Color(0xFFFF9800)
                            : const Color(0xFF38BDF8),
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.cloud_download_rounded,
                                color: Colors.orange,
                              ),
                            ),
                            title: const Text(
                              'سحب نسخة احتياطية شاملة',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: const Text(
                              'تصدير جميع بيانات السيرفر والمستخدمين إلى ملف JSON في الهاتف',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                            onTap: () =>
                                AppDataExporter.exportAllApiData(context),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isOwner
                                      ? Colors.amber.withOpacity(0.2)
                                      : Colors.blue.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  role.toUpperCase(),
                                  style: TextStyle(
                                    color: isOwner
                                        ? Colors.amber
                                        : Colors.lightBlueAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'اللواء: $affiliation',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // بوابات السيطرة للأدمن والمالك فقط
            if (isOwner) ...[
              FadeInDown(
                duration: const Duration(milliseconds: 450),
                child: _buildSpecialAccessCard(
                  title: 'مركز السيطرة العليا (Owner Hub)',
                  desc:
                      'لوحة القيادة المركزية، التحكم البرمجي، الحظر، والذكاء الاصطناعي',
                  icon: Icons.shield_rounded,
                  color: const Color(0xFFFF9800),
                  onTap: () => Navigator.pushNamed(context, '/owner_hub'),
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (isAdmin) ...[
              FadeInDown(
                duration: const Duration(milliseconds: 500),
                child: _buildSpecialAccessCard(
                  title: 'غرفة العمليات الإدارية (Admin Hub)',
                  desc:
                      'إدارة الجدول اليومي، بنك الاختبارات، الواجبات، ومراجعة النتائج',
                  icon: Icons.military_tech_rounded,
                  color: const Color(0xFF38BDF8),
                  onTap: () => Navigator.pushNamed(context, '/admin_hub'),
                ),
              ),
              const SizedBox(height: 24),
            ],

            // إعدادات المظهر واللغة
            _buildSectionHeader(
              '🌐 اللغة والتخصيص',
              'اختيار لغة الواجهة ومظهر التطبيق العام',
            ),
            FadeInUp(
              duration: const Duration(milliseconds: 550),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2230),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: Column(
                  children: [
                    LanguageSelector(
                      showTitle: false,
                      onLanguageChanged: widget.setLocale,
                    ),
                    const Divider(color: Colors.white12, height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'الوضع الليلي التكتيكي (Dark Theme)',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                        Switch(
                          value: true,
                          activeColor: const Color(0xFFFF9800),
                          onChanged: (v) {
                            widget.setThemeMode(
                              v ? ThemeMode.dark : ThemeMode.light,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // إدارة المزامنة والعمل دون اتصال
            _buildSectionHeader(
              '💾 المزامنة والبيانات المحلية',
              'إدارة طابور البيانات المخزنة أوفلاين في الميدان',
            ),
            FadeInUp(
              duration: const Duration(milliseconds: 600),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2230),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: const Icon(
                    Icons.sync_rounded,
                    color: Colors.greenAccent,
                    size: 24,
                  ),
                  title: const Text(
                    'مزامنة التقييمات المعلقة الآن',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: const Text(
                    'رفع كافة السجلات المخزنة أثناء انقطاع التغطية في الميدان',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  trailing: _isSyncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.greenAccent,
                          ),
                        )
                      : const Icon(
                          Icons.cloud_upload_rounded,
                          color: Colors.white54,
                          size: 20,
                        ),
                  onTap: _isSyncing ? null : _handleManualSync,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // معلومات المنظومة والخروج
            _buildSectionHeader(
              'ℹ️ المنظومة والأمان',
              'معلومات الإصدار وتسجيل الخروج الآمن',
            ),
            FadeInUp(
              duration: const Duration(milliseconds: 650),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2230),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: const Icon(
                        Icons.info_outline_rounded,
                        color: Colors.white70,
                        size: 22,
                      ),
                      title: const Text(
                        'إصدار التطبيق',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      trailing: Text(
                        'v$_version',
                        style: const TextStyle(
                          color: Color(0xFFFF9800),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2230),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.redAccent.withOpacity(0.3),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: Colors.redAccent,
                        size: 22,
                      ),
                      title: const Text(
                        'تسجيل الخروج من الحساب',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      onTap: () async {
                        await ApiService().logout();
                        if (context.mounted) {
                          Navigator.pushNamedAndRemoveUntil(
                            context,
                            '/',
                            (route) => false,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialAccessCard({
    required String title,
    required String desc,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.12),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 26),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            desc,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ),
        trailing: Icon(Icons.arrow_forward_ios_rounded, color: color, size: 16),
        onTap: onTap,
      ),
    );
  }
}
