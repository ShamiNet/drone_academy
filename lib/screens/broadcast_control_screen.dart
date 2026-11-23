import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:animate_do/animate_do.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';

class BroadcastControlScreen extends StatefulWidget {
  const BroadcastControlScreen({super.key});

  @override
  State<BroadcastControlScreen> createState() => _BroadcastControlScreenState();
}

class _BroadcastControlScreenState extends State<BroadcastControlScreen> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final ApiService _apiService = ApiService();

  String _targetType = 'all'; // all, role, affiliation
  String _selectedRole = 'trainee';
  String _selectedAffiliation = 'first';
  String _priority = 'high'; // urgent, high, normal
  String _categoryType = 'broadcast'; // broadcast, task, quiz, terminology
  String _actionRoute = '/notifications';
  bool _isSending = false;

  final Map<String, String> _routes = {
    '/notifications': 'مركز الإشعارات',
    '/my_tasks': 'شاشة الواجبات والمهام',
    '/admin_quizzes': 'الاختبارات والمسابقات',
    '/terminology': 'قاموس المصطلحات التكتيكية',
    '/my_progress': 'سجل الإنجاز والتقدم',
    '/daily-schedule': 'البرنامج والجدول اليومي',
  };

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _applyTacticalTemplate(String type) {
    setState(() {
      if (type == 'emergency') {
        _titleController.text = '🚨 استنفار عملياتي عام';
        _bodyController.text =
            'يرجى مراجعة التعليمات التكتيكية وتأكيد الجاهزية فوراً.';
        _priority = 'urgent';
        _categoryType = 'urgent_tactical';
        _actionRoute = '/notifications';
      } else if (type == 'task') {
        _titleController.text = '📋 تكليف بمهمة تدريبية';
        _bodyController.text =
            'تم إسناد واجب ميداني جديد إلى جدولكم، يرجى البدء بالتنفيذ.';
        _priority = 'high';
        _categoryType = 'task';
        _actionRoute = '/my_tasks';
      } else if (type == 'quiz') {
        _titleController.text = '⏱️ بدء جولة تحدي جديدة';
        _bodyController.text =
            'انطلقت جولة التحدي السريع في المصطلحات، شارك الآن وحقق الصدارة.';
        _priority = 'normal';
        _categoryType = 'quiz';
        _actionRoute = '/terminology';
      } else if (type == 'schedule') {
        _titleController.text = '📅 تحديث الجدول الميداني';
        _bodyController.text =
            'تم تحديث مواعيد ونشاطات اليوم، يرجى مراجعة البرنامج الميداني.';
        _priority = 'high';
        _categoryType = 'schedule';
        _actionRoute = '/daily-schedule';
      }
    });
  }

  Future<void> _sendBroadcast() async {
    if (_titleController.text.trim().isEmpty ||
        _bodyController.text.trim().isEmpty) {
      AppNotifications.showError(
        context,
        'يرجى كتابة عنوان ونص الإشعار قبل الإرسال',
      );
      return;
    }

    setState(() => _isSending = true);

    dynamic targetVal = '';
    if (_targetType == 'role') targetVal = _selectedRole;
    if (_targetType == 'affiliation') targetVal = _selectedAffiliation;

    final result = await _apiService.sendCustomNotification(
      title: _titleController.text.trim(),
      body: _bodyController.text.trim(),
      targetType: _targetType,
      targetValue: targetVal,
      priority: _priority,
      categoryType: _categoryType,
      actionRoute: _actionRoute,
    );

    setState(() => _isSending = false);

    if (mounted) {
      if (result['success'] == true) {
        AppNotifications.showSuccess(
          context,
          'تم البث بنجاح إلى ${result['targetedUsers'] ?? 'جميع'} مستخدم (Push: ${result['pushSuccess'] ?? 'OK'})',
        );
        _titleController.clear();
        _bodyController.clear();
      } else {
        AppNotifications.showError(
          context,
          'فشل إرسال الإشعار، يرجى التحقق من الاتصال بالسيرفر',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E2230),
          elevation: 0,
          centerTitle: true,
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.campaign_rounded, color: Color(0xFFFF9800), size: 22),
              SizedBox(width: 8),
              Text(
                'مركز البث والتعميم الميداني',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        body: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ⚡ 1. القوالب التكتيكية السريعة
              _buildSectionHeader(
                '⚡ قوالب جاهزة وسريعة',
                'اختر قالباً لتعبئة المعاملات ونوع الإشعار مباشرة',
              ),
              FadeInDown(
                duration: const Duration(milliseconds: 400),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildTemplateChip(
                        '🚨 طوارئ واستنفار',
                        () => _applyTacticalTemplate('emergency'),
                        Colors.redAccent,
                      ),
                      const SizedBox(width: 8),
                      _buildTemplateChip(
                        '📋 تكليف واجب',
                        () => _applyTacticalTemplate('task'),
                        Colors.blueAccent,
                      ),
                      const SizedBox(width: 8),
                      _buildTemplateChip(
                        '⏱️ تحدي مصطلحات',
                        () => _applyTacticalTemplate('quiz'),
                        Colors.orangeAccent,
                      ),
                      const SizedBox(width: 8),
                      _buildTemplateChip(
                        '📅 تعديل برنامج',
                        () => _applyTacticalTemplate('schedule'),
                        Colors.tealAccent,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 🎯 2. الجمهور المستهدف
              _buildSectionHeader(
                '🎯 الفئة والوحدة المستهدفة',
                'تحديد نطاق وصول التعميم إلى ألوية أو رتب مخصصة',
              ),
              FadeInUp(
                duration: const Duration(milliseconds: 450),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E2230),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _targetType,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: _fieldDeco(label: 'نطاق الإرسال الرئيسي'),
                        items: const [
                          DropdownMenuItem(
                            value: 'all',
                            child: Text('🌐 كافة المستخدمين والمنتسبين'),
                          ),
                          DropdownMenuItem(
                            value: 'role',
                            child: Text('👤 فرز حسب الرتبة والصلاحية'),
                          ),
                          DropdownMenuItem(
                            value: 'affiliation',
                            child: Text('🚩 فرز حسب اللواء / التشكيل'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _targetType = v!),
                      ),
                      if (_targetType == 'role') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedRole,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          decoration: _fieldDeco(
                            label: 'اختر الرتبة المستهدفة',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'trainee',
                              child: Text('المتدربين فقط'),
                            ),
                            DropdownMenuItem(
                              value: 'trainer',
                              child: Text('المدربين فقط'),
                            ),
                            DropdownMenuItem(
                              value: 'admin',
                              child: Text('المسؤولين والمشرفين'),
                            ),
                          ],
                          onChanged: (v) => setState(() => _selectedRole = v!),
                        ),
                      ],
                      if (_targetType == 'affiliation') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedAffiliation,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF1E293B),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          decoration: _fieldDeco(
                            label: 'اختر اللواء أو التشكيل',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'first',
                              child: Text('اللواء الأول'),
                            ),
                            DropdownMenuItem(
                              value: 'second',
                              child: Text('اللواء الثاني'),
                            ),
                            DropdownMenuItem(
                              value: 'third',
                              child: Text('اللواء الثالث'),
                            ),
                            DropdownMenuItem(
                              value: 'fourth',
                              child: Text('اللواء الرابع'),
                            ),
                            DropdownMenuItem(
                              value: 'artillery',
                              child: Text('سلاح المدفعية'),
                            ),
                            DropdownMenuItem(
                              value: 'central',
                              child: Text('الكتيبة المركزية'),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _selectedAffiliation = v!),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ⚠️ 3. الأولوية والتوجيه
              _buildSectionHeader(
                '⚙️ إعدادات القناة والتوجيه',
                'تخصيص نغمة التنبيه والشاشة المفتوحة عند النقر',
              ),
              FadeInUp(
                duration: const Duration(milliseconds: 500),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E2230),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _priority,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: _fieldDeco(label: 'درجة الخطورة والتنبيه'),
                        items: const [
                          DropdownMenuItem(
                            value: 'urgent',
                            child: Text('🚨 قصوى (صفارة إنذار واهتزاز مكثف)'),
                          ),
                          DropdownMenuItem(
                            value: 'high',
                            child: Text('🔔 مرتفعة (رنين تكتيكي قياسي)'),
                          ),
                          DropdownMenuItem(
                            value: 'normal',
                            child: Text('ℹ️ عادية (إشعار هادئ)'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _priority = v!),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _actionRoute,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: _fieldDeco(
                          label: 'الوجهة المباشرة عند النقر',
                        ),
                        items: _routes.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _actionRoute = v!),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 📝 4. محتوى الرسالة والمعاينة المباشرة
              _buildSectionHeader(
                '📝 محتوى التعميم والمعاينة',
                'صياغة عنوان وتفاصيل الرسالة الموجهة للهواتف',
              ),
              FadeInUp(
                duration: const Duration(milliseconds: 550),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E2230),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    children: [
                      TextField(
                        controller: _titleController,
                        style: const TextStyle(color: Colors.white),
                        decoration: _fieldDeco(label: 'عنوان الإشعار الرئيسي'),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _bodyController,
                        maxLines: 3,
                        style: const TextStyle(color: Colors.white),
                        decoration: _fieldDeco(
                          label: 'نص الرسالة والتعليمات التكتيكية',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // بطاقة المعاينة المباشرة
              if (_titleController.text.isNotEmpty ||
                  _bodyController.text.isNotEmpty)
                FadeIn(
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _priority == 'urgent'
                            ? Colors.redAccent.withValues(alpha: 0.5)
                            : const Color(0xFFFF9800).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _priority == 'urgent'
                                ? Colors.red.withValues(alpha: 0.2)
                                : Colors.orange.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _priority == 'urgent'
                                ? Icons.warning_amber_rounded
                                : Icons.notifications_active_rounded,
                            color: _priority == 'urgent'
                                ? Colors.redAccent
                                : const Color(0xFFFF9800),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _titleController.text.isEmpty
                                    ? 'معاينة عنوان الإشعار'
                                    : _titleController.text,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _bodyController.text.isEmpty
                                    ? 'معاينة نص وتفاصيل الإشعار كما ستظهر على جهاز المتدرب...'
                                    : _bodyController.text,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 30),

              // 🚀 زر البث الميداني
              FadeInUp(
                duration: const Duration(milliseconds: 600),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _priority == 'urgent'
                          ? Colors.redAccent
                          : const Color(0xFFFF9800),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 20),
                    label: Text(
                      _isSending
                          ? 'جاري البث والتعميم...'
                          : 'إرسال وتعميم فوري للهواتف',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    onPressed: _isSending ? null : _sendBroadcast,
                  ),
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateChip(String label, VoidCallback onTap, Color color) {
    return ActionChip(
      label: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: color.withValues(alpha: 0.18),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onPressed: onTap,
    );
  }

  InputDecoration _fieldDeco({required String label}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
      filled: true,
      fillColor: const Color(0xFF0F172A),
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    );
  }
}
