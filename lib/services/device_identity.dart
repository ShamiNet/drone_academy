import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';

class DeviceIdentity {
  static const _channel = MethodChannel('com.drone.academy/device_identity');
  static bool isScoped(String? id) =>
      id != null &&
      RegExp(r'^academy_(android|ios)_[a-f0-9]{64}$').hasMatch(id);
  static Future<String?> current() async {
    String? raw;
    String platform;
    if (Platform.isAndroid) {
      platform = 'android';
      raw = await _channel.invokeMethod<String>('getAndroidId');
    } else if (Platform.isIOS) {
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
