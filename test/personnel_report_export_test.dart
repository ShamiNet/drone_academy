import 'dart:io';

import 'package:drone_academy/screens/personnel_reports_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('filtered report exports Arabic A4 PDF through the UI', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    ApiService.currentUser = {'uid': 'test', 'role': 'admin'};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('net.nfet.printing');
    Uint8List? exported;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sharePdf') {
        exported = (call.arguments as Map)['doc'] as Uint8List;
      }
      return 1;
    });
    addTearDown(() {
      ApiService.currentUser = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    final users = List.generate(
      62,
      (index) => {
        'displayName': index == 1 ? 'أنس مالك بدوي' : 'اسم تجريبي $index',
        'unitType': index == 0 ? 'markazia' : 'liwa',
        'affiliation': 'first',
        'role': 'trainee',
        'level': index == 1 ? 3 : 1,
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: PersonnelReportsScreen(users: users)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'اللواء الأول · 61'));
    await tester.pumpAndSettle();
    expect(find.text('نتائج التصفية · 61'), findsOneWidget);

    await tester.tap(find.text('جميع المستويات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المستوى 3').last);
    await tester.pumpAndSettle();
    expect(find.text('نتائج التصفية · 1'), findsOneWidget);

    final exportButton = find.text('تصدير PDF');
    await tester.ensureVisible(exportButton);
    await tester.runAsync(() async {
      await tester.tap(exportButton);
      for (var attempt = 0; attempt < 100 && exported == null; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(exported, isNotNull);
      expect(String.fromCharCodes(exported!.take(5)), '%PDF-');
      const preview = String.fromEnvironment('PERSONNEL_PDF_PREVIEW');
      if (preview.isNotEmpty) await File(preview).writeAsBytes(exported!);
    });
    await tester.pumpAndSettle();
  });
}
