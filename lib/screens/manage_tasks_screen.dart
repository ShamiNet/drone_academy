import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/context_actions.dart';
// lib/screens/manage_tasks_screen.dart
//
// شاشة إدارة الواجبات اليومية (للأونر/الأدمن): عرض/بحث/تعديل/حذف/نسخ الواجبات،
// مع إمكانية الانتقال لشاشة المتابعة التفصيلية لكل واجب.

import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/screens/bulk_task_import_screen.dart';
import 'package:drone_academy/screens/edit_task_screen.dart';
import 'package:drone_academy/screens/task_monitoring_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class ManageTasksScreen extends StatefulWidget {
  const ManageTasksScreen({super.key});

  @override
  State<ManageTasksScreen> createState() => _ManageTasksScreenState();
}

class _ManageTasksScreenState extends State<ManageTasksScreen> {
  final ApiService _apiService = ApiService();
  String _searchQuery = '';
  bool _showInactive = false;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  Color _priorityColor(String priority) {
    switch (priority) {
      case 'high':
        return Colors.redAccent;
      case 'low':
        return Colors.grey;
      default:
        return Colors.amber;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'checklist':
        return Icons.checklist;
      case 'boolean':
        return Icons.task_alt;
      default:
        return Icons.speed;
    }
  }

  Future<void> _confirmDelete(TaskModel task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _cardColor,
        title: const Text('حذف الواجب', style: TextStyle(color: Colors.white)),
        content: Text(
          'هل أنت متأكد من حذف "${task.title}"؟ سيتم حذف كل سجلات التقدم المرتبطة به.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _apiService.deleteTask(task.id);
      if (!mounted) return;
      if (success) {
        AppNotifications.showSuccess(context, 'تم حذف الواجب بنجاح');
      } else {
        AppNotifications.showError(context, 'فشل حذف الواجب');
      }
    }
  }

  void _duplicateTask(TaskModel task) {
    final duplicatedPayload = task.toPayload();
    duplicatedPayload['title'] = '${task.title} (نسخة)';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditTaskScreen(duplicateFrom: duplicatedPayload),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          title: const Text(
            'إدارة الواجبات اليومية',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            IconButton(
              tooltip: _showInactive ? 'إخفاء المنتهية' : 'إظهار المنتهية',
              icon: Icon(
                _showInactive ? Icons.visibility : Icons.visibility_off,
                color: Colors.white70,
              ),
              onPressed: () => setState(() => _showInactive = !_showInactive),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              tooltip: 'تحديث المهام الإدارية',
              onPressed: () async {
                // تنظيف الكاش الإداري الخاص بالمهام الاستراتيجية لإجبار إعادة الاستماع من السيفر
                await ApiService().clearAllCache();

                // إذا كنت تستخدم معمارية تفاعلية، يتم استدعاء setState لإعادة البناء مباشرة
                // أو سيقوم الـ StreamBuilder بإعادة البناء تلقائياً بعد كسر الكاش المحلي
              },
            ),
            IconButton(
              icon: const Icon(Icons.data_object, color: Colors.white),
              tooltip: 'استيراد مجمع (JSON)',
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BulkTaskImportScreen(),
                  ),
                );

                // إذا تم الاستيراد بنجاح، قم بإعادة جلب البيانات
                if (result == true) {
                  // تنظيف الكاش ثم استدعاء setState لتحديث الـ Stream
                  await ApiService().clearAllCache();
                  setState(() {});
                }
              },
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'ابحث عن واجب...',
                  hintStyle: const TextStyle(color: Colors.grey),
                  prefixIcon: const Icon(Icons.search, color: Colors.grey),
                  filled: true,
                  fillColor: _cardColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<dynamic>>(
                stream: _apiService.streamTasks(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return Center(
                      child: CircularProgressIndicator(color: _primaryColor),
                    );
                  }

                  final tasks = (snapshot.data ?? [])
                      .map(
                        (m) => TaskModel.fromMap(Map<String, dynamic>.from(m)),
                      )
                      .where((t) => _showInactive || t.isActive)
                      .where(
                        (t) => t.title.toLowerCase().contains(
                          _searchQuery.toLowerCase(),
                        ),
                      )
                      .toList();

                  if (tasks.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.assignment_outlined,
                            size: 70,
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'لا توجد واجبات حالياً',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 90),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return Card(
                        color: _cardColor,
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: task.isActive
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.red.withValues(alpha: 0.3),
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onSecondaryTapUp: (details) => showContextActions(
                            context,
                            details.globalPosition,
                            [
                              (
                                label: 'متابعة الواجب',
                                icon: Icons.assignment_outlined,
                                run: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        TaskMonitoringScreen(task: task),
                                  ),
                                ),
                              ),
                              (
                                label: 'نسخ الواجب',
                                icon: Icons.copy,
                                run: () => _duplicateTask(task),
                              ),
                              (
                                label: 'تعديل الواجب',
                                icon: Icons.edit_outlined,
                                run: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EditTaskScreen(task: task),
                                  ),
                                ),
                              ),
                              (
                                label: 'حذف الواجب',
                                icon: Icons.delete_outline,
                                run: () => _confirmDelete(task),
                              ),
                            ],
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  TaskMonitoringScreen(task: task),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: _priorityColor(
                                        task.priority,
                                      ).withValues(alpha: 0.15),
                                      child: Icon(
                                        _typeIcon(task.type),
                                        color: _priorityColor(task.priority),
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            task.title,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${task.assignmentLabel} • ${task.recurrenceLabel}',
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 11,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!task.isActive)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.red.withValues(
                                            alpha: 0.15,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: const Text(
                                          'منتهي',
                                          style: TextStyle(
                                            color: Colors.redAccent,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      tooltip: 'نسخ',
                                      icon: const Icon(
                                        Icons.copy,
                                        color: Colors.white54,
                                        size: 18,
                                      ),
                                      onPressed: () => _duplicateTask(task),
                                    ),
                                    IconButton(
                                      tooltip: 'تعديل',
                                      icon: const Icon(
                                        Icons.edit,
                                        color: Colors.blue,
                                        size: 18,
                                      ),
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              EditTaskScreen(task: task),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'حذف',
                                      icon: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                        size: 18,
                                      ),
                                      onPressed: () => _confirmDelete(task),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: _primaryColor,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const EditTaskScreen()),
          ),
          child: const Icon(Icons.add, color: Colors.black),
        ),
      ),
    );
  }
}
