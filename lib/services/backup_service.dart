import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/app_backup.dart';
import '../utils/admin_access.dart';
import 'api_service.dart';

enum RestoreMode { missingOnly, merge, replace }

class DataAccessCheck {
  const DataAccessCheck(this.sectionId, this.readable, this.message);
  final String sectionId;
  final bool readable;
  final String message;
}

class RestorePlan {
  RestorePlan._(
    this._records,
    this._before,
    this.mode,
    this.actorUid,
    this.projectId,
    this.safetyBackup,
    this.sectionCounts,
  );
  final List<BackupRecord> _records;
  final Map<String, String?> _before;
  final RestoreMode mode;
  final String actorUid;
  final String projectId;
  final AppBackup safetyBackup;
  final Map<String, int> sectionCounts;
  int get total => _records.length;
  int get existing => _before.values.where((v) => v != null).length;
  int get newRecords => total - existing;
  int get skipped => mode == RestoreMode.missingOnly ? existing : 0;
  int get changes => total - skipped;
}

class RestoreFailure implements Exception {
  RestoreFailure(this.completed, this.cause);
  final int completed;
  final Object cause;
  @override
  String toString() =>
      'توقفت الاستعادة بعد حفظ $completed سجلًا. السبب: $cause. أعد المعاينة قبل المحاولة مجددًا.';
}

class BackupService {
  BackupService() : _firestore = FirebaseFirestore.instance;
  @visibleForTesting
  BackupService.forTesting({
    required FirebaseFirestore firestore,
    required Future<Map<String, dynamic>> Function() authorize,
    required String projectId,
  }) : _firestore = firestore,
       _authorizeOverride = authorize,
       _projectIdOverride = projectId;
  final FirebaseFirestore _firestore;
  Future<Map<String, dynamic>> Function()? _authorizeOverride;
  String? _projectIdOverride;
  String get projectId =>
      _projectIdOverride ?? Firebase.app().options.projectId;
  Future<Map<String, dynamic>> authorize() =>
      (_authorizeOverride ?? AdminAccess.verify)();

  void _checkSelection(Map<String, dynamic> user, Iterable<String> sections) {
    if (!AdminAccess.isAdmin(user)) {
      throw StateError('هذه الأداة مخصصة للإدارة.');
    }
    if (sections.isEmpty) throw StateError('اختر قسمًا واحدًا على الأقل.');
    for (final id in sections) {
      if (BackupSection.byId(id).ownerOnly && !AdminAccess.isOwner(user)) {
        throw StateError('قسم ${BackupSection.byId(id).title} مخصص للمالك.');
      }
    }
  }

  Future<void> _readCollection(
    String path,
    List<BackupRecord> records, {
    List<String> children = const [],
    void Function(int)? onProgress,
  }) async {
    QueryDocumentSnapshot<Map<String, dynamic>>? last;
    while (true) {
      Query<Map<String, dynamic>> query = _firestore
          .collection(path)
          .orderBy(FieldPath.documentId)
          .limit(250);
      if (last != null) query = query.startAfterDocument(last);
      final page = await query.get(const GetOptions(source: Source.server));
      for (final doc in page.docs) {
        records.add(BackupRecord(doc.reference.path, doc.data()));
        if (records.length > AppBackup.maxRecords) {
          throw StateError('صدّر هذا القسم على دفعات أصغر.');
        }
        onProgress?.call(records.length);
        for (final child in children) {
          await _readCollection(
            '${doc.reference.path}/$child',
            records,
            onProgress: onProgress,
          );
        }
      }
      if (page.docs.length < 250) break;
      last = page.docs.last;
    }
  }

  Future<AppBackup> exportSections(
    Set<String> selected, {
    void Function(String, int)? onProgress,
  }) async {
    final user = await authorize();
    _checkSelection(user, selected);
    final sections = <String, List<BackupRecord>>{};
    for (final id in selected) {
      final section = BackupSection.byId(id);
      final records = <BackupRecord>[];
      for (final collection in section.collections) {
        await _readCollection(
          collection,
          records,
          children: section.children[collection] ?? [],
          onProgress: (recordCount) =>
              onProgress?.call(section.title, recordCount),
        );
      }
      sections[id] = records;
    }
    final backup = AppBackup(projectId: projectId, sections: sections);
    backup
        .toBytes(); // Validate serializability before claiming export success.
    return backup;
  }

  AppBackup parse(List<int> bytes) => AppBackup.fromBytes(bytes, _firestore);

