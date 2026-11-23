import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/civil_training_program.dart';
import 'api_service.dart';
import '../utils/admin_access.dart';

class CivilProgramRepository {
  static const collection = 'academy_training_programs';

  Future<List<TrainingMap>> trainings() async {
    await AdminAccess.verify();
    final result = await FirebaseFirestore.instance
        .collection('trainings')
        .limit(1001)
        .get(const GetOptions(source: Source.server));
    if (result.docs.length > 1000) {
      throw StateError('عدد التدريبات يتجاوز حد العرض.');
    }
    final rows = result.docs
        .map((doc) => <String, dynamic>{...doc.data(), 'id': doc.id})
        .toList();
    rows.sort((a, b) {
      final level = _number(a['level']).compareTo(_number(b['level']));
      return level != 0
          ? level
          : _number(a['order']).compareTo(_number(b['order']));
    });
    return rows;
  }

  int _number(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;

  Future<List<CivilLesson>> lessons(
    Set<String> ids,
    int minutes, {
    bool expandStepsAsLessons = false,
  }) async {
    await AdminAccess.verify();

    final fetchedTrainings = <TrainingMap>[];
    for (final id in ids) {
      final ref = FirebaseFirestore.instance.collection('trainings').doc(id);
      final trainingDoc = await ref.get(
        const GetOptions(source: Source.server),
      );
      final training = trainingDoc.data();
      if (training == null) {
        throw StateError('أحد التدريبات حُذف. حدّث القائمة.');
      }
      final level = _number(training['level']);
      if (level < 1) {
        throw StateError('مستوى التدريب «${training['title']}» غير محدد.');
      }
      fetchedTrainings.add(<String, dynamic>{...training, 'id': id});
    }

    fetchedTrainings.sort((a, b) {
      final lvlCmp = _number(a['level']).compareTo(_number(b['level']));
      return lvlCmp != 0
          ? lvlCmp
          : _number(a['order']).compareTo(_number(b['order']));
    });

    final result = <CivilLesson>[];
    for (final training in fetchedTrainings) {
      final id = training['id'] as String;
      final level = _number(training['level']);
      final title = training['title']?.toString().trim() ?? '';
      if (title.isEmpty) throw StateError('أحد التدريبات بلا عنوان.');

      final snapshot = await FirebaseFirestore.instance
          .collection('trainings')
          .doc(id)
          .collection('steps')
          .limit(121)
          .get(const GetOptions(source: Source.server));

      final steps =
          snapshot.docs
              .map((doc) => <String, dynamic>{...doc.data(), 'id': doc.id})
              .toList()
            ..sort(
              (a, b) => _number(a['order']).compareTo(_number(b['order'])),
            );

      final stepTitles = steps
          .map((s) => s['title']?.toString().trim() ?? '')
          .where((t) => t.isNotEmpty && t != '.')
          .toList();

      if (!expandStepsAsLessons) {
        result.add(
          CivilLesson(
            id: id,
            trainingId: id,
            trainingTitle: title,
            title: title,
            level: level,
            minutes: minutes,
            steps: stepTitles,
          ),
        );
      } else {
        final effectiveSteps = steps.isEmpty
            ? <TrainingMap>[
                <String, dynamic>{'id': 'overview', 'title': title},
              ]
            : steps;
        for (final step in effectiveSteps) {
          final stepTitle = step['title']?.toString().trim() ?? '';
          result.add(
            CivilLesson(
              id: '$id:${step['id']}',
              trainingId: id,
              trainingTitle: title,
              title: (stepTitle.isNotEmpty && stepTitle != '.')
                  ? stepTitle
                  : title,
              level: level,
              minutes: minutes,
            ),
          );
        }
      }

      if (result.length > 1000) {
        throw StateError('عدد الوحدات المختارة يتجاوز 1000 درس.');
      }
    }
    return result;
  }

  String get _localKey {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final profile = ApiService.currentUser;
    if (uid == null ||
        !AdminAccess.isAdmin(profile) ||
        (profile?['uid'] ?? profile?['id']) != uid) {
      throw StateError('سجّل الدخول بحساب إداري.');
    }
    return 'academy_civil_programs_$uid';
  }

  Future<void> saveLocal(CivilTrainingProgram program) async {
    final prefs = SharedPreferencesAsync();
    final key = _localKey;
    await prefs.setString('$key:${program.id}', jsonEncode(program.toJson()));
  }

  Future<List<CivilTrainingProgram>> localPrograms() async {
    final prefix = '$_localKey:';
    final prefs = SharedPreferencesAsync();
    final keys =
        (await prefs.getKeys()).where((key) => key.startsWith(prefix)).toList()
          ..sort((a, b) => b.compareTo(a));
    final programs = <CivilTrainingProgram>[];
    for (final key in keys.take(40)) {
      try {
        final row = await prefs.getString(key);
        if (row != null) {
          programs.add(
            CivilTrainingProgram.fromJson(
              TrainingMap.from(jsonDecode(row) as Map),
            ),
          );
        }
      } catch (_) {}
    }
    return programs;
  }

  Future<void> saveCloud(CivilTrainingProgram program) async {
    final actor = await AdminAccess.verify();
    final data = program.toJson();
    if (utf8.encode(jsonEncode(data)).length > 700000) {
      throw StateError('حجم البرنامج كبير جدًا.');
    }
    await FirebaseFirestore.instance.collection(collection).doc(program.id).set(
      {
        ...data,
        'savedBy': actor['uid'],
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
  }

  Future<List<CivilTrainingProgram>> cloudPrograms() async {
    await AdminAccess.verify();
    final snapshot = await FirebaseFirestore.instance
        .collection(collection)
        .orderBy('updatedAt', descending: true)
        .limit(30)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs
        .map((doc) => CivilTrainingProgram.fromJson(doc.data()))
        .toList();
  }

  Future<void> download(CivilTrainingProgram program) async {
    final uri = await FilePicker.saveFile(
      fileName: 'training-program-${program.id}.json',
      bytes: Uint8List.fromList(utf8.encode(jsonEncode(program.toJson()))),
      mimeType: 'application/json',
    );
    if (!kIsWeb && uri == null) throw StateError('أُلغي حفظ الملف.');
  }
}
