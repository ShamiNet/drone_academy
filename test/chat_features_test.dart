import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/models/chat_audience.dart';
import 'package:drone_academy/widgets/chat_swipe_reply.dart';
import 'package:drone_academy/screens/chat_people_picker.dart';
import 'package:drone_academy/services/api_service.dart';
import 'support/firebase_fakes.dart';
import 'package:drone_academy/widgets/chat_text_dialog.dart';

void main() {
  const users = [
    {
      'uid': 'brigade',
      'displayName': 'أحمد الأول',
      'role': 'trainee',
      'unitType': 'liwa',
      'affiliation': 'first',
      'level': 2,
    },
    {
      'uid': 'central',
      'displayName': 'لؤي المركزية',
      'role': 'trainer',
      'unitType': 'markazia',
      'affiliation': 'first',
      'level': 2,
    },
    {
      'uid': 'blocked',
      'displayName': 'محظور',
      'role': 'trainee',
      'unitType': 'liwa',
      'affiliation': 'first',
      'isBlocked': true,
    },
  ];
  tearDown(() => ApiService.currentUser = null);
  test(
    'chat audience keeps central companies distinct from brigades and combines level/name criteria',
    () {
      final brigade = users[0], central = users[1];
      expect(
        ChatAudience.matches(
          brigade,
          scope: 'liwa:first',
          filters: {'level': '2'},
        ),
        true,
      );
      expect(
        ChatAudience.matches(
          central,
          scope: 'liwa:first',
          filters: {'level': '2'},
        ),
        false,
      );
      expect(
        ChatAudience.matches(central, scope: 'markazia', search: 'لؤي'),
        true,
      );
      expect(ChatAudience.matches(brigade, filters: {'level': '3'}), false);
      expect(ChatAudience.matches(users[2]), false);
      expect(ChatAudience.matches({'uid': 'foreign', 'role': 'CLIENT'}), false);
    },
  );
  testWidgets('reply swipe keeps the message visible and fires reply once', (
    tester,
  ) async {
    var replies = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatSwipeReply(
            messageId: 'one',
            onReply: () => replies++,
            child: const SizedBox(
              height: 100,
              width: 300,
              child: Text('الرسالة الأصلية'),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.text('الرسالة الأصلية'), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(replies, 1);
    expect(find.text('الرسالة الأصلية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'member picker filters and selects safely on a small RTL screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      ApiService.currentUser = {'uid': 'me', 'role': 'owner'};
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChatPeoplePicker(users: Future.value(users)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('محظور'), findsNothing);
      await tester.tap(find.textContaining('تصفية الأعضاء'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final unit = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'اللواء / المركزية',
      );
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('اللواء الأول').last);
      await tester.pumpAndSettle();
      final select = find.text('اختيار جميع المطابقين');
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(find.text('اعتماد (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'error identity uses native login before profile loading and never mixes a stale account',
    () async {
      final auth = TestAuth()..currentUser = TestUser('native');
      final db = TestFirestore();
      addTearDown(db.changes.close);
      final api = ApiService.forTesting(auth: auth, firestore: db);
      ApiService.currentUser = {'uid': 'old', 'displayName': 'wrong person'};
      await api.logAppError(error: 'QA', stackTrace: '');
      final log = db.documents.values.single;
      expect(log['userId'], 'native');
      expect(log['userName'], 'Test User');
    },
  );
  testWidgets('chat text dialog closes without reusing a disposed controller', (
    tester,
  ) async {
    String? value;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                value = await showDialog<String>(
                  context: context,
                  builder: (_) => const ChatTextDialog(
                    title: 'تعديل الرسالة',
                    initialValue: 'original',
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'edited');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(value, 'edited');
    expect(tester.takeException(), isNull);
  });
  test(
    'new task has no history read until its progress document exists',
    () async {
      final auth = TestAuth()..currentUser = TestUser('u');
      final db = TestFirestore();
      addTearDown(db.changes.close);
      final api = ApiService.forTesting(auth: auth, firestore: db);
      expect(await api.fetchTaskProgressUpdates('not-created'), isEmpty);
      expect(db.reads.length, 1);
    },
  );
}
