import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../utils/admin_access.dart';
import '../widgets/scroll_aware_scaffold.dart';
import 'chat_people_picker.dart';

class UrgentCallScreen extends StatefulWidget {
  const UrgentCallScreen({super.key});
  @override
  State<UrgentCallScreen> createState() => _UrgentCallScreenState();
}

class _UrgentCallScreenState extends State<UrgentCallScreen> {
  Set<String> _selected = {};
  final _message = TextEditingController(
    text: 'المشرف العام يطلب حضوركم. يرجى مراجعة الدردشة.',
  );
  bool _sending = false;
  String? _requestId;
  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final users = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ChatPeoplePicker(initial: _selected, includeGroups: true),
      ),
    );
    if (users != null && mounted) {
      setState(() {
        _selected = users;
        _requestId = null;
      });
    }
  }

  Future<void> _send() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد النداء العاجل'),
        content: Text(
          'سيصل نداء باهتزاز ممتد إلى ${_selected.length} حسابًا بحسب إعدادات أجهزتهم. هل تريد إرساله الآن؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إرسال النداء'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _sending = true);
    try {
      final id = _requestId ??= 'call_${DateTime.now().microsecondsSinceEpoch}';
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('academyurgentcall')
          .call({
            'requestId': id,
            'recipientIds': _selected.toList(),
            'message': _message.text.trim(),
          });
      _requestId = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'جُهز النداء لـ ${result.data['recipients']} حسابًا؛ وصوله يعتمد على اتصالهم وإعدادات الإشعارات.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FirebaseFunctionsException
                  ? e.message ?? 'تعذر إرسال النداء'
                  : 'تعذر إرسال النداء: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AdminAccess.isOwner(ApiService.currentUser)) {
      return const Scaffold(
        body: Center(child: Text('النداء العاجل للمشرف العام فقط')),
      );
    }
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(title: const Text('نداء عاجل')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.campaign_outlined, size: 64, color: Colors.orange),
            const SizedBox(height: 16),
            const Text(
              'استدعاء أفراد أو مجموعة محددة',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text(
              'اختر الأسماء مباشرة أو صفِّها بحسب المجموعة واللواء والتبعية والسرية والمستوى. يهتز أندرويد لمدة ممتدة وفق أذونات الجهاز؛ الويب يستقبل إشعارًا ولا يضمن الهزاز في الخلفية.',
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _sending ? null : _choose,
              icon: const Icon(Icons.people_outline),
              label: Text('اختيار المستلمين (${_selected.length})'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              onChanged: (_) => _requestId = null,
              maxLength: 400,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'نص النداء'),
            ),
            FilledButton.icon(
              onPressed: _sending || _selected.isEmpty ? null : _send,
              icon: const Icon(Icons.vibration),
              label: Text(
                _sending ? 'جارٍ تجهيز النداء…' : 'إرسال النداء العاجل',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
