// lib/screens/admin_settings_screen.dart

import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/admin_app_control_panel.dart';
import 'package:drone_academy/screens/app_features_screen.dart';
import 'package:drone_academy/screens/app_version_screen.dart';
import 'package:drone_academy/screens/contact_developer_screen.dart';
import 'package:drone_academy/screens/org_chart_screen.dart';
import 'package:drone_academy/screens/privacy_policy_screen.dart';
import 'package:drone_academy/screens/report_generation_dialogs.dart';
import 'package:drone_academy/screens/user_blocking_screen.dart';
import 'package:drone_academy/screens/user_org_chart_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/app_update_service.dart';
import 'package:drone_academy/services/export_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:drone_academy/widgets/advanced_broadcast_dialog.dart';
import 'package:drone_academy/widgets/language_selector.dart';
import 'package:flutter/material.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  // متغير حالة للتحكم في مفتاح الإشعارات التلقائية (يمكن ربطه لاحقاً بقاعدة البيانات)
  bool _autoNotificationsEnabled = true;

  void _runBackup(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    showCustomSnackBar(context, l10n.exportStarting, isError: false);
    try {
      final result = await ExportService.exportDatabase();
      if (context.mounted) {
        showCustomSnackBar(
          context,
          result,
          isError: !result.contains(l10n.success),
        );
      }
    } catch (e) {
      if (context.mounted) {
        showCustomSnackBar(context, '${l10n.exportFailed}: $e');
      }
    }
  }

  // دالة لفتح نافذة إرسال الإشعار العاجل
  void _showBroadcastNotificationDialog(BuildContext context) {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    bool isSending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E2230),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.campaign, color: Colors.redAccent),
                SizedBox(width: 10),
                Text(
                  'بث تعميم عاجل',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'سيتم إرسال هذا التنبيه فوراً إلى هواتف جميع المتدربين المسجلين في الأكاديمية.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'عنوان الإشعار',
                    labelStyle: const TextStyle(color: Colors.grey),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                        color: Colors.white.withOpacity(0.1),
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: Colors.redAccent),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bodyController,
                  maxLines: 3,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'نص التنبيه',
                    labelStyle: const TextStyle(color: Colors.grey),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                        color: Colors.white.withOpacity(0.1),
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: Colors.redAccent),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.white, size: 18),
                label: Text(
                  isSending ? 'جاري الإرسال...' : 'بث الإشعار',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: isSending
                    ? null
                    : () async {
                        if (titleController.text.trim().isEmpty ||
                            bodyController.text.trim().isEmpty) {
                          showCustomSnackBar(
                            context,
                            'يرجى إدخال عنوان ونص الإشعار',
                            isError: true,
                          );
                          return;
                        }

                        setDialogState(() => isSending = true);

                        // 📡 دبج برنت: بدء بث التعميم من الواجهة
                        debugPrint(
                          '📡 [FCM_UI] بدء محاولة بث إشعار تكتيكي عاجل...',
                        );
                        debugPrint(
                          '📝 [FCM_UI] العنوان: ${titleController.text.trim()} | النص: ${bodyController.text.trim()}',
                        );

                        try {
                          final ApiService apiService = ApiService();

                          // إرسال الطلب الحقيقي للسيرفر
                          final success = await apiService
                              .sendBroadcastNotification(
                                titleController.text.trim(),
                                bodyController.text.trim(),
                              );

                          if (success) {
                            // 📡 دبج برنت: استجابة إيجابية من السيرفر
                            debugPrint(
                              '✅ [FCM_UI] نجحت العملية! استجاب السيرفر بكود 200 وتم البث الجماعي.',
                            );

                            if (context.mounted) {
                              Navigator.pop(ctx);
                              showCustomSnackBar(
                                context,
                                'تم بث التنبيه لجميع المتدربين بنجاح 📡',
                                isError: false,
                              );
                            }
                          } else {
                            throw Exception(
                              'رفض السيرفر تنفيذ طلب الإشعار أو حدث فشل في بعض الأجهزة.',
                            );
                          }
                        } catch (e) {
                          // 🔴 دبج برنت: التقاط الأخطاء إن وجدت
                          debugPrint(
                            '❌ [FCM_UI] فشلت عملية البث بالكامل. تفاصيل الخطأ: $e',
                          );

                          if (context.mounted) {
                            showCustomSnackBar(
                              context,
                              'فشل إرسال التعميم: $e',
                              isError: true,
                            );
                          }
                        } finally {
                          if (mounted) setDialogState(() => isSending = false);
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF111318);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text('الإعدادات'),
        backgroundColor: bgColor,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // اختيار اللغة - في الأعلى[cite: 6]
          const LanguageSelector(showTitle: true, isCompact: false),
          const SizedBox(height: 20),

          // القسم الأول: عمليات إدارية[cite: 6]
          _buildSectionHeader('عمليات إدارية'),
          _buildSettingItem(
            title: 'تقرير شامل',
            subtitle: 'إنشاء تقرير أداء لكل المتدربين (PDF)',
            icon: Icons.picture_as_pdf_outlined,
            onTap: () => generateAllTraineesReport(context),
          ),
          const SizedBox(height: 20),

          // القسم الثاني: إدارة الإشعارات المركزية (الجديد)
          _buildSectionHeader('إدارة الإشعارات التكتيكية'),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E2230),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
            ),
            child: SwitchListTile(
              title: const Text(
                'التنبيهات التلقائية للنظام',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              subtitle: const Text(
                'إرسال تنبيهات المواعيد النهائية وإسناد الواجبات',
                style: TextStyle(color: Colors.grey, fontSize: 11),
              ),
              activeColor: const Color(0xFFFF9800),
              value: _autoNotificationsEnabled,
              onChanged: (bool value) {
                setState(() {
                  _autoNotificationsEnabled = value;
                  // هنا يمكنك حفظ الحالة في قاعدة البيانات أو الإعدادات المحلية
                });
              },
            ),
          ),
          _buildSettingItem(
            title: 'بث تعميم ميداني',
            subtitle: 'إرسال إشعار فوري لجميع هواتف المتدربين',
            icon: Icons.cell_tower,
            iconColor: Colors.redAccent, // تمييز أيقونة البث
            onTap: () => _showBroadcastNotificationDialog(context),
          ),
          const SizedBox(height: 20),
          _buildSettingItem(
            title: 'مركز التحكم بالبث الميداني',
            subtitle: 'تخصيص الفئات المستهدفة وقنوات وأولويات الإشعار',
            icon: Icons.cell_tower,
            iconColor: Colors.redAccent,
            onTap: () => AdvancedBroadcastDialog.show(context),
          ),
          const SizedBox(height: 20),
          _buildSettingItem(
            title: 'رقم الإصدار والتحقق من التحديثات',
            subtitle: 'عرض الإصدار الحالي والبحث عن تحديث جديد للسيرفر',
            icon: Icons.system_update_alt_rounded,
            onTap: () =>
                AppUpdateService.checkAppUpdate(context, silent: false),
          ),
          const SizedBox(height: 20),

          // القسم الثالث: حول التطبيق[cite: 6]
          _buildSectionHeader('حول التطبيق'),
          _buildSettingItem(
            title: 'رقم الإصدار',
            subtitle: 'عرض معلومات الإصدار الحالي',
            icon: Icons.info_outline,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppVersionScreen()),
              );
            },
          ),
          _buildSettingItem(
            title: 'سياسة الخصوصية',
            subtitle: 'الشروط والأحكام وسياسة الاستخدام',
            icon: Icons.privacy_tip_outlined,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              );
            },
          ),
          _buildSettingItem(
            title: 'مميزات التطبيق',
            subtitle: 'تعرف على إمكانيات النظام الشاملة',
            icon: Icons.stars_outlined,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AppFeaturesScreen()),
              );
            },
          ),
          _buildSettingItem(
            title: 'تواصل مع المطور',
            subtitle: 'للإبلاغ عن مشكلة أو طلب ميزة',
            icon: Icons.support_agent,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ContactDeveloperScreen(),
                ),
              );
            },
          ),

          const SizedBox(height: 40),
          const Center(
            child: Text(
              "Drone Academy © 2026",
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Color(0xFFFF9800),
          fontSize: 14,
          fontWeight: FontWeight.bold,
          fontFamily: 'Cairo',
        ),
      ),
    );
  }

  Widget _buildSettingItem({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = Colors.white70, // معامل اختياري لتلوين الأيقونة
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          color: Colors.grey,
          size: 14,
        ),
      ),
    );
  }
}
