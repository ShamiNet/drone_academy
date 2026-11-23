import 'package:flutter/material.dart';
import '../services/browser_push.dart';

class BrowserPushMenu extends StatefulWidget {
  const BrowserPushMenu({super.key});

  @override
  State<BrowserPushMenu> createState() => _BrowserPushMenuState();
}

class _BrowserPushMenuState extends State<BrowserPushMenu> {
  bool? _enabled;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (BrowserPush.supported) _load();
  }

  Future<void> _load() async {
    var enabled = false;
    try {
      enabled = await BrowserPush.isEnabled();
    } catch (_) {}
    if (mounted) setState(() => _enabled = enabled);
  }

  Future<void> _run(String action) async {
    setState(() => _busy = true);
    try {
      if (action == 'enable') await BrowserPush.enable();
      if (action == 'disable') await BrowserPush.disable();
      if (action == 'test') await BrowserPush.test();
      if (!mounted) return;
      _message(switch (action) {
        'enable' => 'فُعّلت إشعارات هذا المتصفح.',
        'disable' => 'أُوقفت إشعارات هذا المتصفح.',
        _ => 'أُرسل إشعار الاختبار إلى خدمة الدفع.',
      });
    } catch (_) {
      if (mounted) {
        _message('تعذّرت العملية. تحقّق من إذن الإشعارات والاتصال.');
      }
    } finally {
      await _load();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (!BrowserPush.supported) return const SizedBox.shrink();
    final enabled = _enabled == true;
    return PopupMenuButton<String>(
      tooltip: 'إشعارات المتصفح',
      icon: Icon(
        enabled ? Icons.notifications_active : Icons.notifications_none,
      ),
      enabled: !_busy && _enabled != null,
      onSelected: _run,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: enabled ? 'disable' : 'enable',
          child: Text(
            enabled ? 'إيقاف إشعارات المتصفح' : 'تفعيل إشعارات المتصفح',
          ),
        ),
        if (enabled)
          const PopupMenuItem(value: 'test', child: Text('إرسال إشعار اختبار')),
      ],
    );
  }
}
