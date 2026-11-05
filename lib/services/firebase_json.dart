import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

/// JSON representation shared by persisted profiles, caches and offline data.
class FirebaseJson {
  static dynamic normalize(dynamic value) {
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is GeoPoint) {
      return {'latitude': value.latitude, 'longitude': value.longitude};
    }
    if (value is DocumentReference) return value.path;
    if (value is Map) {
      return value.map(
        (key, item) => MapEntry(key.toString(), normalize(item)),
      );
    }
    if (value is Iterable) return value.map(normalize).toList();
    return value;
  }

  static Map<String, dynamic> normalizeMap(Map<String, dynamic> value) =>
      Map<String, dynamic>.from(normalize(value) as Map);

  static String encode(dynamic value) => jsonEncode(normalize(value));
}
