import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/login_screen.dart';

Future<void> showLogin(
  WidgetTester tester,
  Future<Map<String, dynamic>> Function(String, String) authenticate,
) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: LoginScreen(authenticate: authenticate),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('incomplete credentials never start authentication', (
    tester,
  ) async {
    var calls = 0;
    await showLogin(tester, (email, password) async {
      calls++;
      return {'success': false};
    });
    await tester.enterText(find.byType(TextField).first, 'invalid');
    await tester.enterText(find.byType(TextField).last, '12345678');
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
    await tester.enterText(find.byType(TextField).first, 'qa@example.invalid');
    await tester.enterText(find.byType(TextField).last, '123');
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
  });
  testWidgets(
    'typing resets the delay and authenticates without submit preserving password spaces',
    (tester) async {
      final calls = <String>[];
      await showLogin(tester, (email, password) async {
        calls.add(password);
        return {'success': false};
      });
      await tester.enterText(
        find.byType(TextField).first,
        'qa@example.invalid',
      );
      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.pump(const Duration(seconds: 1));
      expect(calls, isEmpty);
      await tester.enterText(find.byType(TextField).last, ' 1234567 ');
      await tester.pump(const Duration(seconds: 1));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 501));
      await tester.pump();
      expect(calls, [' 1234567 ']);
      await tester.pump(const Duration(seconds: 5));
      expect(calls.length, 1);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
  testWidgets(
    'pending authentication cannot start duplicate requests and edits can retry after failure',
    (tester) async {
      var calls = 0;
      final pending = Completer<Map<String, dynamic>>();
      await showLogin(tester, (email, password) {
        calls++;
        return calls == 1 ? pending.future : Future.value({'success': false});
      });
      await tester.enterText(
        find.byType(TextField).first,
        'qa@example.invalid',
      );
      await tester.enterText(find.byType(TextField).last, '12345678');
      await tester.pump(const Duration(milliseconds: 1501));
      await tester.pump();
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 1);
      pending.complete({'success': false});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '123456789');
      await tester.pump(const Duration(milliseconds: 1501));
      await tester.pump();
      expect(calls, 2);
    },
  );
  testWidgets('leaving login cancels automatic authentication', (tester) async {
    var calls = 0;
    await showLogin(tester, (email, password) async {
      calls++;
      return {'success': false};
    });
    await tester.enterText(find.byType(TextField).first, 'qa@example.invalid');
    await tester.enterText(find.byType(TextField).last, '12345678');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
  });
  testWidgets(
    'automatic login explains a device ban without a blocking dialog',
    (tester) async {
      await showLogin(
        tester,
        (email, password) async => {'success': false, 'error': 'DEVICE_BANNED'},
      );
      await tester.enterText(
        find.byType(TextField).first,
        'qa@example.invalid',
      );
      await tester.enterText(find.byType(TextField).last, '12345678');
      await tester.pump(const Duration(milliseconds: 1501));
      await tester.pump();
      expect(find.textContaining('الجهاز محظور'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
