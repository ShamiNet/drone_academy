import 'package:flutter/material.dart';
import 'package:animate_do/animate_do.dart';

class AdminHubScreen extends StatelessWidget {
  const AdminHubScreen({super.key});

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
            Icon(Icons.military_tech_rounded, color: Color(0xFF38BDF8), size: 22),
            SizedBox(width: 8),
            Text(
              'غرفة العمليات الإدارية (Admin)',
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
                title: 'إدارة التدريب والميدان',
                subtitle: 'إشراف مباشر على البرنامج اليومي، إسناد الواجبات، وبنك الاختبارات والأسئلة.',
                icon: Icons.dashboard_customize_rounded,
                accentColor: const Color(0xFF38BDF8),
              ),
            ),
            const SizedBox(height: 24),

            _buildSectionHeader('👥 المستخدمون والموارد', 'إدارة الحسابات والمعدات والمخزون وسجلات الحركة'),
            _buildNavCard(
              context: context,
              icon: Icons.manage_accounts_rounded,
              iconColor: Colors.cyanAccent,
              title: 'إدارة المستخدمين',
              desc: 'إضافة الحسابات وتعديل بيانات المستخدمين وأدوارهم وتبعيتهم',
              route: '/manage_users',
            ),
            _buildNavCard(
              context: context,
              icon: Icons.flight_rounded,
              iconColor: Colors.orangeAccent,
              title: 'إدارة المعدات',
              desc: 'إضافة المعدات وتعديل حالتها ومراجعة سجلات استخدامها',
              route: '/manage_equipment',
            ),
            _buildNavCard(
              context: context,
              icon: Icons.inventory_2_rounded,
              iconColor: Colors.lightGreenAccent,
              title: 'إدارة المخزون',
              desc: 'إدارة الأصناف والكميات وعمليات الصرف والإرجاع',
              route: '/manage_inventory',
            ),
            const SizedBox(height: 20),

            // 📅 1. الجداول والمهام الميدانية
            _buildSectionHeader('📅 الجداول والمهام الميدانية', 'تنسيق الخطط اليومية وإسناد التكليفات الميدانية'),
            FadeInUp(
              duration: const Duration(milliseconds: 450),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.calendar_month_rounded,
                    iconColor: Colors.tealAccent,
                    title: 'إدارة البرنامج والجدول اليومي',
                    desc: 'تنظيم الحصص النظرية، فترات الطيران العملي، والخدمات والرباط',
                    route: '/admin-schedule',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.assignment_turned_in_rounded,
                    iconColor: Colors.blueAccent,
                    title: 'إدارة الواجبات والمهام (Tasks)',
                    desc: 'إسناد تكليفات دورية للمتدربين ومتابعة نسب الإنجاز',
                    route: '/manage_tasks',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.file_upload_rounded,
                    iconColor: Colors.lightBlueAccent,
                    title: 'استيراد الواجبات دفعة واحدة',
                    desc: 'إدخال مجموعة واجبات باستخدام شاشة الاستيراد',
                    route: '/bulk_task_import',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 📝 2. بنك الاختبارات والأسئلة
            _buildSectionHeader('📝 الاختبارات والمناهج', 'إعداد نماذج الاختبارات النظرية والعملية وتحديد المستويات'),
            FadeInUp(
              duration: const Duration(milliseconds: 500),
              child: Column(
                children: [
                  _buildNavCard(
                    context: context,
                    icon: Icons.quiz_rounded,
                    iconColor: Colors.amberAccent,
                    title: 'بنك الاختبارات والأسئلة',
                    desc: 'إضافة اختبارات نظرية وعملية وتحديد مستويات النماذج وتوليدها بالـ AI',
                    route: '/admin_quizzes',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.school_rounded,
                    iconColor: Colors.greenAccent,
                    title: 'إدارة التدريبات والمناهج',
                    desc: 'إضافة البرامج التدريبية وتعديل الخطوات وترتيب المستويات',
                    route: '/manage_trainings',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.rate_review_rounded,
                    iconColor: Colors.orangeAccent,
                    title: 'مراجعة النتائج والتصحيح',
                    desc: 'مراجعة إجابات المتدربين وتعديل التقييمات',
                    route: '/admin_review_results',
                  ),
                  _buildNavCard(
                    context: context,
                    icon: Icons.emoji_events_rounded,
                    iconColor: Colors.yellowAccent,
                    title: 'إدارة المسابقات الميدانية',
                    desc: 'إعداد المسابقات واختيار المتدربين وتسجيل النتائج',
                    route: '/manage_competitions',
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
