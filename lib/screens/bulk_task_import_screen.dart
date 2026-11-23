import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/bulk_task_import_screen.dart

import 'dart:convert';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class BulkTaskImportScreen extends StatefulWidget {
  const BulkTaskImportScreen({super.key});

  @override
  State<BulkTaskImportScreen> createState() => _BulkTaskImportScreenState();
}

class _BulkTaskImportScreenState extends State<BulkTaskImportScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _jsonController = TextEditingController();
  bool _isProcessing = false;
  double _progress = 0.0;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  // كفاءة الاستهلاك: معالجة المهام تتابعياً (Sequential) لتجنب أخطاء الشبكة
  Future<void> _executeBulkImport() async {
    final text = _jsonController.text.trim();
    if (text.isEmpty) return;

    try {
      final List<dynamic> parsedTasks = json.decode(text);
      if (parsedTasks.isEmpty) return;

      setState(() {
        _isProcessing = true;
        _progress = 0.0;
      });

      int successCount = 0;
      for (int i = 0; i < parsedTasks.length; i++) {
        final task = parsedTasks[i];

        final payload = {
          'title': task['title'] ?? '',
          'description': task['description'] ?? 'برنامج تدريبي إلزامي',
          'type': task['type'] ?? 'counter',
          'targetValue': task['targetValue'] ?? 0,
          'unit': task['unit'] ?? '',
          'checklistItems': [],
          'assignMode': 'all',
          'assignRole': 'trainee',
          'assignUserIds': [],
          'recurrence': 'once',
          'daysOfWeek': [],
          'priority': task['priority'] ?? 'medium',
          'reminderEnabled': true,
          'photoRequirement': 'optional',
          'isActive': true,
        };

        // استدعاء الدالة الحالية في ApiService
        final success = await _apiService.addTask(payload);
        if (success) successCount++;

        setState(() => _progress = (i + 1) / parsedTasks.length);
      }

      if (mounted) {
        AppNotifications.showSuccess(
          context,
          'تم استيراد $successCount من أصل ${parsedTasks.length} بنجاح',
        );
        Navigator.pop(context, true); // إرجاع true لتحديث القائمة السابقة
      }
    } catch (e) {
      if (mounted) {
        AppNotifications.showError(context, 'خطأ في تنسيق JSON أو الشبكة: $e');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          title: const Text(
            'استيراد واجبات مجمعة',
            style: TextStyle(color: Colors.white),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _primaryColor.withValues(alpha: 0.5),
                  ),
                ),
                child: const Text(
                  'قم بلصق مصفوفة JSON الخاصة بالواجبات هنا. تأكد من احتواء الكائنات على: title, type, targetValue, unit.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _jsonController,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    decoration: const InputDecoration(
                      hintText:
                          '[\n  { "title": "...", "type": "counter", ... }\n]',
                      hintStyle: TextStyle(color: Colors.white24),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_isProcessing) ...[
                LinearProgressIndicator(
                  value: _progress,
                  color: _primaryColor,
                  backgroundColor: Colors.white12,
                ),
                const SizedBox(height: 8),
                Text(
                  'جاري المعالجة: ${(_progress * 100).toInt()}%',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ] else
                ElevatedButton.icon(
                  onPressed: _executeBulkImport,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.upload_file, color: Colors.black),
                  label: const Text(
                    'بدء الاستيراد',
                    style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
