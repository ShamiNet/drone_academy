import 'package:flutter/material.dart';
import 'admin_access.dart';
import 'app_permissions.dart';
import 'administration_catalog.dart';

class DrawerPage {
  const DrawerPage(
    this.route,
    this.title,
    this.icon, {
    this.permission,
    this.adminOnly = false,
  });
  final String route, title;
  final IconData icon;
  final String? permission;
  final bool adminOnly;
  bool allowed(Map<String, dynamic>? user) {
    if (AdminAccess.ownerRoutes.contains(route)) {
      return AdminAccess.isOwner(user);
    }
    if (adminOnly || AdminAccess.adminRoutes.contains(route)) {
      return AdminAccess.isAdmin(user);
    }
    return permission == null || AppPermissions.hasForUser(user, permission!);
  }
}

class DrawerCatalog {
  static final List<DrawerPage> pages =
      [
        const DrawerPage('/chats', 'دردشة الأكاديمية', Icons.chat_outlined),
        const DrawerPage('/urgent_call', 'نداء عاجل', Icons.campaign_outlined),
        const DrawerPage('/owner_hub', 'مركز المالك', Icons.shield_outlined),
        const DrawerPage(
          '/admin_hub',
          'مركز الإدارة',
          Icons.dashboard_outlined,
          adminOnly: true,
        ),
        const DrawerPage(
          '/daily-schedule',
          'البرنامج والجدول اليومي',
          Icons.calendar_month,
          permission: AppPermissions.viewSchedule,
        ),
        const DrawerPage(
          '/my_tasks',
          'واجباتي',
          Icons.assignment_outlined,
          permission: AppPermissions.viewTasks,
        ),
        const DrawerPage(
          '/my_progress',
          'تقدمي',
          Icons.insights,
          permission: AppPermissions.viewProgress,
        ),
        const DrawerPage(
          '/terminology',
          'قاموس المصطلحات',
          Icons.translate,
          permission: AppPermissions.viewTerminology,
        ),
        const DrawerPage(
          '/notifications',
          'مركز الإشعارات',
          Icons.notifications_outlined,
        ),
        const DrawerPage(
          '/organization_workspace',
          'مركز الهيكل التنظيمي',
          Icons.account_tree_outlined,
        ),
        const DrawerPage(
          '/trainee_challenge_history',
          'سجل تحدياتي',
          Icons.history,
          permission: AppPermissions.viewTerminology,
        ),
        const DrawerPage('profile', 'الملف الشخصي', Icons.person_outline),
        const DrawerPage(
          '/app_settings',
          'الإعدادات والضبط',
          Icons.tune,
          adminOnly: true,
        ),
        const DrawerPage(
          'share_release',
          'مشاركة رابط تنزيل التطبيق',
          Icons.share_outlined,
          adminOnly: true,
        ),
        const DrawerPage('contact', 'الدعم والتواصل', Icons.support_agent),
        const DrawerPage(
          '/drawer_settings',
          'تخصيص القائمة الجانبية',
          Icons.menu_open,
        ),
        for (final group in [
          ...AdministrationCatalog.owner,
          ...AdministrationCatalog.admin,
        ])
          for (final tool in group.tools)
            DrawerPage(tool.route, tool.title, tool.icon),
      ].fold<List<DrawerPage>>([], (items, page) {
        if (!items.any((item) => item.route == page.route)) items.add(page);
        return items;
      });
  static DrawerPage? find(String route) {
    for (final page in pages) {
      if (page.route == route) return page;
    }
    return null;
  }

  static List<Map<String, dynamic>> defaults() => [
    for (final route in [
      '/owner_hub',
      '/admin_hub',
      '/daily-schedule',
      '/my_tasks',
      '/chats',
      '/urgent_call',
      '/terminology',
      'profile',
      'share_release',
      '/app_settings',
      'contact',
    ])
      {'route': route, 'label': find(route)!.title, 'enabled': true},
  ];
  static List<Map<String, dynamic>> parse(dynamic raw) {
    if (raw is! List) return defaults();
    final result = <Map<String, dynamic>>[];
    for (final item in raw.take(60)) {
      if (item is! Map || item['route'] is! String) continue;
      final page = find(item['route']);
      if (page == null || result.any((entry) => entry['route'] == page.route)) {
        continue;
      }
      final label = (item['label'] ?? page.title).toString().trim();
      result.add({
        'route': page.route,
        'label': label.isEmpty
            ? page.title
            : label.substring(0, label.length.clamp(0, 60)),
        'enabled': item['enabled'] != false,
      });
    }
    return result;
  }
}
