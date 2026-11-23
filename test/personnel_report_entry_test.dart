import 'package:drone_academy/models/personnel_report_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a brigade and central company with the same affiliation stay distinct',
    () {
      final brigade = PersonnelReportEntry({
        'unitType': 'liwa',
        'affiliation': 'first',
      });
      final company = PersonnelReportEntry({
        'unitType': 'markazia',
        'affiliation': 'first',
      });

      expect(brigade.unit, 'اللواء الأول');
      expect(company.unit, 'المركزية / السرية الأولى');
    },
  );

  test('legacy division labels and optional contact fields are supported', () {
    final row = PersonnelReportEntry({
      'displayName': ' اسم تجريبي ',
      'role': 'trainer',
      'division': 'اللواء الثاني',
      'unitType': 'liwa',
      'specialization': 'تخصص تجريبي',
      'telegram': 'contact',
    });

    expect(row.name, 'اسم تجريبي');
    expect(row.unit, 'اللواء الثاني');
    expect(row.role, 'مدرب');
    expect(row.missingFields, isEmpty);
  });

  test(
    'blank and placeholder profile values are flagged without changing data',
    () {
      final row = PersonnelReportEntry({
        'displayName': 'No Name',
        'phoneSyria': '  ',
      });

      expect(row.unit, 'غير محدد');
      expect(
        row.missingFields,
        containsAll(['الاسم', 'التبعية', 'وسيلة تواصل']),
      );
    },
  );
}
