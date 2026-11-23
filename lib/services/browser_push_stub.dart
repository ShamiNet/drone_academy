class BrowserPush {
  static Future<void> disable() async {}
  static bool consumeInboxLink() => false;
  static bool get supported => false;
  static Future<bool> isEnabled() async => false;
  static Future<void> enable() async {}
  static Future<void> test() async {}
}
