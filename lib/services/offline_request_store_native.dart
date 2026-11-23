import 'package:isar/isar.dart';
import '../models/offline_request.dart';
import 'isar_service.dart';
import 'offline_request_store.dart' show PendingRequest;

class OfflineRequestStore {
  Future<void> init() => IsarService().init();

  Future<void> enqueue(String endpoint, String jsonData) async {
    final isar = IsarService().isar;
    final request = OfflineRequest()
      ..endpoint = endpoint
      ..jsonData = jsonData
      ..createdAt = DateTime.now();
    await isar.writeTxn(() => isar.offlineRequests.put(request));
  }

  Future<List<PendingRequest>> pending() async {
    final requests = await IsarService().isar.offlineRequests.where().findAll();
    return [
      for (final request in requests)
        (
          id: request.id.toString(),
          endpoint: request.endpoint,
          jsonData: request.jsonData,
        ),
    ];
  }

  Future<void> remove(String id) async {
    final isar = IsarService().isar;
    await isar.writeTxn(() => isar.offlineRequests.delete(int.parse(id)));
  }
}
