import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_client_base.dart';

mixin EquipmentInventoryApiMixin on ApiClientBase {
  // ===========================================================================
  // 👑 مسار الأونر الشامل (Owner)
  // ===========================================================================

  /// جلب ملخص النظام الشامل (للمالك)
  Future<Map<String, dynamic>> fetchOwnerSummary() async {
    try {
      final response = await http.get(
        buildUri('/owner/system-summary'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      logApiError("FETCH_OWNER_SUMMARY", "Status: ${response.statusCode}");
      return {};
    } catch (e) {
      logApiError("FETCH_OWNER_SUMMARY", e.toString());
      return {};
    }
  }
  // ===========================================================================
  // 2. Equipment (المعدات وسجلاتها)
  // ===========================================================================

  Stream<List<dynamic>> streamEquipment() =>
      createSmartStream(fetcher: fetchEquipment, cacheKey: 'CACHE_EQUIPMENT');

  Future<List<dynamic>> fetchEquipment() async {
    try {
      final response = await http.get(
        buildUri('/equipment'),
        headers: authHeaders,
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('فشل في جلب بيانات المعدات: ${response.statusCode}');
      }
    } catch (e) {
      logApiError("FETCH_EQUIPMENT", e.toString());
      throw Exception('تعذر الاتصال بالخادم لجلب المعدات');
    }
  }

  Future<List<dynamic>> getEquipment({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_EQUIPMENT',
      fetcher: fetchEquipment,
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> updateEquipment(String id, Map<String, dynamic> updates) async {
    try {
      final payload = withRequester(updates);
      final response = await http.put(
        buildUri('/equipment/$id'),
        headers: authHeaders,
        body: json.encode(payload),
      );
      if (response.statusCode != 200) {
        logApiError("UPDATE_EQUIPMENT", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("UPDATE_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> addEquipment(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (data['createdAt'] != null) {
        payload['createdAt'] = DateTime.now().toIso8601String();
      }
      final response = await http.post(
        buildUri('/equipment'),
        headers: authHeaders,
        body: json.encode(withRequester(payload)),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_EQUIPMENT", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> addEquipmentLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['checkOutTime'] = normalizeDateValue(payload['checkOutTime']);
      payload['checkInTime'] = normalizeDateValue(payload['checkInTime']);
      final response = await http.post(
        buildUri('/equipment_log'),
        headers: authHeaders,
        body: json.encode(withRequester(payload)),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_EQUIP_LOG", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_EQUIP_LOG", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchEquipmentLogs(String id) async {
    try {
      final response = await http.get(
        buildUri('/equipment_log', {'equipmentId': id}),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_EQUIP_LOGS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_EQUIP_LOGS", e.toString());
      return [];
    }
  }

  Future<bool> deleteEquipment(String id) async {
    try {
      final response = await http.delete(
        buildUri('/equipment/$id'),
        headers: authHeaders,
        body: json.encode({'requester': buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        logApiError("DELETE_EQUIPMENT", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("DELETE_EQUIPMENT", e.toString());
      return false;
    }
  }

  Future<bool> deleteEquipmentLog(String id) async {
    try {
      final response = await http.delete(
        buildUri('/equipment_log/$id'),
        headers: authHeaders,
        body: json.encode({'requester': buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        logApiError("DELETE_EQUIP_LOG", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("DELETE_EQUIP_LOG", e.toString());
      return false;
    }
  }

  // ===========================================================================
  // 3. Inventory (المخزون وسجلاته)
  // ===========================================================================

  Stream<List<dynamic>> streamInventory() =>
      createSmartStream(fetcher: fetchInventory, cacheKey: 'CACHE_INVENTORY');

  Future<List<dynamic>> fetchInventory() async {
    try {
      final response = await http.get(
        buildUri('/inventory'),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_INVENTORY", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_INVENTORY", e.toString());
      return [];
    }
  }

  Future<List<dynamic>> getInventory({bool forceRefresh = false}) {
    return fetchWithCache(
      cacheKey: 'CACHE_INVENTORY_FUTURE',
      fetcher: fetchInventory,
      forceRefresh: forceRefresh,
    );
  }

  Future<bool> updateInventoryItem(
    String id,
    Map<String, dynamic> updates,
  ) async {
    try {
      final payload = withRequester(updates);
      final response = await http.put(
        buildUri('/inventory/$id'),
        headers: authHeaders,
        body: json.encode(payload),
      );
      if (response.statusCode != 200) {
        logApiError("UPDATE_INVENTORY", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("UPDATE_INVENTORY", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryItem(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      if (data['createdAt'] != null) {
        payload['createdAt'] = DateTime.now().toIso8601String();
      }
      final response = await http.post(
        buildUri('/inventory'),
        headers: authHeaders,
        body: json.encode(withRequester(payload)),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_INVENTORY", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_INVENTORY", e.toString());
      return false;
    }
  }

  Future<bool> addInventoryLog(Map<String, dynamic> data) async {
    try {
      final payload = Map<String, dynamic>.from(data);
      payload['date'] = normalizeDateValue(payload['date']);
      final response = await http.post(
        buildUri('/inventory_log'),
        headers: authHeaders,
        body: json.encode(withRequester(payload)),
      );
      if (response.statusCode != 200) {
        logApiError("ADD_INV_LOG", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("ADD_INV_LOG", e.toString());
      return false;
    }
  }

  Future<List<dynamic>> fetchInventoryLogs(String id) async {
    try {
      final response = await http.get(
        buildUri('/inventory_log', {'itemId': id}),
        headers: authHeaders,
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(json.decode(response.body));
      }
      logApiError("FETCH_INV_LOGS", "Status: ${response.statusCode}");
      return [];
    } catch (e) {
      logApiError("FETCH_INV_LOGS", e.toString());
      return [];
    }
  }

  Future<bool> deleteInventoryItem(String id) async {
    try {
      final response = await http.delete(
        buildUri('/inventory/$id'),
        headers: authHeaders,
        body: json.encode({'requester': buildRequesterPayload()}),
      );
      if (response.statusCode != 200) {
        logApiError("DELETE_INVENTORY", response.body);
      }
      return response.statusCode == 200;
    } catch (e) {
      logApiError("DELETE_INVENTORY", e.toString());
      return false;
    }
  }
}