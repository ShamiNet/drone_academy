import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';

class AdminProgressAccessScreen extends StatefulWidget {
  const AdminProgressAccessScreen({super.key});
  @override
  State<AdminProgressAccessScreen> createState() =>
      _AdminProgressAccessScreenState();
}

class _AdminProgressAccessScreenState extends State<AdminProgressAccessScreen> {
  bool _isLoading = true;
  List<dynamic> _trainees = [];

  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);

  @override
  void initState() {
    super.initState();
    _loadTrainees();
  }

  Future<void> _loadTrainees() async {
    setState(() => _isLoading = true);
    try {
      final allUsers = await ApiService().fetchUsers();
      if (!mounted) return;
      setState(() {
        _trainees = allUsers.where((u) => u['role'] == 'trainee').toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleProgress(String uid, bool currentValue) async {
    try {
      await ApiService().toggleProgressAccess(uid, !currentValue);
      if (!mounted) return;
      _loadTrainees();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطأ تقدم: $e')));
    }
  }

  Future<void> _toggleQuizzesPermission(String uid, bool currentValue) async {
    try {
      await ApiService().toggleQuizzesPermission(uid, !currentValue);
      if (!mounted) return;
      _loadTrainees(); // إعادة جلب البيانات لتحديث الواجهة
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    }
  }

  bool _hasPermission(Map<String, dynamic> user, String permissionKey) {
    return AppPermissions.hasForUser(
      Map<String, dynamic>.from(user),
      permissionKey,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          backgroundColor: bgDark,
          elevation: 0,
          title: const Text(
            'لوحة التصاريح الأمنية',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: accentColor))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _trainees.length,
                itemBuilder: (context, index) {
                  final t = _trainees[index];
                  final uid = t['id'] ?? t['uid'];
                  final bool canViewProg = _hasPermission(
                    t,
                    AppPermissions.viewProgress,
                  );
                  final bool canViewQuizzes = _hasPermission(
                    t,
                    AppPermissions.viewQuizzes,
                  );

                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: cardDark,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      children: [
                        // اسم المتدرب
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: accentColor.withValues(alpha: 0.1),
                            child: const Icon(
                              Icons.person,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            t['displayName'] ?? 'مجهول',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            t['email'] ?? '',
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const Divider(color: Colors.white10, height: 1),
                        // مفتاح تصريح التدريبات
                        SwitchListTile(
                          activeThumbColor: Colors.greenAccent,
                          title: const Text(
                            'رؤية سجل التدريبات (تقدمي)',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          value: canViewProg,
                          onChanged: (val) => _toggleProgress(uid, canViewProg),
                        ),

                        // ... تحت سويتش المسابقات أضف:
                        const Divider(color: Colors.white10, height: 1),
                        SwitchListTile(
                          activeThumbColor: Colors.blueAccent,
                          title: const Text(
                            'رؤية الاختبارات النظرية',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          value: canViewQuizzes,
                          onChanged: (val) =>
                              _toggleQuizzesPermission(uid, canViewQuizzes),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
