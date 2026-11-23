import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:intl/intl.dart';
import 'backup_service.dart';
import 'backup_file_service.dart';
import '../models/app_backup.dart';
import '../utils/admin_access.dart';

class ExportService {
  static Future<String> exportDatabase() async {
    final service = BackupService();
    final actor = await service.authorize();
    final sections = BackupSection.all
        .where((s) => !s.ownerOnly || AdminAccess.isOwner(actor))
        .map((s) => s.id)
        .toSet();
    final backup = await service.exportSections(sections);
    final path = await BackupFileService().save(backup);
    return path == null ? 'أُلغي الحفظ.' : 'تم حفظ النسخة في: $path';
  }

  /// تصدير تقرير واجب معيّن (بمشاركيه وتقدمهم) إلى ملف CSV بسيط
  static Future<String> exportTaskReportCsv(
    TaskModel task,
    List<TaskProgressModel> progressList,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('الاسم,الدور,الهدف/الإنجاز,النسبة,الحالة,آخر تحديث');
    for (final p in progressList) {
      final lastUpdate = p.lastUpdateAt != null
          ? DateFormat('yyyy-MM-dd HH:mm').format(p.lastUpdateAt!)
          : '';
      buffer.writeln(
        [
          _csvEscape(p.userName),
          _csvEscape(p.userRole),
          _csvEscape(p.progressLabel),
          '${p.percent}%',
          _csvEscape(p.statusLabel),
          lastUpdate,
        ].join(','),
      );
    }

    final safeTitle = task.title.replaceAll(
      RegExp(r'[^\w\u0600-\u06FF]+'),
      '_',
    );
    final fileName =
        'task_report_${safeTitle}_${DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now())}.csv';
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode('\uFEFF${buffer.toString()}')),
      mimeType: 'text/csv',
      dialogTitle: 'حفظ تقرير الواجب',
    );
    if (kIsWeb) return fileName;
    if (uri == null) throw StateError('أُلغي حفظ التقرير.');
    return uri.toString();
  }

  static String _csvEscape(String value) {
    if (RegExp(r'^[=+\-@\t\r]').hasMatch(value)) value = "'$value";
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
