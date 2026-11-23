import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';

class DeviceIdentity {
  static const _channel = MethodChannel('com.drone.academy/device_identity');
  static bool isScoped(String? id) =>
      id != null &&
      RegExp(r'^academy_(android|ios|web)_[a-f0-9]{64}$').hasMatch(id);
  static Future<String?> current() async {
    String? raw;
    String platform;
    if (kIsWeb) {
      platform = 'web';
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      const key = 'academy_browser_installation';
      raw = prefs.getString(key);
      if (raw == null) {
        final random = Random.secure();
        raw = List.generate(
          32,
          (_) => random.nextInt(256),
        ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
        if (!await prefs.setString(key, raw)) return null;
      }
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      platform = 'android';
      raw = await _channel.invokeMethod<String>('getAndroidId');
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      platform = 'ios';
      raw = (await DeviceInfoPlugin().iosInfo).identifierForVendor;
    } else {
      return null;
    }
    if (raw == null || raw.isEmpty) return null;
    return 'academy_${platform}_${sha256.convert(utf8.encode('drone_academy|$platform|$raw'))}';
  }
}

class DeviceAccessDenied implements Exception {
  const DeviceAccessDenied(this.reason);
  final String reason;
  @override
  String toString() => reason;
}
