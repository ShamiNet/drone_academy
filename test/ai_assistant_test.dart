import 'package:firebase_core/firebase_core.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/ai_admin_screen.dart';
import 'support/firebase_fakes.dart';

class UiAiApi extends ApiService {
  UiAiApi() : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  Completer<Map<String, dynamic>>? pending;
  int calls = 0;
  int? lastCredential;
  Map<String, bool>? quizScope;
  @override
  Future<Map<String, dynamic>> sendAiAdminQuery({
    required String question,
    required String mode,
    required Map<String, bool> scope,
  }) async {
    quizScope = Map.of(scope);
    return {'success': true, 'answer': 'هذه مسودة اختبار ولم تحفظ أو تنشر.'};
  }

  @override
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) async => [];
  @override
  Future<List<dynamic>> getCompetitions({bool forceRefresh = false}) async =>
      [];
  @override
  Future<List<dynamic>> getEquipment({bool forceRefresh = false}) async => [];
  @override
  Future<Map<String, dynamic>> aiAdminQuery({
    required String question,
    required Map<String, bool> scope,
    String mode = 'general',
    int limit = 50,
    String editId = '',
    String trainingId = '',
    int credential = 0,
  }) async {
    calls++;
    lastCredential = credential;
    if (pending != null) return pending!.future;
    return {
      'success': true,
      'answer': 'إجابة حقيقية',
      'model': 'test-model',
      'sources': [
        {'scope': 'users', 'returned': 20, 'total': 132, 'truncated': true},
      ],
    };
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.currentUser = {
      'uid': 'owner',
      'email': 'kloklop8@gmail.com',
      'role': 'owner',
    };
  });
  tearDown(() => ApiService.currentUser = null);
  test('owner uses callable and saves only its isolated history', () async {
    final db = TestFirestore();
    final auth = TestAuth()
      ..currentUser = TestUser('owner', email: 'kloklop8@gmail.com');
    Map<String, dynamic>? sent;
    final api = ApiService.forTesting(
      auth: auth,
      firestore: db,
      aiInvoker: (payload) async {
        sent = payload;
        return {
          'success': true,
          'answer': 'Actual reply',
          'model': 'gemini-test',
          'sources': [],
        };
      },
    );
    final result = await api.aiAdminQuery(question: 'Hello', scope: {});
    expect(result['answer'], 'Actual reply');
    expect(sent?['question'], 'Hello');
    expect((await api.getAiQueryHistory()).single.answer, 'Actual reply');
    ApiService.currentUser = {'uid': 'other', 'role': 'owner'};
    expect(await api.getAiQueryHistory(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('AI_QUERY_HISTORY', '[{"answer":"legacy secret"}]');
    expect(await api.getAiQueryHistory(), isEmpty);
    expect(db.documents, isEmpty);
  });
  test('forged local owner and admin cannot invoke AI', () async {
    final db = TestFirestore();
    db.documents['academy_users/admin'] = {
      'role': 'admin',
      'email': 'kloklop8@gmail.com',
    };
    final auth = TestAuth()..currentUser = TestUser('admin');
    var calls = 0;
    final api = ApiService.forTesting(
      auth: auth,
      firestore: db,
      aiInvoker: (_) async {
        calls++;
        return {};
      },
    );
    await expectLater(
      api.aiAdminQuery(question: 'Hi', scope: {}, credential: 3),
      throwsStateError,
    );
    expect(calls, 0);
  });
  test('session switch discards response without history leakage', () async {
    final db = TestFirestore();
    final auth = TestAuth()
      ..currentUser = TestUser('owner', email: 'kloklop8@gmail.com');
    final pending = Completer<Map<String, dynamic>>();
    final api = ApiService.forTesting(
      auth: auth,
      firestore: db,
      aiInvoker: (_) => pending.future,
    );
    final task = api.aiAdminQuery(question: 'Hi', scope: {});
    await Future<void>.delayed(Duration.zero);
    auth.currentUser = TestUser('other');
    ApiService.currentUser = {'uid': 'other'};
    final checked = expectLater(task, throwsStateError);
    pending.complete({'success': true, 'answer': 'Private reply'});
    await checked;
    expect(await api.getAiQueryHistory(), isEmpty);
  });
  test('failed provider call never saves fabricated output', () async {
    final api = ApiService.forTesting(
      auth: TestAuth()
        ..currentUser = TestUser('owner', email: 'kloklop8@gmail.com'),
      firestore: TestFirestore(),
      aiInvoker: (_) async => throw StateError('offline'),
    );
    await expectLater(
      api.aiAdminQuery(question: 'Hi', scope: {}, credential: 3),
      throwsStateError,
    );
    expect(await api.getAiQueryHistory(), isEmpty);
  });
  test(
    'offline fresh authorization reports an Arabic recovery message without calling Google',
    () async {
      final db = TestFirestore()
        ..error = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        );
      var called = false;
      final api = ApiService.forTesting(
        auth: TestAuth()
          ..currentUser = TestUser('owner', email: 'kloklop8@gmail.com'),
        firestore: db,
        aiInvoker: (_) async {
          called = true;
          return {};
        },
      );
      await expectLater(
        api.aiAdminQuery(question: 'Test', scope: {}),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('تحقق من الإنترنت'),
          ),
        ),
      );
      expect(called, false);
    },
  );
  testWidgets(
    'request failure clears loading, prevents duplicates and permits retry',
    (tester) async {
      final api = UiAiApi()..pending = Completer<Map<String, dynamic>>();
      await tester.pumpWidget(MaterialApp(home: AiAdminScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('المفتاح الثالث').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Test question');
      await tester.scrollUntilVisible(
        find.text('إرسال'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('إرسال'));
      await tester.pump();
      expect(api.calls, 1);
      expect(api.lastCredential, 3);
      expect(find.text('جاري التحليل...'), findsOneWidget);
      await tester.tap(find.text('جاري التحليل...'));
      expect(api.calls, 1);
      api.pending!.completeError(StateError('خدمة غير متاحة'));
      await tester.pumpAndSettle();
      expect(find.text('جاري التحليل...'), findsNothing);
      expect(find.text('خدمة غير متاحة'), findsOneWidget);
      api.pending = null;
      await tester.scrollUntilVisible(
        find.text('إرسال'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('إرسال'));
      await tester.pumpAndSettle();
      expect(api.calls, 2);
      await tester.scrollUntilVisible(
        find.text('إجابة حقيقية', findRichText: true),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('إجابة حقيقية', findRichText: true), findsOneWidget);
      expect(find.textContaining('20 من 132'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('leaving while AI is pending does not update disposed screen', (
    tester,
  ) async {
    final api = UiAiApi()..pending = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(home: AiAdminScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Test question');
    await tester.scrollUntilVisible(
      find.text('إرسال'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('إرسال'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    api.pending!.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'quiz draft respects disabled data scopes and never claims publication',
    (tester) async {
      final api = UiAiApi();
      await tester.pumpWidget(MaterialApp(home: AiAdminScreen(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مسودة اختبار (AI)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('توليد الاختبار'));
      await tester.pumpAndSettle();
      expect(api.quizScope, {'trainings': false});
      expect(find.text('مسودة اختبار للمراجعة'), findsOneWidget);
      expect(
        find.text('هذه مسودة اختبار ولم تحفظ أو تنشر.', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
