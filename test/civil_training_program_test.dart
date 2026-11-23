import 'dart:io';

import 'package:drone_academy/models/civil_training_program.dart';
import 'package:drone_academy/services/civil_program_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  CivilLesson lesson(int number, {int minutes = 45}) => CivilLesson(
    id: 'course:step-$number',
    trainingId: 'course',
    trainingTitle: 'السلامة والصيانة الوقائية',
    title: 'مراجعة السلامة المدنية $number',
    level: number.isEven ? 1 : 2,
    minutes: minutes,
  );

  CivilTrainingProgram plan(int days, List<CivilLesson> lessons) =>
      planCivilProgram(
        id: 'test-program',
        name: 'برنامج السلامة المدنية',
        start: DateTime(2026, 11, 28),
        dayCount: days,
        dailyMinutes: 180,
        lessons: lessons,
      );

  test('every selected lesson appears once and remains in source order', () {
    final lessons = List.generate(
      27,
      (index) => lesson(index, minutes: 15 + index * 3),
    );
    final result = plan(10, lessons);
    expect(result.days.length, 10);
    expect(result.days.every((day) => day.isNotEmpty), true);
    expect(
      result.days.expand((day) => day).map((row) => row.id),
      lessons.map((row) => row.id),
    );
    expect(
      result.totalMinutes,
      lessons.fold(0, (sum, row) => sum + row.minutes),
    );
    expect(result.dateFor(9), DateTime(2026, 12, 7));
  });

  test('short and long durations preserve complete coverage', () {
    for (final duration in [1, 7, 30, 90]) {
      final result = plan(duration, [lesson(1), lesson(2)]);
      expect(result.lessonCount, 2);
      expect(result.days.length, duration);
      expect(
        result.days.expand((day) => day).map((row) => row.id).toSet().length,
        2,
      );
    }
  });

  test(
    'moving a lesson and JSON persistence do not lose or duplicate lessons',
    () {
      final original = plan(7, List.generate(16, lesson));
      final moved = original.move('course:step-0', 6);
      expect(original.days.first.first.id, 'course:step-0');
      expect(moved.days.last.last.id, 'course:step-0');
      expect(moved.lessonCount, original.lessonCount);
      expect(
        CivilTrainingProgram.fromJson(moved.toJson()).toJson(),
        moved.toJson(),
      );
    },
  );

  test(
    'stored days use Firestore-compatible maps and read legacy local data',
    () {
      final original = plan(10, [lesson(1), lesson(2)]);
      final data = original.toJson();
      for (final day in data['days'] as List) {
        expect(day, isA<Map>());
        expect((day as Map)['lessons'], isA<List>());
      }
      final legacy = {
        ...data,
        'days': [
          for (final day in original.days)
            [for (final row in day) row.toJson()],
        ],
      };
      expect(CivilTrainingProgram.fromJson(legacy).toJson(), data);
      expect(CivilTrainingProgram.fromJson(data).toJson(), data);
    },
  );

  test('civil classification rejects military material even in a substep', () {
    expect(isCivilTraining({'title': 'سلامة البطاريات'}, []), true);
    expect(
      isCivilTraining(
        {'title': 'التصوير المدني'},
        [
          {'title': 'حماية الخصوصية'},
        ],
      ),
      true,
    );
    expect(isCivilTraining({'title': 'موضوع غير مصنّف'}, []), false);
    expect(
      isCivilTraining(
        {'title': 'سلامة البطاريات'},
        [
          {'title': 'تركيب القذائف'},
        ],
      ),
      false,
    );
    expect(isCivilTraining({'title': 'مادة سلامة عسكرية'}, []), false);
  });

  test('invalid time windows and duplicate lessons fail before scheduling', () {
    expect(() => plan(0, [lesson(1)]), throwsFormatException);
    expect(() => plan(91, [lesson(1)]), throwsFormatException);
    expect(() => plan(7, [lesson(1), lesson(1)]), throwsFormatException);
    expect(() => plan(7, []), throwsFormatException);
  });

  test('civil program produces a printable Arabic A4 PDF', () async {
    final program = plan(3, List.generate(8, lesson));
    final bytes = await CivilProgramPdf.build(program);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
    const preview = String.fromEnvironment('CIVIL_PROGRAM_PDF');
    if (preview.isNotEmpty) await File(preview).writeAsBytes(bytes);
  });
}
