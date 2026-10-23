// lib/utils/app_permissions.dart
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';

class AppPermissionItem {
  final String key;
  final String title;
  final String category;
  final IconData icon;

  const AppPermissionItem({
    required this.key,
    required this.title,
    required this.category,
    required this.icon,
  });
}

class AppPermissions {
  // 1. العمليات والمناهج
  static const String viewTrainings = 'canViewTrainings';
  static const String viewCompetitions = 'canViewCompetitions';
  static const String joinCompetitions = 'canJoinCompetitions';
  static const String viewTasks = 'canViewTasks';
  static const String viewQuizzes = 'canViewQuizzes';
  static const String viewTerminology = 'canViewTerminology';

  // 2. العتاد واللوجستيات
  static const String viewEquipment = 'canViewEquipment';
  static const String checkoutEquipment = 'canCheckoutEquipment';
  static const String viewInventory = 'canViewInventory';
  static const String consumeInventory = 'canConsumeInventory';

  // 3. المتابعة والتقارير
  static const String viewProgress = 'canViewProgress';
  static const String viewLeaderboard = 'canViewLeaderboard';
  static const String downloadReports = 'canDownloadReports';
  static const String viewSchedule = 'canViewSchedule';

  // 4. العمليات التكتيكية والإدارة
  static const String sendBroadcast = 'canSendBroadcast';
  static const String viewOrgChart = 'canViewOrgChart';
  static const String useAi = 'canUseAi';

  // القائمة الكاملة مفهرسة حسب التصنيف
  static const List<AppPermissionItem> allPermissions = [
    // العمليات والمناهج
    AppPermissionItem(
      key: viewTrainings,
      title: 'المناهج والتدريبات العملية',
      category: 'المناهج والتدريب',
      icon: Icons.school_rounded,
    ),
    AppPermissionItem(
      key: viewCompetitions,
      title: 'رؤية المسابقات الميدانية',
      category: 'المناهج والتدريب',
      icon: Icons.emoji_events_rounded,
    ),
    AppPermissionItem(
      key: joinCompetitions,
      title: 'المشاركة وتسجيل نتائج المسابقات',
      category: 'المناهج والتدريب',
      icon: Icons.military_tech_rounded,
    ),
    AppPermissionItem(
      key: viewTasks,
      title: 'الواجبات والمهام اليومية',
      category: 'المناهج والتدريب',
      icon: Icons.assignment_rounded,
    ),
    AppPermissionItem(
      key: viewQuizzes,
      title: 'الاختبارات وبنك الأسئلة',
      category: 'المناهج والتدريب',
      icon: Icons.quiz_rounded,
    ),
    AppPermissionItem(
      key: viewTerminology,
      title: 'قاموس المصطلحات وتحدي السرعة',
      category: 'المناهج والتدريب',
      icon: Icons.menu_book_rounded,
    ),

    // العتاد والمخزون
    AppPermissionItem(
      key: viewEquipment,
      title: 'استعراض أسطول الطائرات والمعدات',
      category: 'العتاد واللوجستيات',
      icon: Icons.flight_takeoff_rounded,
    ),
    AppPermissionItem(
      key: checkoutEquipment,
      title: 'استلام وتسليم عهدة المعدات',
      category: 'العتاد واللوجستيات',
      icon: Icons.assignment_ind_rounded,
    ),
    AppPermissionItem(
      key: viewInventory,
      title: 'استعراض المخزون وقطع الغيار',
      category: 'العتاد واللوجستيات',
      icon: Icons.inventory_2_rounded,
    ),
    AppPermissionItem(
      key: consumeInventory,
      title: 'صرف قطع غيار ومواد صيانة',
      category: 'العتاد واللوجستيات',
      icon: Icons.remove_shopping_cart_rounded,
    ),

    // المتابعة والتقارير
    AppPermissionItem(
      key: viewProgress,
      title: 'سجل الإنجاز ونسب الإتقان',
      category: 'المتابعة والتقارير',
      icon: Icons.trending_up_rounded,
    ),
    AppPermissionItem(
      key: viewLeaderboard,
      title: 'لوحة الصدارة والترتيب العام',
      category: 'المتابعة والتقارير',
      icon: Icons.leaderboard_rounded,
    ),
    AppPermissionItem(
      key: downloadReports,
      title: 'إصدار وطباعة تقارير PDF',
      category: 'المتابعة والتقارير',
      icon: Icons.picture_as_pdf_rounded,
    ),
    AppPermissionItem(
      key: viewSchedule,
      title: 'البرنامج والمواعيد اليومية',
      category: 'المتابعة والتقارير',
      icon: Icons.calendar_month_rounded,
    ),

    // الإدارة والنظام
    AppPermissionItem(
      key: sendBroadcast,
      title: 'بث التعميمات والإشعارات العاجلة',
      category: 'الإدارة والنظام',
      icon: Icons.campaign_rounded,
    ),
    AppPermissionItem(
      key: viewOrgChart,
      title: 'الهيكل التنظيمي والكتائب',
      category: 'الإدارة والنظام',
      icon: Icons.account_tree_rounded,
    ),
    AppPermissionItem(
      key: useAi,
      title: 'استشارة المساعد الذكي (AI)',
      category: 'الإدارة والنظام',
      icon: Icons.psychology_rounded,
    ),
  ];

  static bool hasForUser(Map<String, dynamic>? user, String permissionKey) {
    if (user == null) return false;

    final String role = (user['role'] ?? '').toString().toLowerCase();
    if (role == 'owner') return true;

    final permissions = user['permissions'];
    if (permissions is Map) {
      return permissions[permissionKey] == true;
    }

    return user[permissionKey] == true;
  }

  /// التحقق الفوري من صلاحية المستخدم الحالي
  static bool has(String permissionKey) {
    return hasForUser(ApiService.currentUser, permissionKey);
  }
}
