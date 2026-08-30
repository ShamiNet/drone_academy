// lib/widgets/advanced_broadcast_dialog.dart

import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class AdvancedBroadcastDialog extends StatefulWidget {
  const AdvancedBroadcastDialog({super.key});

  static void show(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => const AdvancedBroadcastDialog(),
    );
  }

  @override
  State<AdvancedBroadcastDialog> createState() =>
      _AdvancedBroadcastDialogState();
}

class _AdvancedBroadcastDialogState extends State<AdvancedBroadcastDialog> {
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
  };

  void _applyTacticalTemplate(String type) {
    if (type == 'emergency') {
      _titleController.text = '🚨 استنفار عملياتي عام';
      _bodyController.text =
          'يرجى مراجعة التعليمات التكتيكية وتأكيد الجاهزية فوراً.';
      setState(() {
        _priority = 'urgent';
        _categoryType = 'urgent_tactical';
        _actionRoute = '/notifications';
      });
    } else if (type == 'task') {
      _titleController.text = '📋 تكليف بمهمة تدريبية';
      _bodyController.text =
          'تم إسناد واجب ميداني جديد إلى جدولكم، يرجى البدء بالتنفيذ.';
      setState(() {
        _priority = 'high';
        _categoryType = 'task';
        _actionRoute = '/my_tasks';
      });
    } else if (type == 'quiz') {
      _titleController.text = '⏱️ بدء جولة تحدي جديدة';
      _bodyController.text =
          'انطلقت جولة التحدي السريع في المصطلحات، شارك الآن وحقق الصدارة.';
      setState(() {
        _priority = 'normal';
        _categoryType = 'quiz';
        _actionRoute = '/terminology';
      });
    }
  }

  Future<void> _send() async {
    if (_titleController.text.trim().isEmpty ||
        _bodyController.text.trim().isEmpty) {
      AppNotifications.showError(context, 'يرجى كتابة العنوان ونص الإشعار');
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
        Navigator.pop(context);
        AppNotifications.showSuccess(
          context,
          'تم البث بنجاح إلى ${result['targetedUsers']} جهاز (Push: ${result['pushSuccess']})',
        );
      } else {
        AppNotifications.showError(
          context,
          'فشل إرسال الإشعار، تحقق من الاتصال',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E2230),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.tune, color: Color(0xFFFF9800)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'مركز التحكم بالبث والإشعارات',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // قوالب سريعة
              const Text(
                '⚡ قوالب تكتيكية سريعة:',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildTemplateChip(
                      '🚨 طوارئ',
                      () => _applyTacticalTemplate('emergency'),
                      Colors.redAccent,
                    ),
                    const SizedBox(width: 6),
                    _buildTemplateChip(
                      '📋 واجب جديد',
                      () => _applyTacticalTemplate('task'),
                      Colors.blueAccent,
                    ),
                    const SizedBox(width: 6),
                    _buildTemplateChip(
                      '⏱️ تحدي مصطلحات',
                      () => _applyTacticalTemplate('quiz'),
                      Colors.orangeAccent,
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12, height: 20),

              // استهداف المستقبلين
              const Text(
                '🎯 الفئة المستهدفة:',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _targetType,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _fieldDeco(),
                items: const [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(
                      '🌐 جميع المستخدمين',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'role',
                    child: Text(
                      '👤 حسب الرتبة والصلاحية',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'affiliation',
                    child: Text(
                      '🚩 حسب اللواء / التبعية',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _targetType = v!),
              ),
              if (_targetType == 'role') ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _selectedRole,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _fieldDeco(),
                  items: const [
                    DropdownMenuItem(
                      value: 'trainee',
                      child: Text(
                        'المتدربين فقط',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'trainer',
                      child: Text(
                        'المدربين فقط',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'admin',
                      child: Text(
                        'المسؤولين والإداريين',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedRole = v!),
                ),
              ],
              if (_targetType == 'affiliation') ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _selectedAffiliation,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _fieldDeco(),
                  items: const [
                    DropdownMenuItem(
                      value: 'first',
                      child: Text(
                        'اللواء الأول',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'second',
                      child: Text(
                        'اللواء الثاني',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'third',
                      child: Text(
                        'اللواء الثالث',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'fourth',
                      child: Text(
                        'اللواء الرابع',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'artillery',
                      child: Text(
                        'سلاح المدفعية',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'central',
                      child: Text(
                        'الكتيبة المركزية',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedAffiliation = v!),
                ),
              ],
              const SizedBox(height: 12),

              // درجة الأهمية ونغمة القناة
              const Text(
                '⚠️ مستوى الأهمية والقناة:',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _priority,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _fieldDeco(),
                items: const [
                  DropdownMenuItem(
                    value: 'urgent',
                    child: Text(
                      '🚨 قصوى (طوارئ واهتزاز مكثف)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'high',
                    child: Text(
                      '🔔 مرتفعة (صوت قياسي وستارة)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'normal',
                    child: Text(
                      'ℹ️ عادية (إشعار هادئ)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _priority = v!),
              ),
              const SizedBox(height: 12),

              // الوجهة عند النقر
              const Text(
                '🔗 توجيه المتدرب عند النقر:',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _actionRoute,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _fieldDeco(),
                items: _routes.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _actionRoute = v!),
              ),
              const SizedBox(height: 14),

              // العنوان والنص
              TextField(
                controller: _titleController,
                style: const TextStyle(color: Colors.white),
                decoration: _fieldDeco(label: 'عنوان الإشعار'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _bodyController,
                maxLines: 2,
                style: const TextStyle(color: Colors.white),
                decoration: _fieldDeco(label: 'نص الرسالة'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFF9800),
            foregroundColor: Colors.black,
          ),
          icon: _isSending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black,
                  ),
                )
              : const Icon(Icons.send_rounded),
          label: const Text(
            'إرسال وتعميم',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          onPressed: _isSending ? null : _send,
        ),
      ],
    );
  }

  Widget _buildTemplateChip(String label, VoidCallback onTap, Color color) {
    return ActionChip(
      label: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
      backgroundColor: color.withValues(alpha: 0.2),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      onPressed: onTap,
    );
  }

  InputDecoration _fieldDeco({String? label}) {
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
