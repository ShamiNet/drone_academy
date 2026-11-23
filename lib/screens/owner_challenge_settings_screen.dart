import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/owner_challenge_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';

class OwnerChallengeSettingsScreen extends StatefulWidget {
  const OwnerChallengeSettingsScreen({super.key});

  @override
  State<OwnerChallengeSettingsScreen> createState() =>
      _OwnerChallengeSettingsScreenState();
}

class _OwnerChallengeSettingsScreenState
    extends State<OwnerChallengeSettingsScreen> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  bool _isSaving = false;

  bool _isEnabled = true;
  int _secondsPerQuestion = 10;
  int _questionCount = 10;
  String _targetCategory = 'all';
  bool _enableCombo = true;

  final Map<String, String> _categories = {
    'all': 'كافة المصطلحات (شامل)',
    'nav_errors': 'أخطاء الملاحة والـ GPS',
    'power_errors': 'أعطال البطارية والطاقة',
    'camera_errors': 'مشاكل الكاميرا والجمبل',
    'transmission_errors': 'أعطال الإرسال والتشويش',
    'weather_hazards': 'أخطار الطقس والرياح',
    'tactics_bomber': 'المقنبل والبث والتكتيك',
    'aerodynamics': 'ديناميكا وفيزياء الطيران',
  };

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final cfg = await _apiService.fetchChallengeConfig();
    if (mounted) {
      setState(() {
        _isEnabled = cfg['isEnabled'] ?? true;
        _secondsPerQuestion = cfg['secondsPerQuestion'] ?? 10;
        _questionCount = cfg['questionCount'] ?? 10;
        _targetCategory = cfg['targetCategory'] ?? 'all';
        _enableCombo = cfg['enableCombo'] ?? true;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveConfig() async {
    setState(() => _isSaving = true);
    final success = await _apiService.updateChallengeConfig({
      'isEnabled': _isEnabled,
      'secondsPerQuestion': _secondsPerQuestion,
      'questionCount': _questionCount,
      'targetCategory': _targetCategory,
      'enableCombo': _enableCombo,
    });
    setState(() => _isSaving = false);

    if (mounted) {
      if (success) {
        AppNotifications.showSuccess(
          context,
          'تم حفظ وتعميم إعدادات التحدي فوراً',
        );
      } else {
        AppNotifications.showError(context, 'فشل حفظ الإعدادات');
      }
    }
  }

  Future<void> _confirmResetLeaderboard() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: const Text(
          'تصفير لوحة الصدارة',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'هل أنت متأكد من مسح كافة نتائج وسجلات التحدي وتصفير لوحة الصدارة؟ لا يمكن التراجع عن هذا الإجراء.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'تأكيد المسح',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _apiService.resetChallengeLeaderboard();
      if (mounted) {
        if (success) {
          AppNotifications.showSuccess(context, 'تم تصفير لوحة الصدارة بنجاح');
        } else {
          AppNotifications.showError(context, 'فشل تصفير اللوحة');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: const Text('إدارة والتحكم بالتحدي السريع'),
          backgroundColor: const Color(0xFF1E293B),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF9800)),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SwitchListTile(
                    title: const Text(
                      'تفعيل التحدي السريع',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'إتاحة أو إغلاق قسم التحدي للمتدربين',
                      style: TextStyle(color: Colors.white60),
                    ),
                    value: _isEnabled,
                    activeThumbColor: const Color(0xFFFF9800),
                    onChanged: (v) => setState(() => _isEnabled = v),
                  ),
                  const Divider(color: Colors.white12),

                  // وقت السؤال
                  ListTile(
                    title: const Text(
                      'زمن إجابة السؤال (ثوانٍ)',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      '$_secondsPerQuestion ثوانٍ لكل سؤال',
                      style: const TextStyle(color: Color(0xFFFF9800)),
                    ),
                    trailing: DropdownButton<int>(
                      value: _secondsPerQuestion,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(color: Colors.white),
                      items: [5, 8, 10, 15, 20]
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text('$s ثوانٍ'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _secondsPerQuestion = v!),
                    ),
                  ),

                  // عدد الأسئلة
                  ListTile(
                    title: const Text(
                      'عدد أسئلة الجولة',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      '$_questionCount أسئلة في كل تحدٍ',
                      style: const TextStyle(color: Color(0xFFFF9800)),
                    ),
                    trailing: DropdownButton<int>(
                      value: _questionCount,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(color: Colors.white),
                      items: [5, 10, 15, 20, 25]
                          .map(
                            (q) => DropdownMenuItem(
                              value: q,
                              child: Text('$q أسئلة'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _questionCount = v!),
                    ),
                  ),

                  // حصر التحدي بتصنيف معين
                  ListTile(
                    title: const Text(
                      'نطاق وتصنيف الأسئلة',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'حصر التحدي في مجال تكتيكي معين',
                      style: TextStyle(color: Colors.white60),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: DropdownButtonFormField<String>(
                      initialValue: _targetCategory,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFF1E2230),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: _categories.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _targetCategory = v!),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // مضاعف السلسلة
                  SwitchListTile(
                    title: const Text(
                      'مضاعف السلسلة (Combo Multiplier)',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'مكافأة الإجابات المتتالية بنقاط x1.5',
                      style: TextStyle(color: Colors.white60),
                    ),
                    value: _enableCombo,
                    activeThumbColor: const Color(0xFFFF9800),
                    onChanged: (v) => setState(() => _enableCombo = v),
                  ),
                  const SizedBox(height: 24),

                  // زر الحفظ
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF9800),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.save),
                    label: const Text(
                      'حفظ وتطبيق الإعدادات',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    onPressed: _isSaving ? null : _saveConfig,
                  ),
                  const SizedBox(height: 16),

                  // زر تصفير الصدارة
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('تصفير وإعادة ضبط لوحة الصدارة'),
                    onPressed: _confirmResetLeaderboard,
                  ),
                ],
              ),
      ),
    );
  }
}
