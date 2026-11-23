import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class DebugConnectionScreen extends StatefulWidget {
  const DebugConnectionScreen({super.key});

  @override
  State<DebugConnectionScreen> createState() => _DebugConnectionScreenState();
}

class _DebugConnectionScreenState extends State<DebugConnectionScreen> {
  String _status = "اضغط على الزر لفحص الاتصال";
  String _logs = "";
  bool _isLoading = false;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  void _log(String message) {
    debugPrint("DEBUG_TEST: $message");
    setState(() {
      _logs += "$message\n\n";
    });
  }

  Future<void> _testConnection() async {
    setState(() {
      _isLoading = true;
      _logs = "";
      _status = "جاري الاتصال بـ Firestore...";
    });

    try {
      _log('1. محاولة الاتصال بـ Firestore (collection: users)');
      final snapshot = await _firestore
          .collection('academy_users')
          .limit(1)
          .get();
      _log('2. تم استلام الرد. عدد المستندات: ${snapshot.docs.length}');
      _log('3. نجاح!البيانات تأتي من Firestore مباشرة.');
      setState(() => _status = '✅ الاتصال ناجح بـ Firestore!');
    } catch (e) {
      _log('3. حدث استثناء (Exception): $e');
      setState(() => _status = '❌ فشل الاتصال بـ Firestore');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(title: const Text("فحص اتصال Firestore")),
        body: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _status,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _testConnection,
                icon: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Icon(Icons.cloud_done),
                label: const Text("افحص الاتصال الآن"),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(15),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                "سجل العمليات (Logs):",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  child: Text(
                    _logs,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
