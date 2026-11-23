import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import '../widgets/context_actions.dart';
// lib/screens/my_tasks_screen.dart

import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:drone_academy/screens/task_progress_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';

class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  late TabController _tabController;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  // مفتاح فرعي لإجبار استرجاع البيانات الفوري وتخطي الكاش
  int _refreshCounter = 0;
  Timer? _startTimer;
  DateTime? _nextStart;
  void _scheduleUnlock(List<_TaskEntry> entries) {
    final future =
        entries
            .map((entry) => entry.task.startDate)
            .whereType<DateTime>()
            .where((date) => date.isAfter(DateTime.now()))
            .toList()
          ..sort();
    final next = future.isEmpty ? null : future.first;
    if (next == _nextStart) return;
    _nextStart = next;
    _startTimer?.cancel();
    if (next != null) {
      _startTimer = Timer(
        next.difference(DateTime.now()) + const Duration(milliseconds: 100),
        () {
          if (mounted) setState(() => _nextStart = null);
        },
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  // دالة التحديث اليدوي لتنظيف كاش الواجبات المحددة للمستخدم وإعادة البناء المباشر
  Future<void> _handleManualRefresh(String uid) async {
    // إجبار محرك الـ ApiService الاستراتيجي على تنظيف الكاشات الخاصة بالمهام لضمان جلب بيانات حية
    await _apiService.clearAllCache();
    if (mounted) {
      setState(() {
        _refreshCounter++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث قائمة الواجبات بنجاح 🔄'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return Colors.green;
      case 'overdue':
        return Colors.redAccent;
      case 'in_progress':
        return Colors.blueAccent;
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

  @override
  Widget build(BuildContext context) {
    final uid =
        (ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'])
            ?.toString();

    if (uid == null) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: _bgColor,
          body: const Center(
            child: Text(
              'يجب تسجيل الدخول لعرض الواجبات',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      );
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        key: ValueKey(
          'refresh_key_$_refreshCounter',
        ), // إجبار الإطار على إعادة البناء الهيكلي عند الضغط
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text(
            'واجباتي',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              tooltip: 'تحديث البيانات',
              onPressed: () => _handleManualRefresh(uid),
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: _primaryColor,
            labelColor: _primaryColor,
            unselectedLabelColor: Colors.white54,
            tabs: const [
              Tab(text: 'اليوم'),
              Tab(text: 'متأخر'),
              Tab(text: 'منجز'),
            ],
          ),
        ),
        body: StreamBuilder<List<dynamic>>(
          stream: _apiService.streamMyTasks(uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return Center(
                child: CircularProgressIndicator(color: _primaryColor),
              );
            }

            final items = (snapshot.data ?? [])
                .map((m) => Map<String, dynamic>.from(m))
                .toList();

            final entries = items.map((item) {
              final task = TaskModel.fromMap(item);
              final progress = TaskProgressModel.fromMap(
                Map<String, dynamic>.from(item['progress'] ?? {}),
              );
              return _TaskEntry(task: task, progress: progress);
            }).toList();

            _scheduleUnlock(entries);
            final todayEntries = entries
                .where((e) => e.progress.isPending || e.progress.isInProgress)
                .toList();
            final overdueEntries = entries
                .where((e) => e.progress.isOverdue)
                .toList();
            final completedEntries = entries
                .where((e) => e.progress.isCompleted)
                .toList();

            return TabBarView(
              controller: _tabController,
              children: [
                _buildList(
                  todayEntries,
                  emptyLabel: 'لا توجد واجبات مستحقة اليوم 🎉',
                ),
                _buildList(
                  overdueEntries,
                  emptyLabel: 'لا توجد واجبات متأخرة، أحسنت!',
                ),
                _buildList(
                  completedEntries,
                  emptyLabel: 'لا توجد واجبات منجزة بعد',
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildList(List<_TaskEntry> entries, {required String emptyLabel}) {
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.assignment_turned_in_outlined,
              size: 60,
              color: Colors.white.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 12),
            Text(emptyLabel, style: const TextStyle(color: Colors.white54)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final task = entry.task;
        final progress = entry.progress;
        final locked = !task.hasStarted(DateTime.now());

        return Card(
          color: _cardColor,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onSecondaryTapUp: locked
                ? null
                : (details) =>
                      showContextActions(context, details.globalPosition, [
                        (
                          label: 'فتح تقدم الواجب',
                          icon: Icons.assignment_outlined,
                          run: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TaskProgressScreen(
                                task: task,
                                progress: progress,
                              ),
                            ),
                          ),
                        ),
                      ]),
            onTap: locked
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          TaskProgressScreen(task: task, progress: progress),
                    ),
                  ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: _statusColor(
                          progress.status,
                        ).withValues(alpha: 0.15),
                        child: Icon(
                          locked
                              ? Icons.lock_clock_outlined
                              : _typeIcon(task.type),
                          color: _statusColor(progress.status),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                              locked
                                  ? 'متاح ابتداءً من ${DateFormat('yyyy-MM-dd HH:mm').format(task.startDate!)}'
                                  : progress.progressLabel,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor(
                            progress.status,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          locked ? 'لم يحن موعده' : progress.statusLabel,
                          style: TextStyle(
                            color: _statusColor(progress.status),
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress.percent / 100,
                      minHeight: 7,
                      backgroundColor: Colors.white12,
                      color: _statusColor(progress.status),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TaskEntry {
  final TaskModel task;
  final TaskProgressModel progress;
  _TaskEntry({required this.task, required this.progress});
}