  Future<List<DataAccessCheck>> checkReadAccess({
    void Function(int, int)? onProgress,
  }) async {
    final user = await authorize();
    if (!AdminAccess.isAdmin(user)) throw StateError('الفحص مخصص للإدارة.');
    final results = <DataAccessCheck>[];
    for (final section in BackupSection.all) {
      if (section.ownerOnly && !AdminAccess.isOwner(user)) {
        results.add(DataAccessCheck(section.id, false, 'مخصص للمالك'));
      } else {
        try {
          for (final collection in section.collections) {
            final sample = await _firestore
                .collection(collection)
                .limit(1)
                .get(const GetOptions(source: Source.server));
            for (final parent in sample.docs) {
              for (final child in section.children[collection] ?? <String>[]) {
                await parent.reference
                    .collection(child)
                    .limit(1)
                    .get(const GetOptions(source: Source.server));
              }
            }
          }
          results.add(
            DataAccessCheck(section.id, true, 'قراءة متاحة من الخادم'),
          );
        } catch (error) {
          results.add(DataAccessCheck(section.id, false, error.toString()));
        }
      }
      onProgress?.call(results.length, BackupSection.all.length);
    }
    return results;
  }

  Future<RestorePlan> preview(
    AppBackup input,
    Set<String> selected,
    RestoreMode mode, {
    void Function(int, int)? onProgress,
  }) async {
    final user = await authorize();
    _checkSelection(user, selected);
    if (input.projectId != projectId) {
      throw StateError('الملف تابع لمشروع Firebase آخر؛ لن يُستعاد هنا.');
    }
    if (!input.sections.keys.toSet().containsAll(selected)) {
      throw StateError('أقسام مختارة غير موجودة في الملف.');
    }
    // Freeze a detached copy: changing the selected file cannot change this plan.
    final backup = AppBackup.fromBytes(input.toBytes(), _firestore);
    final records = selected.expand((id) => backup.sections[id]!).toList();
    final before = <String, String?>{};
    final safetySections = <String, List<BackupRecord>>{
      for (final id in selected) id: [],
    };
    for (var offset = 0; offset < records.length; offset += 20) {
      final batch = records.skip(offset).take(20).toList();
      final docs = await Future.wait(
        batch.map(
          (r) => _firestore
              .doc(r.path)
              .get(const GetOptions(source: Source.server)),
        ),
      );
      for (var i = 0; i < batch.length; i++) {
        final record = batch[i], doc = docs[i];
        before[record.path] = doc.exists
            ? BackupValue.fingerprint(doc.data())
            : null;
        if (doc.exists) {
          final id = selected.firstWhere(
            (id) => BackupSection.byId(id).allows(record.path),
          );
          safetySections[id]!.add(BackupRecord(record.path, doc.data()!));
        }
      }
      onProgress?.call(before.length, records.length);
    }
    return RestorePlan._(
      records,
      before,
      mode,
      user['uid'].toString(),
      projectId,
      AppBackup(projectId: projectId, sections: safetySections),
      {for (final id in selected) id: backup.sections[id]!.length},
    );
  }

  Future<int> restore(
    RestorePlan plan, {
    void Function(int, int)? onProgress,
  }) async {
    var completed = 0;
    final records = plan._records
        .where(
          (r) =>
              plan.mode != RestoreMode.missingOnly ||
              plan._before[r.path] == null,
        )
        .toList();
    try {
      for (var offset = 0; offset < records.length; offset += 100) {
        final user = await authorize();
        _checkSelection(user, plan.sectionCounts.keys);
        if (user['uid']?.toString() != plan.actorUid ||
            projectId != plan.projectId) {
          throw StateError('تغيّرت الجلسة أو المشروع؛ أعد المعاينة.');
        }
        final batch = records.skip(offset).take(100).toList();
        await _firestore.runTransaction((transaction) async {
          // All reads precede all writes. Re-check the exact previewed state.
          final docs = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final record in batch) {
            docs.add(await transaction.get(_firestore.doc(record.path)));
          }
          for (var i = 0; i < batch.length; i++) {
            final current = docs[i].exists
                ? BackupValue.fingerprint(docs[i].data())
                : null;
            if (current != plan._before[batch[i].path]) {
              throw StateError(
                'تغيّر السجل ${batch[i].path} بعد المعاينة؛ أعد المعاينة لحماية التعديلات الجديدة.',
              );
            }
          }
          for (final record in batch) {
            transaction.set(
              _firestore.doc(record.path),
              record.data,
              SetOptions(merge: plan.mode == RestoreMode.merge),
            );
          }
        });
        completed += batch.length;
        onProgress?.call(completed, records.length);
      }
      return completed;
    } catch (error) {
      throw RestoreFailure(completed, error);
    } finally {
      if (completed > 0) await ApiService().clearAllCache();
    }
  }
}
