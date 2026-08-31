import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:drone_academy/services/export_service.dart';

class OwnerControlCenterScreen extends StatefulWidget {
  const OwnerControlCenterScreen({super.key});

  @override
  State<OwnerControlCenterScreen> createState() =>
      _OwnerControlCenterScreenState();
}

class _OwnerControlCenterScreenState extends State<OwnerControlCenterScreen> {
  bool _isLoading = false;
  Map<String, dynamic>? _systemStats;

  @override
  void initState() {
    super.initState();
    _verifyAndLoad();
  }

  Future<void> _verifyAndLoad() async {
    setState(() => _isLoading = true);

    final user = ApiService.currentUser;
    if (user?['email'] != 'kloklop8@gmail.com') {
      Navigator.pop(context);
      return;
    }

    try {
      final stats = await ApiService().fetchOwnerSummary();
      if (mounted) setState(() => _systemStats = stats);
    } catch (e) {
      debugPrint("خطأ في جلب بيانات النظام: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('🛡️ مركز التحكم الشامل (المالك)'),
        centerTitle: true,
        backgroundColor: Colors.redAccent.withValues(alpha: 0.1),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.redAccent),
            )
          : RefreshIndicator(
              onRefresh: _verifyAndLoad,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: const Color(0xFF1E293B),
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Colors.tealAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.teal,
                        child: Icon(Icons.calendar_month_rounded, color: Colors.white),
                      ),
                      title: const Text(
                        "البرنامج اليومي الميداني",
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      subtitle: const Text(
                        "جدولة الحصص، الوجبات، وتحديد المستهدفين",
                        style: TextStyle(color: Colors.white70),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white54),
                      onTap: () {
                        Navigator.pushNamed(context, '/admin-schedule');
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildSystemOverview(),
                  const SizedBox(height: 24),

                  // 1. إدارة التطبيق والنظام
                  _buildSectionTitle("⚙️ إدارة التطبيق والنظام"),
                  _buildGridSection([
                    _buildFeatureCard(
                      "التحكم بالتطبيق",
                      "الإصدارات والصيانة",
                      Icons.settings_applications,
                      Colors.blue,
                      () {
                        Navigator.pushNamed(context, '/admin_app_control');
                      },
                    ),
                    _buildFeatureCard(
                      "سجل الأخطاء",
                      "متابعة أعطال النظام",
                      Icons.bug_report,
                      Colors.redAccent,
                      () {
                        Navigator.pushNamed(context, '/system_errors');
                      },
                    ),
                  ]),

                  const SizedBox(height: 24),

                  // 2. الذكاء الاصطناعي
                  _buildSectionTitle("🤖 الذكاء الاصطناعي"),
                  _buildGridSection([
                    _buildFeatureCard(
                      "المساعد الإداري",
                      "استعلام DB ذكي",
                      Icons.psychology,
                      Colors.purpleAccent,
                      () {
                        Navigator.pushNamed(context, '/ai_admin_query');
                      },
                    ),
                    _buildFeatureCard(
                      "سجل الاستعلامات",
                      "مراجعة أسئلة AI",
                      Icons.manage_history,
                      Colors.indigoAccent,
                      () {
                        Navigator.pushNamed(context, '/ai_history');
                      },
                    ),
                  ]),

                  const SizedBox(height: 24),

                  // 3. التدريب، التقييم والتصاريح
                  _buildSectionTitle("🎓 التدريب والتقييم والتصاريح"),
                  Card(
                    color: const Color(0xFF1E2230),
                    margin: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: const Color(0xFFFF9800).withValues(alpha: 0.3),
                      ),
                    ),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFFF9800,
                          ).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          color: Color(0xFFFF9800),
                        ),
                      ),
                      title: const Text(
                        'إدارة التحدي السريع',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: const Text(
                        'تعديل زمن الأسئلة، التصنيفات، وتصفير لوحة الصدارة',
                        style: TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_ios,
                        color: Color(0xFFFF9800),
                        size: 16,
                      ),
                      onTap: () => Navigator.pushNamed(
                        context,
                        '/owner_challenge_settings',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildGridSection([
                    _buildControlCard(
                      context: context,
                      title: 'سجل تحديات المصطلحات',
                      subtitle: 'مراقبة نتائج المتدربين والسرعة',
                      icon: Icons.query_stats_rounded,
                      iconColor: const Color(0xFFFF9800),
                      badgeText: 'محدث',
                      onTap: () => Navigator.pushNamed(
                        context,
                        '/owner_challenge_reports',
                      ),
                    ),
                    _buildFeatureCard(
                      "البرنامج اليومي",
                      "جدولة الحصص والمستهدفين",
                      Icons.calendar_month_rounded,
                      Colors.teal,
                      () {
                        Navigator.pushNamed(context, '/admin-schedule');
                      },
                    ),
                    _buildFeatureCard(
                      "إدارة الاختبارات",
                      "التحكم بالـ Quizzes",
                      Icons.quiz,
                      Colors.orange,
                      () {
                        Navigator.pushNamed(context, '/admin_quizzes');
                      },
                    ),
                    _buildFeatureCard(
                      "إدارة المسابقات",
                      "تحديات المتدربين",
                      Icons.emoji_events,
                      Colors.amber,
                      () {
                        Navigator.pushNamed(context, '/manage_competitions');
                      },
                    ),
                    _buildFeatureCard(
                      "الواجبات اليومية",
                      "إنشاء ومتابعة الواجبات",
                      Icons.assignment_turned_in,
                      Colors.deepPurpleAccent,
                      () {
                        Navigator.pushNamed(context, '/manage_tasks');
                      },
                    ),
                    _buildFeatureCard(
                      "مراجعة التقارير",
                      "نتائج المتدربين",
                      Icons.analytics,
                      Colors.blueAccent,
                      () {
                        Navigator.pushNamed(context, '/admin_review_results');
                      },
                    ),
                    _buildFeatureCard(
                      "التحكم بالصلاحيات",
                      "إدارة أذونات الألوية",
                      Icons.security_update_good,
                      Colors.orange.shade700,
                      () {
                        Navigator.pushNamed(context, '/advanced_permissions');
                      },
                    ),
                    _buildFeatureCard(
                      "تصاريح المتدربين",
                      "صلاحيات الوصول",
                      Icons.vpn_key,
                      Colors.redAccent,
                      () {
                        Navigator.pushNamed(context, '/admin_progress_access');
                      },
                    ),
                  ]),
                  const SizedBox(height: 24),

                  // 4. الهيكلة والمستخدمين
                  _buildSectionTitle("🏢 الهيكلة والمستخدمين"),
                  _buildGridSection([
                    _buildFeatureCard(
                      "الهيكل التنظيمي",
                      "إدارة الفروع والعقد",
                      Icons.account_tree,
                      Colors.green,
                      () {
                        Navigator.pushNamed(context, '/org_chart');
                      },
                    ),
                    _buildFeatureCard(
                      "مستخدمي الهيكل",
                      "توزيع المستخدمين",
                      Icons.people_alt,
                      Colors.teal,
                      () {
                        Navigator.pushNamed(context, '/user_org_chart');
                      },
                    ),
                    _buildFeatureCard(
                      "إدارة الحظر",
                      "حظر الأجهزة والحسابات",
                      Icons.block,
                      Colors.deepOrange,
                      () {
                        Navigator.pushNamed(context, '/user_blocking');
                      },
                    ),
                  ]),

                  const SizedBox(height: 24),

                  // 5. البيانات والتقارير
                  _buildSectionTitle("📊 البيانات والتقارير"),
                  _buildGridSection([
                    _buildFeatureCard(
                      "التقرير الشامل",
                      "إنشاء تقرير مفصل",
                      Icons.picture_as_pdf,
                      Colors.amber,
                      () {
                        AppNotifications.showSuccess(
                          context,
                          "سيتم فتح التقرير...",
                        );
                      },
                    ),
                    _buildFeatureCard(
                      "نسخة احتياطية",
                      "تصدير قاعدة البيانات",
                      Icons.download,
                      Colors.cyan,
                      () async {
                        setState(() => _isLoading = true);
                        final result = await ExportService.exportDatabase();
                        setState(() => _isLoading = false);
                        if (mounted) AppNotifications.showSuccess(context, result);
                      },
                    ),
                  ]),

                  const SizedBox(height: 24),

                  // 6. إدارة الذاكرة
                  _buildSectionTitle("🧹 إدارة الذاكرة"),
                  _buildActionCard(
                    "مسح كاش النظام بالكامل",
                    "تحديث البيانات لجميع المستخدمين",
                    Icons.cleaning_services,
                    Colors.grey,
                    () async {
                      await ApiService().clearAllCache();
                      if (mounted) {
                        AppNotifications.showSuccess(
                          context,
                          "تم تنظيف الكاش بنجاح",
                        );
                      }
                    },
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildSystemOverview() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            "المستخدمين",
            _systemStats?['usersCount']?.toString() ?? "0",
          ),
          _buildStatItem(
            "الأخطاء",
            _systemStats?['errorsCount']?.toString() ?? "0",
          ),
          _buildStatItem(
            "الاختبارات",
            _systemStats?['activeQuizzes']?.toString() ?? "0",
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildGridSection(List<Widget> children) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.3,
      children: children,
    );
  }

  Widget _buildControlCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    String? badgeText,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: iconColor.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: iconColor, size: 28),
                if (badgeText != null && badgeText.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: iconColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureCard(
    String title,
    String sub,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              sub,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard(
    String title,
    String sub,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return ListTile(
      tileColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: Text(
        sub,
        style: const TextStyle(color: Colors.white54, fontSize: 11),
      ),
      onTap: onTap,
    );
  }
}
