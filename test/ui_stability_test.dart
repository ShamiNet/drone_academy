import 'dart:async';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/admin_quizzes_screen.dart';
import 'package:drone_academy/screens/manage_trainings_tab.dart';
import 'package:drone_academy/screens/quizzes/add_quiz_screen.dart';
import 'package:drone_academy/screens/signup_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/firebase_fakes.dart';

class PendingQuizzesApi extends ApiService {
  PendingQuizzesApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  final result = Completer<List<dynamic>>();
  @override
  Future<List<dynamic>> fetchQuizzes({int? level}) => result.future;
}

class TrainingOrderApi extends ApiService {
  TrainingOrderApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  List<dynamic> trainings = List.generate(
    3,
    (i) => {'id': 't$i', 'title': 'Training $i', 'level': 1, 'order': i},
  );
  List<String>? savedOrder;
  @override
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) async =>
      trainings;
  @override
  Future<bool> updateTrainingOrders(List<dynamic> data) async {
    savedOrder = data.map<String>((e) => e['id'].toString()).toList();
    trainings = data;
    return true;
  }
}

Widget host(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);
void main() {
  for (final fail in [false, true]) {
    testWidgets(
      'quiz load ${fail ? 'failure' : 'success'} after disposal does not update a removed screen',
      (tester) async {
        final api = PendingQuizzesApi();
        await tester.pumpWidget(host(AdminQuizzesScreen(apiService: api)));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.pumpWidget(host(const SizedBox()));
        if (fail) {
          api.result.completeError(StateError('request failed'));
        } else {
          api.result.complete([]);
        }
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('quiz loading still updates an attached screen', (tester) async {
    final api = PendingQuizzesApi();
    await tester.pumpWidget(host(AdminQuizzesScreen(apiService: api)));
    api.result.complete([]);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('لا توجد مهمات نشطة حالياً'), findsOneWidget);
  });
  testWidgets('self signup cannot select a privileged role', (tester) async {
    await tester.pumpWidget(host(const SignupScreen()));
    expect(
      find.textContaining('التسجيل الذاتي ينشئ حساب متدرب فقط'),
      findsOneWidget,
    );
    expect(find.byType(RadioListTile<String>), findsNothing);
    expect(find.text('I am a trainer'), findsNothing);
  });
  for (final type in ['multiple_choice', 'true_false']) {
    testWidgets('$type answer radios preserve the selected correct option', (
      tester,
    ) async {
      final question = QuestionData(type: type);
      await tester.pumpWidget(
        host(
          Scaffold(
            body: SingleChildScrollView(
              child: QuestionEditorItem(
                questionData: question,
                index: 0,
                onDelete: () {},
              ),
            ),
          ),
        ),
      );
      final radio = find.byWidgetPredicate(
        (w) => w is Radio<int> && w.value == 1,
      );
      await tester.ensureVisible(radio);
      await tester.tap(radio);
      await tester.pump();
      expect(question.correctOptionIndex, 1);
      expect(question.toMap()['correctOptionIndex'], 1);
      await tester.pumpWidget(host(const SizedBox()));
      question.dispose();
    });
  }
  for (final move in [
    (0, 2, ['t1', 't2', 't0']),
    (2, 0, ['t2', 't0', 't1']),
  ]) {
    testWidgets(
      'training reorder persists adjusted index ${move.$1} to ${move.$2}',
      (tester) async {
        final api = TrainingOrderApi();
        await tester.pumpWidget(host(ManageTrainingsTab(apiService: api)));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();
        final list = tester.widget<ReorderableListView>(
          find.byType(ReorderableListView),
        );
        list.onReorderItem!(move.$1, move.$2);
        await tester.pumpAndSettle();
        expect(api.savedOrder, move.$3);
        expect(api.trainings.map((e) => e['order']), [0, 1, 2]);
      },
    );
  }
}
