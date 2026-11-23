import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/task_monitoring_screen.dart
//
// لوحة متابعة واجب معيّن (للأونر/الأدمن): إحصائيات، قائمة المستهدفين مع
// نسبة تقدمهم وحالتهم، سجل زمني تفصيلي لكل تحديث (مع الصور)، وتقارير PDF/CSV.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/export_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:drone_academy/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

class TaskMonitoringScreen extends StatefulWidget {
  final TaskModel task;
  const TaskMonitoringScreen({super.key, required this.task});

  @override
  State<TaskMonitoringScreen> createState() => _TaskMonitoringScreenState();
}

class _TaskMonitoringScreenState extends State<TaskMonitoringScreen> {
  final ApiService _apiService = ApiService();
  bool _isGeneratingReport = false;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return Colors.green;
      case 'overdue':
        return Colors.redAccent;
      case 'in_progress':
        return Colors.blueAccent;
      default:
        return Colors.grey;
    }
  }

  Future<void> _generateReport({required bool asCsv}) async {
    setState(() => _isGeneratingReport = true);
    try {
      final progressRaw = await _apiService.fetchTaskProgressForTask(
        widget.task.id,
      );
      final progressList = progressRaw
          .map((m) => TaskProgressModel.fromMap(Map<String, dynamic>.from(m)))
          .toList();

      if (asCsv) {
        final path = await ExportService.exportTaskReportCsv(
          widget.task,
          progressList,
        );
        if (!mounted) return;
        AppNotifications.showSuccess(context, 'تم حفظ التقرير في: $path');
      } else {
        final doc = await createTaskReportPdfDocument(
          task: widget.task,
          progressList: progressList,
          creatorName:
              ApiService.currentUser?['displayName']?.toString() ?? 'الإدارة',
        );
        await Printing.layoutPdf(onLayout: (format) => doc.save());
      }
    } catch (e) {
      if (!mounted) return;
      AppNotifications.showError(context, 'فشل إنشاء التقرير: $e');
    } finally {
      if (mounted) setState(() => _isGeneratingReport = false);
    }
  }

  void _showProgressDetails(TaskProgressModel progress) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _cardColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _ProgressDetailSheet(progress: progress),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: _primaryColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            value.toString(),
            style: TextStyle(
              color: color,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            task.title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            PopupMenuButton<String>(
              icon: _isGeneratingReport
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf, color: Colors.white),
              onSelected: (value) => _generateReport(asCsv: value == 'csv'),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'pdf', child: Text('تقرير PDF')),
                PopupMenuItem(value: 'csv', child: Text('تصدير CSV')),
              ],
            ),
          ],
        ),
        body: StreamBuilder<List<dynamic>>(
          stream: _apiService.streamTaskProgressForTask(task.id),
          builder: (context, snapshot) {
            final progressList = (snapshot.data ?? [])
                .map(
                  (m) =>
                      TaskProgressModel.fromMap(Map<String, dynamic>.from(m)),
                )
                .toList();

            final completedCount = progressList
                .where((p) => p.isCompleted)
                .length;
            final overdueCount = progressList.where((p) => p.isOverdue).length;
            final inProgressCount = progressList
                .where((p) => p.isInProgress)
                .length;
            final pendingCount = progressList.where((p) => p.isPending).length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (task.description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            task.description,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      _infoRow(Icons.category, task.typeLabel),
                      _infoRow(Icons.groups, task.assignmentLabel),
                      _infoRow(Icons.repeat, task.recurrenceLabel),
                      _infoRow(Icons.flag, 'الأولوية: ${task.priorityLabel}'),
                      _infoRow(Icons.camera_alt, task.photoRequirementLabel),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _statCard('منجز', completedCount, Colors.green),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statCard(
                        'قيد التنفيذ',
                        inProgressCount,
                        Colors.blueAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _statCard('متأخر', overdueCount, Colors.redAccent),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statCard('لم يبدأ', pendingCount, Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'المستخدمون المستهدفون',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                if (progressList.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                      child: Text(
                        'لا يوجد تقدم مسجل بعد',
                        style: TextStyle(color: Colors.white38),
                      ),
                    ),
                  )
                else
                  ...progressList.map(
                    (progress) => Card(
                      color: _cardColor,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _showProgressDetails(progress),
                        title: Text(
                          progress.userName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress.percent / 100,
                                minHeight: 6,
                                backgroundColor: Colors.white12,
                                color: _statusColor(progress.status),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              progress.progressLabel,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        trailing: Container(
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
                            progress.statusLabel,
                            style: TextStyle(
                              color: _statusColor(progress.status),
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProgressDetailSheet extends StatefulWidget {
  final TaskProgressModel progress;
  const _ProgressDetailSheet({required this.progress});

  @override
  State<_ProgressDetailSheet> createState() => _ProgressDetailSheetState();
}

class _ProgressDetailSheetState extends State<_ProgressDetailSheet> {
  final ApiService _apiService = ApiService();
  List<TaskProgressUpdateEntry> _updates = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await _apiService.fetchTaskProgressUpdates(widget.progress.id);
    if (!mounted) return;
    setState(() {
      _updates = raw
          .map(
            (m) =>
                TaskProgressUpdateEntry.fromMap(Map<String, dynamic>.from(m)),
          )
          .toList();
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Text(
                widget.progress.userName,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Text(
                widget.progress.taskTitle,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                'التقدم الحالي: ${widget.progress.progressLabel}',
                style: const TextStyle(color: Colors.white70),
              ),
              const Divider(color: Colors.white24),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _updates.isEmpty
                    ? const Center(
                        child: Text(
                          'لا يوجد سجل تحديثات بعد',
                          style: TextStyle(color: Colors.white38),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: _updates.length,
                        itemBuilder: (context, index) {
                          final update = _updates[index];
                          return ListTile(
                            leading: update.photoUrl.isNotEmpty
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: CachedNetworkImage(
                                      imageUrl: update.photoUrl,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                        ),
                                      ),
                                    ),
                                  )
                                : const CircleAvatar(child: Icon(Icons.update)),
                            title: Text(
                              'القيمة: ${update.value} (${update.percent}%)',
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (update.note.isNotEmpty)
                                  Text(
                                    update.note,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                if (update.createdAt != null)
                                  Text(
                                    DateFormat(
                                      'yyyy-MM-dd HH:mm',
                                    ).format(update.createdAt!),
                                    style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 10,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
