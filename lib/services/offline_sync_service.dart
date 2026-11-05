import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:flutter/foundation.dart';

class OfflineSyncService {
  OfflineSyncService._() : _apiService = ApiService();

  @visibleForTesting
  OfflineSyncService.forTesting({
    required ApiService apiService,
    required Stream<List<ConnectivityResult>> connectivityChanges,
  }) : _apiService = apiService,
       _testConnectivityChanges = connectivityChanges;

  static final OfflineSyncService instance = OfflineSyncService._();

  final ApiService _apiService;
  Stream<List<ConnectivityResult>>? _testConnectivityChanges;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isSyncing = false;

  void startListening() {
    _connectivitySubscription ??=
        (_testConnectivityChanges ?? Connectivity().onConnectivityChanged)
            .listen(
              (results) {
                if (results.any(
                  (result) => result != ConnectivityResult.none,
                )) {
                  unawaited(syncPendingMutations());
                }
              },
              onError: (Object error) {
                debugPrint('Offline connectivity listener failed: $error');
              },
            );
  }

  Future<void> stopListening() async {
    final subscription = _connectivitySubscription;
    _connectivitySubscription = null;
    await subscription?.cancel();
  }

  Future<void> syncPendingMutations() async {
    if (_isSyncing) return;

    _isSyncing = true;
    try {
      final connectivity = await _apiService.testServerConnectivity();
      if (connectivity['success'] != true) {
        return;
      }

      final pending = await OfflineOutboxService.instance.getPendingMutations();
      if (pending.isEmpty) {
        return;
      }

      debugPrint(
        '🔄 [OfflineSync] Syncing ${pending.length} pending mutations...',
      );

      for (final mutation in pending) {
        bool synced = false;
        try {
          switch (mutation.type) {
            case OfflineMutationType.addResult:
              synced = await _apiService.addResult(mutation.payload);
              break;
            case OfflineMutationType.addDailyNote:
              synced = await _apiService.addDailyNote(mutation.payload);
              break;
            case OfflineMutationType.addCompetitionEntry:
              synced = await _apiService.addCompetitionEntry(mutation.payload);
              break;
            case OfflineMutationType.addTaskProgressUpdate:
              synced = await _apiService.submitTaskProgressUpdate(
                mutation.payload,
              );
              break;
          }
        } catch (e) {
          debugPrint(
            '❌ [OfflineSync] Mutation sync error (${mutation.id}): $e',
          );
        }

        if (synced) {
          await OfflineOutboxService.instance.remove(mutation.id);
          debugPrint('✅ [OfflineSync] Mutation synced: ${mutation.id}');
        } else {
          final updatedMutation = mutation.copyWith(
            attemptCount: mutation.attemptCount + 1,
            lastError: 'Connection drop during payload sync',
          );
          await OfflineOutboxService.instance.replace(updatedMutation);
          break; // التوقف لضمان الترتيب الزمني للعمليات
        }
      }
    } catch (e) {
      debugPrint('❌ [OfflineSync] Global sync loop failed: $e');
    } finally {
      _isSyncing = false;
    }
  }
}
