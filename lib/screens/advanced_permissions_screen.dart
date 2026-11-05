import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:toastification/toastification.dart';
import 'package:drone_academy/utils/organization_mapping.dart';

class AdvancedPermissionsScreen extends StatefulWidget {
  const AdvancedPermissionsScreen({super.key});

  @override
  State<AdvancedPermissionsScreen> createState() =>
      _AdvancedPermissionsScreenState();
}

class _AdvancedPermissionsScreenState extends State<AdvancedPermissionsScreen> {
  String _selectedTarget = 'اللواء الأول';
  bool _applyToAll = false;
  bool _includeAdmins = false;
  bool _isLoading = false;

  // ✅ التعديل هنا: توحيد الأسماء لتتطابق تماماً مع قاعدة البيانات وباقي الشاشات
  final List<String> _brigades = [
    'اللواء الأول',
    'اللواء الثاني',
    'اللواء الثالث',
    'اللواء الرابع', // تمت الإضافة للتطابق
    'المدفعية', // تمت إضافة "الـ" التعريف
    'المركزية', // تمت إضافة "الـ" التعريف
  ];

  // مصفوفة الصلاحيات مركزية ومتماشية مع AppPermissions
  final Map<String, bool> _permissions = {
    AppPermissions.viewProgress: true,
    AppPermissions.viewQuizzes: true,
    AppPermissions.viewLeaderboard: true,
    AppPermissions.joinCompetitions: false,
    AppPermissions.downloadReports: false,
  };

  final Map<String, String> _permissionLabels = {
    AppPermissions.viewProgress: 'رؤية سجل التدريبات (تقدمي)',
    AppPermissions.viewQuizzes: 'رؤية الاختبارات النظرية',
    AppPermissions.viewLeaderboard: 'رؤية لوحة الصدارة',
    AppPermissions.joinCompetitions: 'المشاركة في المسابقات',
    AppPermissions.downloadReports: 'تنزيل التقارير (PDF)',
  };

  Future<void> _submitPermissions() async {
    final currentContext = context;
    setState(() => _isLoading = true);
    try {
      final result = await ApiService().updateBulkPermissions(
        targetType: _applyToAll ? 'all' : 'brigade',
        targetValue: _applyToAll
            ? null
            : affiliationFromDivision(_selectedTarget),
        includeAdmins: _includeAdmins,
        permissions: _permissions,
      );

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        toastification.show(
          context: currentContext,
          type: ToastificationType.success,
          title: Text('نجاح العملية'),
          description: Text(
            'تم تحديث صلاحيات ${result['updatedCount']} مستخدم.',
          ),
          autoCloseDuration: const Duration(seconds: 4),
        );
      });
    } catch (e) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        toastification.show(
          context: currentContext,
          type: ToastificationType.error,
          title: Text('خطأ'),
          description: Text(e.toString()),
          autoCloseDuration: const Duration(seconds: 4),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('التحكم الاستراتيجي بالصلاحيات'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 1. قسم الفئة المستهدفة
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '🎯 الفئة المستهدفة',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SwitchListTile(
                          title: const Text(
                            'تطبيق على جميع المتدربين (قوة كاملة)',
                          ),
                          value: _applyToAll,
                          activeThumbColor: Colors.redAccent,
                          onChanged: (val) => setState(() => _applyToAll = val),
                        ),
                        if (!_applyToAll) ...[
                          const Divider(),
                          const Text(
                            'اختر اللواء المستهدف:',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _brigades.map((brigade) {
                              return ChoiceChip(
                                label: Text(brigade),
                                selected: _selectedTarget == brigade,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() => _selectedTarget = brigade);
                                  }
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 2. قسم شمولية الأمر
                Card(
                  elevation: 4,
                  color: Colors.blueGrey.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: SwitchListTile(
                    title: const Text('🛡️ تطبيق الصلاحيات على المدراء أيضاً'),
                    subtitle: const Text(
                      'تفعيل هذا الخيار سيطبق المنع/السماح على حسابات الإدارة والمشرفين.',
                    ),
                    value: _includeAdmins,
                    activeThumbColor: Colors.orange,
                    onChanged: (val) => setState(() => _includeAdmins = val),
                  ),
                ),
                const SizedBox(height: 16),

                // 3. قسم التحكم الدقيق
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '⚙️ الصلاحيات التفصيلية',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ..._permissions.keys.map((key) {
                          return SwitchListTile(
                            title: Text(_permissionLabels[key]!),
                            value: _permissions[key]!,
                            onChanged: (val) {
                              setState(() => _permissions[key] = val);
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),

                // 4. زر التنفيذ
                ElevatedButton.icon(
                  icon: const Icon(Icons.security),
                  label: const Text(
                    'تنفيذ الأوامر وتحديث الصلاحيات',
                    style: TextStyle(fontSize: 16),
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    backgroundColor: Colors.blue.shade800,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _submitPermissions,
                ),
              ],
            ),
    );
  }
}
