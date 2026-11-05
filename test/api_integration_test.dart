import 'package:drone_academy/models/trainee_challenge_record.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/firebase_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirestore db;
  late ApiService api;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = TestFirestore();
    api = ApiService.forTesting(auth: TestAuth(), firestore: db);
    ApiService.currentUser = {'uid': 'admin-1', 'role': 'admin'};
  });
  tearDown(() async {
    ApiService.currentUser = null;
    await db.changes.close();
  });
  test(
    'challenge reset clears Firestore scores without changing unrelated profiles',
    () async {
      db.documents['academy_users/u'] = {
        'bestChallengeScore': 10,
        'totalChallengesPlayed': 2,
        'displayName': 'User',
      };
      expect(await api.resetChallengeLeaderboard(), isTrue);
      expect(db.documents['academy_users/u']?['bestChallengeScore'], 0);
      expect(db.documents['academy_users/u']?['totalChallengesPlayed'], 0);
      expect(db.documents['academy_users/u']?['displayName'], 'User');
    },
  );
  test('challenge history accepts fractional seconds', () {
    expect(
      TraineeChallengeRecord.fromJson({
        'totalTimeSeconds': 12.75,
      }).timeSpentSeconds,
      13,
    );
    expect(
      TraineeChallengeRecord.fromJson({
        'totalTimeSeconds': '12.75',
      }).timeSpentSeconds,
      13,
    );
    expect(
      TraineeChallengeRecord.fromJson({
        'timeSpentSeconds': 12,
      }).timeSpentSeconds,
      12,
    );
  });
  test(
    'user update normalizes the document ID and excludes requester metadata',
    () async {
      expect(
        await api.updateUser({
          'id': 'trainee-1',
          'displayName': 'T',
          'requester': {'uid': 'admin-1'},
        }),
        isTrue,
      );
      expect(db.documents['academy_users/trainee-1']?['displayName'], 'T');
      expect(
        db.documents['academy_users/trainee-1']?.containsKey('requester'),
        isFalse,
      );
    },
  );
  test(
    'step completion and undo write and remove Firestore progress',
    () async {
      expect(await api.setStepProgress('u', 't', 's', true), isTrue);
      expect(await api.setStepProgress('u', 't', 's', true), isTrue);
      expect(
        db.documents.keys.where((p) => p.startsWith('step_progress/')).length,
        1,
      );
      expect(await api.setStepProgress('u', 't', 's', false), isTrue);
      expect(
        db.documents.keys.where((p) => p.startsWith('step_progress/')),
        isEmpty,
      );
    },
  );
  test(
    'offline results and notes are persisted for retry after Firestore failures',
    () async {
      db.error = StateError('offline');
      expect(
        await api.submitResultWithOfflineFallback({'traineeUid': 'u'}),
        OfflineSubmitStatus.queued,
      );
      expect(
        await api.submitDailyNoteWithOfflineFallback({
          'date': DateTime(2026, 9, 10),
        }),
        OfflineSubmitStatus.queued,
      );
      final pending = await OfflineOutboxService.instance.getPendingMutations();
      expect(pending.map((e) => e.type), [
        OfflineMutationType.addResult,
        OfflineMutationType.addDailyNote,
      ]);
      expect(
        pending.every((e) => e.payload['clientMutationId'] != null),
        isTrue,
      );
      expect(pending.last.payload['date'], '2026-09-10T00:00:00.000');
    },
  );
  test(
    'daily notes deletion and trainee filtering use Firestore collections',
    () async {
      db.documents['daily_notes/n'] = {'note': 'note'};
      db.documents['academy_users/t'] = {'role': 'trainee'};
      db.documents['academy_users/a'] = {'role': 'admin'};
      expect(await api.getDailyNotes(), hasLength(1));
      expect(await api.deleteDailyNote('n'), isTrue);
      expect(db.documents.containsKey('daily_notes/n'), isFalse);
      final trainees = await api.fetchAllTrainees();
      expect(trainees, hasLength(1));
      expect(trainees.single['uid'], 't');
    },
  );
}
