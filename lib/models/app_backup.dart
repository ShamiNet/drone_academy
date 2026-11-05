import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

class BackupSection {
  const BackupSection(
    this.id,
    this.title,
    this.collections, {
    this.children = const {},
    this.ownerOnly = false,
  });
  final String id;
  final String title;
  final List<String> collections;
  final Map<String, List<String>> children;
  final bool ownerOnly;

  static const all = [
    BackupSection('users', 'المستخدمون والصلاحيات', [
      'academy_users',
    ], ownerOnly: true),
    BackupSection(
      'trainings',
      'التدريبات والخطوات',
      ['trainings'],
      children: {
        'trainings': ['steps'],
      },
    ),
    BackupSection('results', 'التقييمات وتقدم التدريب', [
      'results',
      'step_progress',
    ]),
    BackupSection('notes', 'الملاحظات اليومية', ['daily_notes']),
    BackupSection(
      'tasks',
      'الواجبات وسجل الإنجاز',
      ['tasks', 'task_progress'],
      children: {
        'task_progress': ['updates'],
      },
    ),
    BackupSection('quizzes', 'الاختبارات والنتائج', [
      'quizzes',
      'quiz_results',
    ]),
    BackupSection('competitions', 'المسابقات والمشاركات', [
      'competitions',
      'competition_entries',
    ]),
    BackupSection('equipment', 'المعدات وسجل الحركة', [
      'equipment',
      'equipment_log',
    ]),
    BackupSection('inventory', 'المخزون وسجل الحركة', [
      'inventory',
      'inventory_log',
    ]),
    BackupSection('schedule', 'البرنامج والخدمات الميدانية', [
      'schedule',
      'daily_schedule',
      'field_duties',
      'field_guards',
    ]),
    BackupSection('terminology', 'المصطلحات والتحديات والجولات', [
      'terminology',
      'terminology_challenges',
      'terminology_sessions',
    ], ownerOnly: true),
    BackupSection('organization', 'الهيكل التنظيمي', [
      'org_nodes',
      'academy_org_audit',
    ], ownerOnly: true),
    BackupSection('favorites', 'المفضلة', [
      'user_favorites',
      'user_favorite_competitions',
    ], ownerOnly: true),
    BackupSection('notifications', 'التعميمات والإشعارات', [
      'notifications',
      'user_notifications',
    ], ownerOnly: true),
    BackupSection('system', 'إعدادات التطبيق والأجهزة المحظورة', [
      'app_config',
      'app_status',
      'blocked_devices',
    ], ownerOnly: true),
    BackupSection('errors', 'سجلات الأخطاء', [
      'system_errors',
    ], ownerOnly: true),
  ];
  static BackupSection byId(String id) => all.firstWhere(
    (s) => s.id == id,
    orElse: () => throw FormatException('قسم غير معروف: $id'),
  );
  bool allows(String path) {
    if (!validDocumentPath(path)) return false;
    final parts = path.split('/');
    return collections.contains(parts[0]) &&
        (parts.length == 2 ||
            (parts.length == 4 &&
                (children[parts[0]] ?? []).contains(parts[2])));
  }

  static bool validDocumentPath(String path) {
    final parts = path.split('/');
    return parts.length.isEven &&
        parts.every(
          (s) =>
              s.isNotEmpty &&
              s != '.' &&
              s != '..' &&
              utf8.encode(s).length <= 1500 &&
              !s.contains('\u0000'),
        );
  }
}

/// Every map/list is explicitly tagged, so user data cannot collide with tags.
class BackupValue {
  static dynamic encode(dynamic value) {
    if (value == null || value is String || value is bool || value is int) {
      return value;
    }
    if (value is double) {
      return value.isFinite ? value : {'t': 'double', 'v': value.toString()};
    }
    if (value is Timestamp) {
      return {'t': 'timestamp', 's': value.seconds, 'n': value.nanoseconds};
    }
    if (value is DateTime) return encode(Timestamp.fromDate(value));
    if (value is GeoPoint) {
      return {'t': 'geo', 'lat': value.latitude, 'lng': value.longitude};
    }
    if (value is DocumentReference) return {'t': 'reference', 'v': value.path};
    if (value is Blob) return {'t': 'bytes', 'v': base64Encode(value.bytes)};
    if (value is Uint8List) return {'t': 'bytes', 'v': base64Encode(value)};
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {
        't': 'map',
        'v': {for (final key in keys) key: encode(value[key])},
      };
    }
    if (value is List) return {'t': 'list', 'v': value.map(encode).toList()};
    throw FormatException('نوع بيانات غير مدعوم: ${value.runtimeType}');
  }

  static dynamic decode(
    dynamic value,
    FirebaseFirestore firestore, [
    int depth = 0,
  ]) {
    if (depth > 80) {
      throw const FormatException('تداخل البيانات يتجاوز الحد المسموح.');
    }
    if (value == null || value is String || value is bool || value is num) {
      return value;
    }
    if (value is! Map) throw const FormatException('ترميز بيانات غير صالح.');
    switch (value['t']) {
      case 'map':
        final map = value['v'];
        if (map is! Map) throw const FormatException('خريطة غير صالحة.');
        return map.map(
          (key, v) => MapEntry(key.toString(), decode(v, firestore, depth + 1)),
        );
      case 'list':
        if (value['v'] is! List) {
          throw const FormatException('قائمة غير صالحة.');
        }
        return (value['v'] as List)
            .map((v) => decode(v, firestore, depth + 1))
            .toList();
      case 'timestamp':
        final s = value['s'], n = value['n'];
        if (s is! int || n is! int || n < 0 || n >= 1000000000) {
          throw const FormatException('تاريخ غير صالح.');
        }
        return Timestamp(s, n);
      case 'geo':
        return GeoPoint(
          (value['lat'] as num).toDouble(),
          (value['lng'] as num).toDouble(),
        );
      case 'bytes':
        return Blob(base64Decode(value['v'] as String));
      case 'reference':
        if (value['v'] is! String ||
            !BackupSection.validDocumentPath(value['v'])) {
          throw const FormatException('مرجع غير صالح.');
        }
        return firestore.doc(value['v'] as String);
      case 'double':
        if (!['NaN', 'Infinity', '-Infinity'].contains(value['v'])) {
          throw const FormatException('عدد غير صالح.');
        }
        return double.parse(value['v'] as String);
      default:
        throw const FormatException('نوع بيانات غير معروف.');
    }
  }

  static String fingerprint(dynamic value) =>
      sha256.convert(utf8.encode(jsonEncode(encode(value)))).toString();
}

