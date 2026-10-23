// lib/services/app_data_exporter.dart
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:drone_academy/utils/app_notifications.dart';

class AppDataExporter {
  static Future<List<dynamic>> _fetchCollection(String collectionName) async {
    final snapshot = await FirebaseFirestore.instance
        .collection(collectionName)
        .get();

    return snapshot.docs.map((doc) {
      final data = doc.data();
      data['id'] = doc.id;
      return data;
    }).toList();
  }

  static Future<void> exportAllApiData(BuildContext context) async {
    AppNotifications.showInfo(context, 'جاري سحب كافة البيانات من Firestore وتجميعها...');

    try {
      final Map<String, dynamic> fullBackup = {
        'users': await _fetchCollection('users'),
        'trainings': await _fetchCollection('trainings'),
        'equipment': await _fetchCollection('equipment'),
        'inventory': await _fetchCollection('inventory'),
        'quizzes': await _fetchCollection('quizzes'),
        'quiz_results': await _fetchCollection('quiz_results'),
        'tasks': await _fetchCollection('tasks'),
        'competitions': await _fetchCollection('competitions'),
        'competition_entries': await _fetchCollection('competition_entries'),
        'daily_notes': await _fetchCollection('daily_notes'),
        'schedule': await _fetchCollection('schedule'),
        'terminology': await _fetchCollection('terminology'),
        'results': await _fetchCollection('results'),
      };

      final jsonString = const JsonEncoder.withIndent('  ').convert(fullBackup);

      Directory? directory;
      if (Platform.isAndroid) {
        directory = Directory('/storage/emulated/0/Download');
        if (!await directory.exists()) {
          directory = await getExternalStorageDirectory();
        }
      } else {
        directory = await getApplicationDocumentsDirectory();
      }

      final fileName =
          'drone_academy_backup_${DateTime.now().millisecondsSinceEpoch}.json';
      final file = File('${directory!.path}/$fileName');
      await file.writeAsString(jsonString);

      if (context.mounted) {
        AppNotifications.showSuccess(
          context,
          'تم حفظ النسخة بنجاح في مجلد التنزيلات:\n$fileName',
          title: 'اكتمل السحب بنجاح 💾',
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppNotifications.showError(context, 'فشل سحب البيانات من Firestore: $e');
      }
    }
  }
}
