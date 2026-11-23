import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/widgets/web_keyboard_shortcuts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => ApiService.currentUser = null);

  Future<void> shortcut(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  Future<void> setup(WidgetTester tester) async {
    final key = GlobalKey<NavigatorState>();
    final history = WebNavigationHistory();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        navigatorObservers: [history],
        builder: (context, child) => WebKeyboardShortcuts(
          navigatorKey: key,
          history: history,
          child: child!,
        ),
        home: const Scaffold(body: TextField()),
        routes: {
          '/owner_hub': (_) => const Scaffold(body: Text('Owner hub')),
          '/admin_hub': (_) => const Scaffold(body: Text('Admin hub')),
          '/notifications': (_) => const Scaffold(body: Text('Inbox')),
        },
      ),
    );
  }

  testWidgets('management shortcut resolves each permitted role', (
    tester,
  ) async {
    await setup(tester);
    for (final role in ['trainee', 'admin', 'owner']) {
      ApiService.currentUser = {'role': role, 'uid': role};
      await shortcut(tester, LogicalKeyboardKey.digit5);
      expect(
        find.text('Owner hub'),
        role == 'owner' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Admin hub'),
        role == 'admin' ? findsOneWidget : findsNothing,
      );
      if (role != 'trainee') {
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pop();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('shortcuts leave a focused input alone', (tester) async {
    ApiService.currentUser = {'role': 'trainee', 'uid': 'trainee'};
    await setup(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await shortcut(tester, LogicalKeyboardKey.digit1);
    expect(find.text('Inbox'), findsNothing);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await shortcut(tester, LogicalKeyboardKey.digit1);
    expect(find.text('Inbox'), findsOneWidget);
  });
  testWidgets('simple keys go back and restore a named page', (tester) async {
    ApiService.currentUser = {'role': 'owner', 'uid': 'owner'};
    await setup(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
    await tester.pumpAndSettle();
    expect(find.text('Owner hub'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(find.text('Owner hub'), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('Owner hub'), findsOneWidget);
  });
}
