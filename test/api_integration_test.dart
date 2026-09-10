import 'dart:convert';
import 'package:drone_academy/models/trainee_challenge_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = ApiService();

  test('challenge reset uses DELETE as registered by the supplied server', () async {
    await http.runWithClient(() async {
      expect(await api.resetChallengeLeaderboard(), isTrue);
    }, () => MockClient((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/terminology/challenge/reset-leaderboard');
      return http.Response('{"success":true}', 200);
    }));
  });

  test('challenge history accepts fractional seconds returned by the server', () {
    expect(TraineeChallengeRecord.fromJson({'totalTimeSeconds': 12.75}).timeSpentSeconds, 13);
    expect(TraineeChallengeRecord.fromJson({'totalTimeSeconds': '12.75'}).timeSpentSeconds, 13);
    expect(TraineeChallengeRecord.fromJson({'timeSpentSeconds': 12}).timeSpentSeconds, 12);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.currentUser = {'uid': 'admin-1', 'role': 'admin'};
  });

  test('user update sends the server contract and requester', () async {
    await http.runWithClient(() async {
      expect(await api.updateUser({'id': 'trainee-1'}), isTrue);
    }, () => MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/users');
      final body = jsonDecode(request.body);
      expect(body['uid'], 'trainee-1');
      expect(body['requester']['uid'], 'admin-1');
      return http.Response('{}', 200);
    }));
  });

  test('step completion and undo use the step progress endpoint', () async {
    final methods = <String>[];
    await http.runWithClient(() async {
      expect(await api.setStepProgress('u', 't', 's', true), isTrue);
      expect(await api.setStepProgress('u', 't', 's', false), isTrue);
    }, () => MockClient((request) async {
      methods.add(request.method);
      expect(request.url.path, '/api/step_progress');
      expect(jsonDecode(request.body), {'userId': 'u', 'trainingId': 't', 'stepId': 's'});
      return http.Response('{}', 200);
    }));
    expect(methods, ['POST', 'DELETE']);
  });

  test('offline results and notes are persisted for the sync service', () async {
    await http.runWithClient(() async {
      expect(await api.submitResultWithOfflineFallback({'traineeUid': 'u'}), OfflineSubmitStatus.queued);
      expect(await api.submitDailyNoteWithOfflineFallback({'date': DateTime(2026, 9, 10)}), OfflineSubmitStatus.queued);
    }, () => MockClient((request) async => throw http.ClientException('offline')));
    final pending = await OfflineOutboxService.instance.getPendingMutations();
    expect(pending.map((e) => e.type), [OfflineMutationType.addResult, OfflineMutationType.addDailyNote]);
    expect(pending.every((e) => e.payload['clientMutationId'] != null), isTrue);
    expect(pending.last.payload['date'], '2026-09-10T00:00:00.000');
  });

  test('notes routes, trainee filter and AI requester match the server', () async {
    await http.runWithClient(() async {
      expect(await api.getDailyNotes(), isEmpty);
      expect(await api.deleteDailyNote('n'), isTrue);
      expect(await api.fetchAllTrainees(), isEmpty);
      expect(await api.analyzeNotes(['note']), 'ok');
    }, () => MockClient((request) async {
      if (request.url.path == '/api/analyze_notes') {
        expect(jsonDecode(request.body)['requester']['role'], 'admin');
        return http.Response('{"summary":"ok"}', 200);
      }
      if (request.url.path == '/api/users') {
        expect(request.url.queryParameters['role'], 'trainee');
      } else {
        expect(request.url.path, startsWith('/api/daily_notes'));
      }
      return http.Response('[]', 200);
    }));
  });
}