class BackupRecord {
  const BackupRecord(this.path, this.data);
  final String path;
  final Map<String, dynamic> data;
  Map<String, dynamic> toJson() => {
    'path': path,
    'data': BackupValue.encode(data),
  };
}

class AppBackup {
  AppBackup({
    required this.projectId,
    required this.sections,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().toUtc();
  static const maxBytes = 50 * 1024 * 1024;
  static const maxRecords = 50000;
  final String projectId;
  final DateTime createdAt;
  final Map<String, List<BackupRecord>> sections;
  int get count => sections.values.fold(0, (n, records) => n + records.length);
  Map<String, dynamic> _payload() => {
    'format': 'drone-academy-backup',
    'version': 1,
    'projectId': projectId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'sections': {
      for (final id in (sections.keys.toList()..sort()))
        id:
            (List<BackupRecord>.of(sections[id]!)
                  ..sort((a, b) => a.path.compareTo(b.path)))
                .map((r) => r.toJson())
                .toList(),
    },
  };
  Uint8List toBytes() {
    if (count > maxRecords) {
      throw const FormatException('النسخة كبيرة؛ صدّر الأقسام بشكل منفصل.');
    }
    final payload = _payload();
    final digest = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    final bytes = Uint8List.fromList(
      utf8.encode(jsonEncode({...payload, 'sha256': digest})),
    );
    if (bytes.length > maxBytes) {
      throw const FormatException(
        'حجم النسخة يتجاوز 50 ميغابايت؛ قسّم التصدير.',
      );
    }
    return bytes;
  }

  static AppBackup fromBytes(List<int> bytes, FirebaseFirestore firestore) {
    if (bytes.length > maxBytes) {
      throw const FormatException('حجم الملف يتجاوز 50 ميغابايت.');
    }
    final raw = jsonDecode(
      utf8.decode(bytes).replaceFirst(RegExp('^\uFEFF'), ''),
    );
    if (raw is! Map ||
        raw['format'] != 'drone-academy-backup' ||
        raw['version'] != 1) {
      throw const FormatException(
        'هذا ليس ملف نسخة مدعومًا. النسخ القديمة التي فقدت معرّفات السجلات لا يمكن استعادتها بأمان.',
      );
    }
    final payload = Map<String, dynamic>.from(raw)..remove('sha256');
    final expected = sha256
        .convert(utf8.encode(jsonEncode(payload)))
        .toString();
    if (raw['sha256'] != expected) {
      throw const FormatException(
        'فشل التحقق من سلامة الملف؛ الملف معدّل أو تالف.',
      );
    }
    if (raw['projectId'] is! String ||
        (raw['projectId'] as String).isEmpty ||
        raw['sections'] is! Map) {
      throw const FormatException('بيانات النسخة ناقصة.');
    }
    final date = DateTime.tryParse(raw['createdAt']?.toString() ?? '');
    if (date == null) throw const FormatException('تاريخ النسخة غير صالح.');
    final sections = <String, List<BackupRecord>>{};
    final seen = <String>{};
    for (final entry in (raw['sections'] as Map).entries) {
      final section = BackupSection.byId(entry.key.toString());
      if (entry.value is! List) {
        throw const FormatException('قائمة السجلات غير صالحة.');
      }
      sections[section.id] = [];
      for (final record in entry.value as List) {
        if (section.id == 'users' &&
            record is Map &&
            record['path'] is String &&
            (record['path'] as String).startsWith('users/')) {
          throw const FormatException(
            'نسخة الحسابات تستخدم ملفات users المشتركة القديمة؛ لا تُستعاد أدوارها تلقائيًا. صدّر ملفات الأكاديمية المحمية من النسخة الحالية.',
          );
        }
        if (record is! Map ||
            record['path'] is! String ||
            !section.allows(record['path'])) {
          throw const FormatException('مسار سجل غير مسموح في هذا القسم.');
        }
        if (!seen.add(record['path'])) {
          throw const FormatException('يوجد معرّف سجل مكرر.');
        }
        if (seen.length > maxRecords) {
          throw const FormatException('عدد السجلات يتجاوز الحد المسموح.');
        }
        final decoded = BackupValue.decode(record['data'], firestore);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('بيانات السجل غير صالحة.');
        }
        sections[section.id]!.add(BackupRecord(record['path'], decoded));
      }
    }
    if (sections.isEmpty) {
      throw const FormatException('الملف لا يحتوي أقسامًا.');
    }
    return AppBackup(
      projectId: raw['projectId'],
      sections: sections,
      createdAt: date,
    );
  }
}
