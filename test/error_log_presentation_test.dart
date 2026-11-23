import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/utils/error_log_presentation.dart';

void main() {
  test('12-hour timestamps distinguish midnight noon and evening', () {
    expect(
      ErrorLogPresentation.time(DateTime(2026, 11, 24, 0, 5)),
      '2026/11/24 12:05 ص',
    );
    expect(
      ErrorLogPresentation.time(DateTime(2026, 11, 24, 12, 5)),
      '2026/11/24 12:05 م',
    );
    expect(
      ErrorLogPresentation.time(DateTime(2026, 11, 24, 23, 41)),
      '2026/11/24 11:41 م',
    );
  });
  test(
    'anonymous historical events are never attributed to current viewer',
    () {
      expect(
        ErrorLogPresentation.name({
          'userName': 'Unknown',
          'userId': 'Anonymous',
        }),
        'قبل تحميل بيانات الحساب',
      );
      expect(
        ErrorLogPresentation.name({
          'userName': 'Unknown',
          'userId': 'known-uid',
        }),
        'حساب دون اسم مسجل',
      );
      expect(
        ErrorLogPresentation.name({'userName': 'اسم المستخدم'}),
        'اسم المستخدم',
      );
    },
  );
  test(
    'known failures have specific descriptions instead of generic code error',
    () {
      expect(
        ErrorLogPresentation.explanation(
          "Instance of 'SessionRestoreUnavailable'",
        ),
        contains('مؤقتًا'),
      );
      expect(
        ErrorLogPresentation.explanation(
          'A request for permissions is already running',
        ),
        contains('إذن الإشعارات'),
      );
      expect(
        ErrorLogPresentation.explanation('[cloud_firestore/permission-denied]'),
        contains('صلاحيات'),
      );
      expect(ErrorLogPresentation.explanation('unexpected bug'), isNull);
    },
  );
}
