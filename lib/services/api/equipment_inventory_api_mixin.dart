import 'package:cloud_firestore/cloud_firestore.dart';
import 'api_client_base.dart';

mixin EquipmentInventoryApiMixin on ApiClientBase {
  FirebaseFirestore get _firestore => firestore;

  // ===========================================================================
  // 👑 مسار ملخص المالك الشامل (Owner System Summary)
  // ===========================================================================

  Future<Map<String, dynamic>> fetchOwnerControlSummary() async {
    final snapshots = await Future.wait([
      for (final collection in ['academy_users', 'system_errors', 'quizzes'])
        _firestore
            .collection(collection)
            .get(const GetOptions(source: Source.server)),
    ]);
    return {
      'usersCount': snapshots[0].docs.length,
      'errorsCount': snapshots[1].docs.length,
      'quizzesCount': snapshots[2].docs.length,
    };
  }

  /// جلب ملخص النظام الشامل للإدارة العليا والمالك
  Future<Map<String, dynamic>> fetchOwnerSummary() async {
    try {
      final usersSnap = await _firestore.collection('academy_users').get();
      final equipSnap = await _firestore.collection('equipment').get();
      final invSnap = await _firestore.collection('inventory').get();
      final trainSnap = await _firestore.collection('trainings').get();
      final resultsSnap = await _firestore.collection('results').get();

      final totalUsers = usersSnap.docs.length;
      final traineesCount = usersSnap.docs
          .where((d) => d.data()['role'] == 'trainee')
          .length;
      final trainersCount = usersSnap.docs
          .where((d) => d.data()['role'] == 'trainer')
          .length;
      final adminsCount = usersSnap.docs
          .where(
            (d) => d.data()['role'] == 'admin' || d.data()['role'] == 'owner',
          )
          .length;

      final totalEquipment = equipSnap.docs.length;
      final inUseEquipment = equipSnap.docs
          .where((d) => d.data()['status'] == 'inUse')
          .length;
      final availableEquipment = equipSnap.docs
          .where((d) => d.data()['status'] == 'available')
          .length;
      final maintenanceEquipment = equipSnap.docs
          .where((d) => d.data()['status'] == 'maintenance')
          .length;

      return {
        'totalUsers': totalUsers,
        'traineesCount': traineesCount,
        'trainersCount': trainersCount,
        'adminsCount': adminsCount,
        'totalEquipment': totalEquipment,
        'inUseEquipment': inUseEquipment,
        'availableEquipment': availableEquipment,
        'maintenanceEquipment': maintenanceEquipment,
        'totalInventory': invSnap.docs.length,
        'totalTrainings': trainSnap.docs.length,
        'totalEvaluations': resultsSnap.docs.length,
      };
    } catch (e) {
      logApiError("FETCH_OWNER_SUMMARY_FIRESTORE", e.toString());
      return {};
    }
  }

  // ===========================================================================
  // 2. Equipment (المعدات والعتاد وسجلاتها)
  // ===========================================================================

  Stream<List<dynamic>> streamEquipment() {
    return _firestore.collection('equipment').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  Future<List<dynamic>> fetchEquipment({bool throwOnError = false}) async {
    try {
      final snapshot = await _firestore.collection('equipment').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_EQUIPMENT_FIRESTORE", e.toString());
      if (throwOnError) rethrow;
      return [];
    }
  }

  Future<List<dynamic>> getEquipment({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_EQUIPMENT',
      fetcher: () => fetchEquipment(throwOnError: true),
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> updateEquipment(String id, Map<String, dynamic> updates) async {
    try {
      final payload = Map<String, dynamic>.from(updates);
      payload.remove('requester');
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('equipment')
          .doc(id)
          .set(payload, SetOptions(merge: true));

      await invalidateCacheKey('CACHE_EQUIPMENT');
      return true;
    } catch (e) {
      logApiError("UPDATE_EQUIPMENT_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> addEquipment(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['createdAt'] = FieldValue.serverTimestamp();
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('equipment').add(payload);
      await invalidateCacheKey('CACHE_EQUIPMENT');
      return true;
    } catch (e) {
      logApiError("ADD_EQUIPMENT_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> addEquipmentLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['checkOutTime'] = normalizeDateValue(payload['checkOutTime']);
      payload['checkInTime'] = normalizeDateValue(payload['checkInTime']);
      payload['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('equipment_log').add(payload);
      return true;
    } catch (e) {
      logApiError("ADD_EQUIP_LOG_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchEquipmentLogs(String id) async {
    try {
      final snapshot = await _firestore
          .collection('equipment_log')
          .where('equipmentId', isEqualTo: id)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_EQUIP_LOGS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> deleteEquipment(String id) async {
    try {
      await _firestore.collection('equipment').doc(id).delete();
      await invalidateCacheKey('CACHE_EQUIPMENT');
      return true;
    } catch (e) {
      logApiError("DELETE_EQUIPMENT_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> deleteEquipmentLog(String id) async {
    try {
      await _firestore.collection('equipment_log').doc(id).delete();
      return true;
    } catch (e) {
      logApiError("DELETE_EQUIP_LOG_FIRESTORE", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 3. Inventory (المخزون وسجلاته)
  // ===========================================================================

  Stream<List<dynamic>> streamInventory() {
    return _firestore.collection('inventory').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  Future<List<dynamic>> fetchInventory({bool throwOnError = false}) async {
    try {
      final snapshot = await _firestore.collection('inventory').get();
      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_INVENTORY_FIRESTORE", e.toString());
      if (throwOnError) rethrow;
      return [];
    }
  }

  Future<List<dynamic>> getInventory({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_INVENTORY_FUTURE',
      fetcher: () => fetchInventory(throwOnError: true),
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> updateInventoryItem(
    String id,
    Map<String, dynamic> updates,
  ) async {
    try {
      final payload = Map<String, dynamic>.from(updates);
      payload.remove('requester');
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore
          .collection('inventory')
          .doc(id)
          .set(payload, SetOptions(merge: true));

      await invalidateCacheKey('CACHE_INVENTORY_FUTURE');
      return true;
    } catch (e) {
      logApiError("UPDATE_INVENTORY_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryItem(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['createdAt'] = FieldValue.serverTimestamp();
      payload['updatedAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('inventory').add(payload);
      await invalidateCacheKey('CACHE_INVENTORY_FUTURE');
      return true;
    } catch (e) {
      logApiError("ADD_INVENTORY_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload.remove('requester');
      payload['date'] = normalizeDateValue(payload['date']);
      payload['createdAt'] = FieldValue.serverTimestamp();

      await _firestore.collection('inventory_log').add(payload);
      return true;
    } catch (e) {
      logApiError("ADD_INV_LOG_FIRESTORE", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchInventoryLogs(String id) async {
    try {
      final snapshot = await _firestore
          .collection('inventory_log')
          .where('itemId', isEqualTo: id)
          .get();

      return snapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      logApiError("FETCH_INV_LOGS_FIRESTORE", e.toString());
      return [];
    }
  }

  Future<bool> deleteInventoryItem(String id) async {
    try {
      await _firestore.collection('inventory').doc(id).delete();
      await invalidateCacheKey('CACHE_INVENTORY_FUTURE');
      return true;
    } catch (e) {
      logApiError("DELETE_INVENTORY_FIRESTORE", e.toString());
      return false;
    }
  }
}
