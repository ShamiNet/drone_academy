import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
// مساراتك السابقة

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadOwnerStats();
  }

  Future<void> _loadOwnerStats() async {
    setState(() => _isLoading = true);
    final user = ApiService.currentUser;
    // التحقق من الأمان داخل الشاشة
    if (user?['email'] != 'kloklop8@gmail.com') {
      Navigator.pop(context);
      return;
    }
    // هنا استدعاء مسار السيرفر الجديد (owner/system-summary)
    // سأختصر الكود للعرض التوضيحي
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('🔐 لوحة تحكم الشامي (Owner)'),
        backgroundColor: Colors.redAccent.withValues(alpha: 0.1),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
            Card(
              elevation: 3,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.blueAccent,
                  child: Icon(Icons.calendar_today, color: Colors.white),
                ),
                title: const Text(
                  "البرنامج اليومي الميداني",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text("جدولة الحصص، الوجبات، وتحديد المستهدفين"),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.pushNamed(context, '/admin-schedule');
                },
              ),
            ),
                _buildOwnerCard(
                  "إدارة الأخطاء النظامية",
                  "مراجعة وحذف سجلات الأخطاء البرمجية",
                  Icons.bug_report,
                  Colors.redAccent,
                  () => Navigator.pushNamed(context, '/system_errors'),
                ),
                _buildOwnerCard(
                  "تحديث الإصدارات (Config)",
                  "التحكم في MinVersion و UpdateUrl",
                  Icons.system_update,
                  Colors.blueAccent,
                  () => Navigator.pushNamed(context, '/version_config'),
                ),
                _buildOwnerCard(
                  "المساعد الإداري AI",
                  "الاستعلام الذكي عن قاعدة البيانات بالكامل",
                  Icons.psychology,
                  Colors.purpleAccent,
                  () => Navigator.pushNamed(context, '/ai_admin_query'),
                ),
                _buildOwnerCard(
                  "تنظيف الذاكرة المؤقتة",
                  "مسح الكاش لجميع المستخدمين",
                  Icons.cleaning_services,
                  Colors.orangeAccent,
                  () => ApiService().clearAllCache(),
                ),
              ],
            ),
    );
  }

  Widget _buildOwnerCard(
    String title,
    String sub,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Card(
      color: const Color(0xFF1E293B),
      child: ListTile(
        leading: Icon(icon, color: color, size: 30),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          sub,
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: Colors.white24,
        ),
        onTap: onTap,
      ),
    );
  }
}

