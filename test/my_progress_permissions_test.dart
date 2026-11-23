import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/my_progress_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'support/firebase_fakes.dart';

class ProgressApi extends ApiService {
  ProgressApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  final profile = Completer<Map<String, dynamic>?>();
  final calls = <String>[];
  @override
  Future<Map<String, dynamic>?> fetchUser(String uid) => profile.future;
  @override
  Future<List<dynamic>> getTrainings({bool forceRefresh = false}) async {
    calls.add('trainings');
    return [];
  }

  @override
  Future<List<dynamic>> getResults({
    String? traineeUid,
    bool forceRefresh = false,
  }) async {
    calls.add('progress');
    return [];
  }

  @override
  Future<List<dynamic>> getCompetitionEntriesForTrainee({
    required String traineeUid,
    bool forceRefresh = false,
  }) async {
    calls.add('competitions');
    return [];
  }
}

void main() {
  tearDown(() => ApiService.currentUser = null);
  for (final mode in ['progress', 'competitions', 'none']) {
    testWidgets('await fresh permissions and query only $mode', (tester) async {
      final api = ProgressApi();
      ApiService.currentUser = {
        'uid': 'student',
        'role': 'trainee',
        'permissions': {'canViewCompetitions': true},
      };
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MyProgressScreen(apiService: api),
        ),
      );
      expect(api.calls, isEmpty);
      api.profile.complete({
        'uid': 'student',
        'role': 'trainee',
        'permissions': {
          'canViewProgress': mode == 'progress',
          'canViewTrainings': mode == 'progress',
          'canViewCompetitions': mode == 'competitions',
        },
      });
      await tester.pumpAndSettle();
      expect(
        api.calls,
        mode == 'progress'
            ? ['trainings', 'progress']
            : mode == 'competitions'
            ? ['competitions']
            : <String>[],
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('account change during refresh never issues data queries', (
    tester,
  ) async {
    final api = ProgressApi();
    ApiService.currentUser = {'uid': 'old', 'role': 'trainee'};
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MyProgressScreen(apiService: api),
      ),
    );
    ApiService.currentUser = {'uid': 'new', 'role': 'trainee'};
    api.profile.complete({'uid': 'old', 'role': 'owner'});
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(ApiService.currentUser?['uid'], 'new');
  });
}
