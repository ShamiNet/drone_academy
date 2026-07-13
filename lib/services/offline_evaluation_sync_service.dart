// lib/services/offline_evaluation_sync_service.dart

import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drone_academy/models/offline_request.dart';
import 'package:drone_academy/services/isar_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:isar/isar.dart';

class OfflineEvaluationSyncService {
  static final OfflineEvaluationSyncService _instance =
      OfflineEvaluationSyncService._internal();
  factory OfflineEvaluationSyncService() => _instance;
  OfflineEvaluationSyncService._internal();

  final ApiService _apiService = ApiService();
  bool _isSyncing = false;

  /// بدء الاستماع التكتيكي لتغيرات الشبكة والمزامنة الفورية (تم التحديث لدعم مصفوفة الحالات الجديدة)
  void listenToNetworkChanges() {
    Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      // فحص ما إذا كانت القائمة تحتوي على أي اتصال نشط وغير فارغة ولا تقتصر على none
      if (results.isNotEmpty && !results.contains(ConnectivityResult.none)) {
        debugPrint(
          '📡 [مزامنة العهدة والتقييم] تم رصد اتصال نشط بالإنترنت، بدء الفحص الميداني...',
        );
        syncPendingEvaluations();
      }
    });
  }

  /// دالة المزامنة الشاملة للطلبات المخزنة محلياً في Isar
  Future<void> syncPendingEvaluations() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final isar = IsarService().isar;
      // جلب كافة التقييمات المخزنة محلياً أثناء انقطاع التغطية
      final pendingRequests = await isar.offlineRequests.where().findAll();

      if (pendingRequests.isEmpty) {
        _isSyncing = false;
        return;
      }

      debugPrint(
        '🔄 [مزامنة] يوجد ${pendingRequests.length} تقييم معلق محلياً، جاري الرفع تتابعياً...',
      );

      for (var request in pendingRequests) {
        bool success = false;
        try {
          final response = await http.post(
            Uri.parse('${_apiService.baseUrl}${request.endpoint}'),
            body: request.jsonData,
            headers: {"Content-Type": "application/json"},
          );

          if (response.statusCode == 200) {
            success = true;
          }
        } catch (e) {
          debugPrint('❌ [مزامنة] فشل إرسال الطلب المجدول بسبب: $e');
        }

        if (success) {
          // حذف التقييم محلياً فور نجاح رفعه للسيرفر
          await isar.writeTxn(() async {
            await isar.offlineRequests.delete(request.id);
          });
          debugPrint('✅ [مزامنة] تم رفع وتأكيد المستند بنجاح وحذفه محلياً.');
        } else {
          // إيقاف الدورة التكرارية مؤقتاً لضمان الترتيب التتابعي للبيانات
          break;
        }
      }
    } catch (e) {
      debugPrint('❌ [مزامنة] خطأ بنيوي داخل محرك المزامنة: $e');
    } finally {
      _isSyncing = false;
    }
  }
}
