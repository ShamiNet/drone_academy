import 'dart:convert';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'offline_request_store.dart' show PendingRequest;

class OfflineRequestStore {
  final _preferences = SharedPreferencesAsync();

  Future<void> init() async {}

  String? get _prefix {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null ? null : 'academy_offline_request:$uid:';
  }

  Future<void> enqueue(String endpoint, String jsonData) async {
    final prefix = _prefix;
    if (prefix == null) {
      throw StateError('An authenticated session is required.');
    }
    final random = Random.secure();
    final suffix = List.generate(
      16,
      (_) => random.nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final id = '$prefix${DateTime.now().microsecondsSinceEpoch}-$suffix';
    await _preferences.setString(id, jsonEncode([endpoint, jsonData]));
  }

  Future<List<PendingRequest>> pending() async {
    final prefix = _prefix;
    if (prefix == null) return [];
    final keys =
        (await _preferences.getKeys())
            .where((key) => key.startsWith(prefix))
            .toList()
          ..sort();
    final requests = <PendingRequest>[];
    for (final key in keys) {
      final value = await _preferences.getString(key);
      if (value == null) continue;
      final data = jsonDecode(value) as List<dynamic>;
      requests.add((
        id: key,
        endpoint: data[0] as String,
        jsonData: data[1] as String,
      ));
    }
    return requests;
  }

  Future<void> remove(String id) => _preferences.remove(id);
}
