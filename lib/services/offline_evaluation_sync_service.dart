// lib/services/offline_evaluation_sync_service.dart

import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'offline_request_store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

class OfflineEvaluationSyncService {
  static final OfflineEvaluationSyncService _instance =
      OfflineEvaluationSyncService._internal();
  factory OfflineEvaluationSyncService() => _instance;
  OfflineEvaluationSyncService._internal();

  bool _isSyncing = false;

  void listenToNetworkChanges() {
    Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      if (results.isNotEmpty && !results.contains(ConnectivityResult.none)) {
        debugPrint(
          '📡 [مزامنة Firestore] تم رصد اتصال نشط، بدء المزامنة المحلية...',
        );
        syncPendingEvaluations();
      }
    });
  }

  Future<void> _applyFirestoreSync(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    final normalizedEndpoint = endpoint.startsWith('/')
        ? endpoint
        : '/$endpoint';
    final firestore = FirebaseFirestore.instance;

    if (normalizedEndpoint.startsWith('/equipment/')) {
      final equipmentId = normalizedEndpoint
          .split('/equipment/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('equipment')
          .doc(equipmentId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/inventory/')) {
      final inventoryId = normalizedEndpoint
          .split('/inventory/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('inventory')
          .doc(inventoryId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/tasks/')) {
      final taskId = normalizedEndpoint.split('/tasks/').last.split('/').first;
      await firestore
          .collection('tasks')
          .doc(taskId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/competitions/')) {
      final competitionId = normalizedEndpoint
          .split('/competitions/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('competitions')
          .doc(competitionId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/trainings/')) {
      final trainingId = normalizedEndpoint
          .split('/trainings/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('trainings')
          .doc(trainingId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/results/')) {
      final resultId = normalizedEndpoint
          .split('/results/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('results')
          .doc(resultId)
          .set(payload, SetOptions(merge: true));
      return;
    }

    if (normalizedEndpoint.startsWith('/quiz_results/')) {
      final id = normalizedEndpoint
          .split('/quiz_results/')
          .last
          .split('/')
          .first;
      await firestore
          .collection('quiz_results')
          .doc(id)
          .set(payload, SetOptions(merge: true));
      return;
    }

    throw UnsupportedError(
      'Unsupported offline sync endpoint: $normalizedEndpoint',
    );
  }

  Future<void> syncPendingEvaluations() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final store = OfflineRequestStore();
      final pendingRequests = await store.pending();

      if (pendingRequests.isEmpty) {
        return;
      }

      debugPrint(
        '🔄 [مزامنة Firestore] يوجد ${pendingRequests.length} طلب محلي، جاري التزامن...',
      );

      for (final request in pendingRequests) {
        if (FirebaseAuth.instance.currentUser?.uid != uid) break;
        try {
          final payload = jsonDecode(request.jsonData);
          if (payload is Map<String, dynamic>) {
            await _applyFirestoreSync(request.endpoint, payload);
          } else {
            await _applyFirestoreSync(request.endpoint, {'payload': payload});
          }

          await store.remove(request.id);
          debugPrint(
            '✅ [مزامنة Firestore] تم رفع الطلب بنجاح: ${request.endpoint}',
          );
        } catch (e) {
          debugPrint(
            '❌ [مزامنة Firestore] فشل إرسال الطلب ${request.endpoint}: $e',
          );
          break;
        }
      }
    } catch (e) {
      debugPrint('❌ [مزامنة Firestore] خطأ بنيوي داخل محرك المزامنة: $e');
    } finally {
      _isSyncing = false;
    }
  }
}
