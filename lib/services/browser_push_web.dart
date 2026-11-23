import 'dart:convert';
import 'dart:js_interop';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'device_identity.dart';

@JS('academyBrowserPush.supported')
external JSBoolean _supported();
@JS('academyBrowserPush.current')
external JSPromise<JSString> _current();
@JS('academyBrowserPush.enable')
external JSPromise<JSString> _enable(JSString publicKey);
@JS('academyBrowserPush.disable')
external JSPromise<JSAny?> _disable();
@JS('academyBrowserPush.consumeInboxLink')
external JSBoolean _consumeInboxLink();

class BrowserPush {
  static const _publicKey =
      'BMO9IGTVRVkCG03qX7r8pBumOkQIkERiXrV6AqlfloHf2WPldscdSbEsnxqyc2YNlLXQFR4CHokBrNRbXP3R-oo';

  static bool get supported => _supported().toDart;
  static bool consumeInboxLink() => _consumeInboxLink().toDart;
  static Future<String> _subscription() async =>
      (await _current().toDart).toDart;
  static Future<bool> isEnabled() async =>
      supported && (await _subscription()).isNotEmpty;

  static Future<void> _call(
    String action,
    String subscription,
    String? expectedUid,
  ) async {
    final deviceId = await DeviceIdentity.current();
    if (expectedUid == null ||
        FirebaseAuth.instance.currentUser?.uid != expectedUid) {
      throw StateError('The account changed.');
    }
    await FirebaseFunctions.instance
        .httpsCallable(
          'academywebpush',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
        )
        .call<Object?>({
          'action': action,
          'subscription': jsonDecode(subscription),
          'deviceId': deviceId,
        });
  }

  static Future<void> enable() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final subscription = (await _enable(_publicKey.toJS).toDart).toDart;
    try {
      await _call('enable', subscription, uid);
    } catch (_) {
      await _disable().toDart;
      rethrow;
    }
  }

  static Future<void> disable() async {
    if (!supported) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final subscription = await _subscription();
    await _disable().toDart;
    if (subscription.isNotEmpty && uid != null) {
      await _call('disable', subscription, uid);
    }
  }

  static Future<void> test() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final subscription = await _subscription();
    await _call('test', subscription, uid);
  }
}
