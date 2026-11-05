import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:drone_academy/services/offline_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/firebase_fakes.dart';

class ReconnectApi extends ApiService {
  ReconnectApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  bool online = false;
  int writes = 0;
  int checks = 0;
  final saved = Completer<void>();
  @override
  Future<Map<String, dynamic>> testServerConnectivity() async {
    checks++;
    return {'success': online};
  }

  @override
  Future<bool> submitTaskProgressUpdate(Map<String, dynamic> payload) async {
    if (!online) return false;
    writes++;
    if (!saved.isCompleted) saved.complete();
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'network recovery flushes the outbox without an app lifecycle transition',
    () async {
      SharedPreferences.setMockInitialValues({});
      final api = ReconnectApi();
      final events = StreamController<List<ConnectivityResult>>();
      final service = OfflineSyncService.forTesting(
        apiService: api,
        connectivityChanges: events.stream,
      );
      final outbox = OfflineOutboxService.instance;
      await outbox.enqueue(
        type: OfflineMutationType.addTaskProgressUpdate,
        payload: {
          'progressId': 'p',
          'clientMutationId': 'test-mutation',
          'isDone': true,
        },
      );
      service.startListening();
      service.startListening();
      events.add([ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);
      expect(api.checks, 0);
      expect(api.writes, 0);
      api.online = true;
      events.add([ConnectivityResult.wifi]);
      await api.saved.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(await outbox.getPendingMutations(), isEmpty);
      expect(api.writes, 1);
      expect(api.checks, 1);
      await service.stopListening();
      events.add([ConnectivityResult.mobile]);
      await Future<void>.delayed(Duration.zero);
      expect(api.checks, 1);
      await events.close();
    },
  );
}
