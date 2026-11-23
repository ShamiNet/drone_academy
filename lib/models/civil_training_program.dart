import 'dart:convert';
import 'package:crypto/crypto.dart';

typedef TrainingMap = Map<String, dynamic>;

String _plain(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[\\u064B-\\u065F\\u0670\\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي');

/// تصنيف وصفي للتدريب دون حظر أو استبعاد أي تدريب من الخطة.
String classifyTrainingTopic(TrainingMap training, List<TrainingMap> steps) {
  final text = _plain(
    [
      for (final item in [training, ...steps])
        for (final key in ['title', 'description']) item[key]?.toString() ?? '',
    ].join(' '),
  );
  if (RegExp(r'قذيف|قذائف|ذخير|مقنبل|رماي|رمي|اسقاط').hasMatch(text)) {
    return 'عمليات خاصة وحمولات';
  }
  if (RegExp(r'تشويش|تكتيك|استطلاع|تمويه|atti|حرب').hasMatch(text)) {
    return 'تكتيك واستطلاع';
  }
  return 'أساسيات وتشغيل';
}

/// إتاحة جميع التدريبات للشمل في البرنامج التدريبي دون استبعاد.
bool isCivilTraining(TrainingMap training, List<TrainingMap> steps) {
  return (training['title']?.toString().trim().isNotEmpty ?? false);
}

class CivilLesson {
  const CivilLesson({
    required this.id,
    required this.trainingId,
    required this.trainingTitle,
    required this.title,
    required this.level,
    required this.minutes,
    this.steps = const [],
  });

  final String id, trainingId, trainingTitle, title;
  final int level, minutes;
  final List<String> steps;

  TrainingMap toJson() => {
    'id': id,
    'trainingId': trainingId,
    'trainingTitle': trainingTitle,
    'title': title,
    'level': level,
    'minutes': minutes,
    if (steps.isNotEmpty) 'steps': steps,
  };

  factory CivilLesson.fromJson(TrainingMap data) {
    final rawSteps = data['steps'];
    final parsedSteps = rawSteps is List
        ? rawSteps.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    final lesson = CivilLesson(
      id: data['id'] as String,
      trainingId: data['trainingId'] as String,
      trainingTitle: data['trainingTitle'] as String,
      title: data['title'] as String,
      level: (data['level'] as num).toInt(),
      minutes: (data['minutes'] as num).toInt(),
      steps: parsedSteps,
    );
    if (lesson.id.isEmpty ||
        lesson.level < 1 ||
        lesson.minutes < 5 ||
        lesson.minutes > 720) {
      throw const FormatException('بيانات درس غير صالحة.');
    }
    return lesson;
  }
}

class CivilTrainingProgram {
  const CivilTrainingProgram({
    required this.id,
    required this.name,
    required this.start,
    required this.days,
    required this.dailyMinutes,
    required this.sourceHash,
  });

  final String id, name, sourceHash;
  final DateTime start;
  final List<List<CivilLesson>> days;
  final int dailyMinutes;

  int get lessonCount => days.fold(0, (sum, day) => sum + day.length);
  int get totalMinutes =>
      days.expand((day) => day).fold(0, (sum, row) => sum + row.minutes);
  DateTime dateFor(int index) =>
      DateTime(start.year, start.month, start.day + index);

  CivilTrainingProgram move(String lessonId, int target) {
    if (target < 0 || target >= days.length) {
      throw RangeError.index(target, days);
    }
    final lesson = days
        .expand((day) => day)
        .firstWhere((row) => row.id == lessonId);
    final result = [
      for (final day in days) day.where((row) => row.id != lessonId).toList(),
    ];
    result[target].add(lesson);
    return CivilTrainingProgram(
      id: id,
      name: name,
      start: start,
      days: result,
      dailyMinutes: dailyMinutes,
      sourceHash: sourceHash,
    );
  }

  TrainingMap toJson() => {
    'schema': 1,
    'id': id,
    'name': name,
    'start':
        '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
    'dailyMinutes': dailyMinutes,
    'sourceHash': sourceHash,
    'days': [
      for (final day in days)
        {
          'lessons': [for (final row in day) row.toJson()],
        },
    ],
  };

  factory CivilTrainingProgram.fromJson(TrainingMap data) {
    if (data['schema'] != 1) {
      throw const FormatException('نسخة البرنامج غير مدعومة.');
    }
    final program = CivilTrainingProgram(
      id: data['id'] as String,
      name: data['name'] as String,
      start: DateTime.parse(data['start'] as String),
      dailyMinutes: (data['dailyMinutes'] as num).toInt(),
      sourceHash: data['sourceHash'] as String,
      days: [
        for (final day in data['days'] as List)
          [
            for (final row in (day is Map ? day['lessons'] : day) as List)
              CivilLesson.fromJson(TrainingMap.from(row as Map)),
          ],
      ],
    );
    final ids = program.days.expand((day) => day).map((row) => row.id).toSet();
    if (program.days.isEmpty ||
        program.days.length > 180 ||
        program.lessonCount == 0 ||
        program.lessonCount > 1000 ||
        ids.length != program.lessonCount ||
        program.dailyMinutes < 30 ||
        program.dailyMinutes > 720 ||
        program.name.trim().isEmpty) {
      throw const FormatException('بيانات البرنامج غير صالحة.');
    }
    return program;
  }
}

CivilTrainingProgram planCivilProgram({
  required String id,
  required String name,
  required DateTime start,
  required int dayCount,
  required int dailyMinutes,
  required List<CivilLesson> lessons,
}) {
  if (dayCount < 1 ||
      dayCount > 180 ||
      lessons.isEmpty ||
      lessons.length > 1000 ||
      dailyMinutes < 30 ||
      dailyMinutes > 720 ||
      name.trim().isEmpty ||
      lessons.map((row) => row.id).toSet().length != lessons.length) {
    throw const FormatException('تحقّق من المدة والمواد المختارة.');
  }

  var remaining = lessons.fold(0, (sum, row) => sum + row.minutes);
  var next = 0;
  final days = <List<CivilLesson>>[];

  for (var day = 0; day < dayCount; day++) {
    final slots = dayCount - day;
    final target = remaining / slots;
    final rows = <CivilLesson>[];
    var minutes = 0;

    while (next < lessons.length) {
      final row = lessons[next];
      if (rows.isNotEmpty && lessons.length - next < slots) break;
      if (rows.isNotEmpty && slots > 1 && minutes >= target) break;
      rows.add(row);
      minutes += row.minutes;
      next++;
      if (slots > 1 && minutes >= target) break;
    }

    days.add(rows);
    remaining -= minutes;
  }

  return CivilTrainingProgram(
    id: id,
    name: name.trim(),
    start: DateTime(start.year, start.month, start.day),
    days: days,
    dailyMinutes: dailyMinutes,
    sourceHash: sha256
        .convert(
          utf8.encode(jsonEncode(lessons.map((row) => row.toJson()).toList())),
        )
        .toString(),
  );
}
