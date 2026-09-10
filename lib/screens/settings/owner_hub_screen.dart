import 'package:flutter/material.dart';
import 'package:animate_do/animate_do.dart';
import 'package:drone_academy/services/api_service.dart';

class OwnerHubScreen extends StatelessWidget {
  const OwnerHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E2230),
        elevation: 0,
        centerTitle: true,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_rounded, color: Color(0xFFFF9800), size: 22),
            SizedBox(width: 8),
            Text(
              'مركز السيطرة العليا (Owner)',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeInDown(
              duration: const Duration(milliseconds: 400),
              child: _buildBanner(
                title: 'غرفة العمليات المركزية',
                subtitle: 'إدارة منظومة الأكاديمية، الصلاحيات، الرقابة التكتيكية، والتحكم البرمجي.',
                icon: Icons.admin_panel_settings_rounded,
                accentColor: const Color(0xFFFF9800),
              ),
            ),
            const SizedBox(height: 24),

            _buildSectionHeader('🗂️ إدارة المشروع', 'الوصول إلى إدارة المستخدمين والتدريب والموارد'),
            _buildNavCard(
              context: context,
              icon: Icons.dashboard_customize_rounded,
              iconColor: Colors.lightBlueAccent,
              title: 'غرفة العمليات الإدارية',
              desc: 'المستخدمون والمناهج والمعدات والمخزون والجداول والواجبات والاختبارات',
              route: '/admin_hub',
            ),
            // Match the existing access check in OwnerControlCenterScreen.
            if (ApiService.currentUser?['email'] == 'kloklop8@gmail.com')
              _buildNavCard(
                context: context,
                icon: Icons.monitor_heart_rounded,
                iconColor: Colors.orangeAccent,
                title: 'مركز التحكم الشامل',
                desc: 'إحصاءات النظام وتصدير البيانات وتنظيف الذاكرة المؤقتة',
                route: '/owner_control',
              ),
            const SizedBox(height: 20),

            // 🛡️ 1. الأمن والتحكم بالنفاذ والهيكل التنظيمي
            _buildSectionHeader('🛡️ الأمن والتصاريح والهيكلية', 'إدارة الحظر، التصاريح الأمنية، وشجرة القيادة والتشكيلات'),
            FadeInUp(
              duration: const Duration(milliseconds: 450),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.gavel_rounded,
                    iconColor: Colors.redAccent,
                    title: 'حظر الأجهزة والمستخدمين',
                    desc: 'قائمة الأجهزة المحظورة عبر Hardware ID وحظر الحسابات الفوري',
                    route: '/user_blocking',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.vpn_key_rounded,
                    iconColor: Colors.amberAccent,
                    title: 'إدارة الصلاحيات المتقدمة',
                    desc: 'تخصيص تصاريح الألوية، والوصول للنتائج، والمسابقات التكتيكية',
                    route: '/advanced_permissions',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.lock_open_rounded,
                    iconColor: Colors.cyanAccent,
                    title: 'صلاحيات رؤية سجل التقدم (التصاريح الأمنية)',
                    desc: 'منح أو حجب وصول المتدربين لعرض سجل إنجازهم واختباراتهم',
                    route: '/admin_progress_access',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.account_tree_rounded,
                    iconColor: Colors.blueAccent,
                    title: 'الهيكل التنظيمي العام (Org Chart)',
                    desc: 'شجرة القيادة، توزيع الوحدات والألوية والمجموعات الميدانية',
                    route: '/org_chart',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.groups_rounded,
                    iconColor: Colors.indigoAccent,
                    title: 'الهيكل التنظيمي للمتدربين',
                    desc: 'عرض قوائم المتدربين موزعين حسب اللواء والتبعية الميدانية',
                    route: '/user_org_chart',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 🏆 2. التدقيق والمسابقات الميدانية
            _buildSectionHeader('🏆 التدقيق والمسابقات الميدانية', 'مراجعة النتائج وتصحيحها وإدارة المنافسات والتحديات'),
            FadeInUp(
              duration: const Duration(milliseconds: 500),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.rate_review_rounded,
                    iconColor: Colors.orangeAccent,
                    title: 'مراجعة النتائج والتصحيح',
                    desc: 'تصحيح الإجابات الكتابية والتقييم الذكي وتحديث نقاط المتدربين',
                    route: '/admin_review_results',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.emoji_events_rounded,
                    iconColor: Colors.yellowAccent,
                    title: 'إدارة المسابقات الميدانية',
                    desc: 'إضافة مسابقات السرعة والتصويب وتوثيق أزمنة المتنافسين',
                    route: '/manage_competitions',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.settings_suggest_rounded,
                    iconColor: Colors.amberAccent,
                    title: 'إعدادات تحدي المصطلحات',
                    desc: 'تحديد وقت الإجابة، عدد الأسئلة، ونظام احتساب النقاط والمضاعفات',
                    route: '/owner_challenge_settings',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.assessment_rounded,
                    iconColor: Colors.lightGreenAccent,
                    title: 'تقارير جولات التحدي',
                    desc: 'سجلات تفصيلية لنتائج المتنافسين وتصفير الصدارة العامة',
                    route: '/owner_challenge_reports',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 📢 3. الاتصالات والبث والتعميم الميداني
            _buildSectionHeader('📢 الاتصالات والبث العملياتي', 'بث التنبيهات والتعميمات العاجلة للألوية والرتب'),
            FadeInUp(
              duration: const Duration(milliseconds: 550),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.campaign_rounded,
                    iconColor: Colors.pinkAccent,
                    title: 'مركز البث والتعميم الميداني',
                    desc: 'شاشة إرسال إشعارات Push موجهة حسب اللواء أو الرتبة أو لجميع المشغلين',
                    route: '/broadcast_control',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ⚙️ 4. حالة النظام والتشغيل
            _buildSectionHeader('⚙️ حالة النظام والتشغيل', 'التحكم بإصدار التطبيق ومراقبة سجل الأعطال البرمجية'),
            FadeInUp(
              duration: const Duration(milliseconds: 600),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.system_update_rounded,
                    iconColor: Colors.tealAccent,
                    title: 'لوحة التحكم بإصدار التطبيق',
                    desc: 'إجبار التحديث، وضع الصيانة، وملاحظات التحديث للنسخ',
                    route: '/admin_app_control',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.bug_report_rounded,
                    iconColor: Colors.deepOrangeAccent,
                    title: 'سجل أخطاء النظام (Error Logs)',
                    desc: 'مراقبة الانهيارات ومشاكل الاتصال والتعامل معها',
                    route: '/system_errors',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 🤖 5. محرك الذكاء الاصطناعي
            _buildSectionHeader('🤖 محرك الذكاء الاصطناعي (AI Core)', 'استعلامات التحليل الإداري وسجلات المعالجة'),
            FadeInUp(
              duration: const Duration(milliseconds: 650),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.psychology_rounded,
                    iconColor: Colors.purpleAccent,
                    title: 'لوحة استعلامات الذكاء الاصطناعي',
                    desc: 'توليد التقارير وتحديث بيانات المنظومة بالذكاء الاصطناعي',
                    route: '/ai_admin_query',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.history_edu_rounded,
                    iconColor: Colors.indigoAccent,
                    title: 'أرشيف استعلامات الـ AI',
                    desc: 'مراجعة كافة الأسئلة والتعديلات السابقة المنفذة عبر المساعد',
                    route: '/ai_history',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withOpacity(0.3), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.12),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accentColor, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
    required String route,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            desc,
            style: const TextStyle(color: Colors.white54, fontSize: 11, height: 1.3),
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white30, size: 14),
        onTap: () => Navigator.pushNamed(context, route),
      ),
    );
  }
}
