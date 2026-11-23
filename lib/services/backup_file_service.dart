import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import '../models/app_backup.dart';

class BackupFileService {
  Future<String?> save(
    AppBackup backup, {
    String prefix = 'drone_backup',
  }) async {
    final date = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp('[:.]'),
      '-',
    );
    final fileName = '${prefix}_$date.json';
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: backup.toBytes(),
      mimeType: 'application/json',
      dialogTitle: 'حفظ النسخة الاحتياطية',
    );
    return kIsWeb ? fileName : uri?.toString();
  }

  Future<List<int>?> pick() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'اختيار نسخة للاستعادة',
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return null;
    if (await file.length() > AppBackup.maxBytes) {
      throw const FormatException('حجم الملف يتجاوز 50 ميغابايت.');
    }
    return file.readAsBytes();
  }
}
