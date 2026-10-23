import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/widgets/permission_gate.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/profile_screen.dart';
import 'package:drone_academy/screens/contact_developer_screen.dart';
import 'package:drone_academy/screens/notifications_screen.dart';
import 'package:drone_academy/screens/manage_trainings_tab.dart';
import 'package:drone_academy/screens/manage_competitions_tab.dart';
import 'package:drone_academy/screens/manage_users_screen.dart';
import 'package:drone_academy/screens/manage_equipment_screen.dart';
import 'package:drone_academy/screens/manage_inventory_screen.dart';

// استيراد مراكز السيطرة والإعدادات المحدثة
import 'package:drone_academy/screens/settings/app_settings_screen.dart';
import 'package:drone_academy/screens/settings/admin_hub_screen.dart';
import 'package:drone_academy/screens/settings/owner_hub_screen.dart';

class ThemeService {
  static Future<void> saveThemeMode(ThemeMode mode) async {
    debugPrint('🌗 Theme mode saved: ${mode.name}');
  }
}

class AdminDashboard extends StatefulWidget {
  final void Function(ThemeMode) setThemeMode;

  const AdminDashboard({super.key, required this.setThemeMode});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final ApiService _apiService = ApiService();
  String? _photoUrl;
  String? _displayName;
  String? _email;

  final Color _bgColor = const Color(0xFF111318);
  final Color _appBarColor = const Color(0xFF111318);
  final Color _primaryColor = const Color(0xFFFF9800);
  final Color _secondaryColor = const Color(0xFF3F51B5);

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  void _fetchProfile() async {
    final currentUser = ApiService.currentUser;
    if (currentUser != null) {
      final userData = await _apiService.fetchUser(
        currentUser['uid'] ?? currentUser['id'],
      );
      if (mounted && userData != null) {
        setState(() {
          _photoUrl = userData['photoUrl'];
          _displayName = userData['displayName'];
          _email = userData['email'];
        });
      } else if (mounted) {
        setState(() {
          _photoUrl = currentUser['photoUrl'];
          _displayName = currentUser['displayName'];
          _email = currentUser['email'];
        });
      }
    }
  }

  void _goToProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ProfileScreen(setLocale: (l) {})),
    ).then((_) => _fetchProfile());
  }

  Future<void> _logout() async {
    await _apiService.logout();
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  // شريط تنبيه تشغيلي محلي يعبر عبر الـ API دون الاتصال المباشر بـ Firestore
  Widget _buildOperationalStatusBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF9800).withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFFF9800).withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.sensors_rounded,
              color: Color(0xFFFF9800),
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'منظومة الربط الميداني الآمن',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'الاتصال مشفر ومباشر عبر خادم العمليات المركزي (Tunnel Mode)',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(
              Icons.notifications_rounded,
              color: Colors.white54,
              size: 20,
            ),
            onPressed: () => Navigator.pushNamed(context, '/notifications'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final role = (ApiService.currentUser?['role'] ?? '')
        .toString()
        .toLowerCase();
    final bool isOwner =
        role == 'owner' ||
        ApiService.currentUser?['email'] == 'kloklop8@gmail.com';
    final bool isAdmin = role == 'admin' || isOwner;

    // 1. بناء التبويبات والشاشات ديناميكياً بحسب الصلاحيات المفعلة للمستخدم
    final List<Widget> tabs = [];
    final List<Widget> tabViews = [];

    // أ. المناهج والتدريبات
    if (AppPermissions.has(AppPermissions.viewTrainings)) {
      tabs.add(
        Tab(text: l10n.trainings, icon: const Icon(Icons.model_training)),
      );
      tabViews.add(const ManageTrainingsTab());
    }

    // ب. المسابقات الميدانية
    if (AppPermissions.has(AppPermissions.viewCompetitions)) {
      tabs.add(
        Tab(text: l10n.competitions, icon: const Icon(Icons.emoji_events)),
      );
      tabViews.add(const ManageCompetitionsTab());
    }

    // ج. إدارة المستخدمين (محصورة بالإدارة فقط)
    if (isAdmin) {
      tabs.add(Tab(text: l10n.users, icon: const Icon(Icons.people)));
      tabViews.add(const ManageUsersScreen());
    }

    // د. العتاد والمعدات
    if (AppPermissions.has(AppPermissions.viewEquipment)) {
      tabs.add(Tab(text: l10n.equipment, icon: const Icon(Icons.construction)));
      tabViews.add(const ManageEquipmentScreen());
    }

    // هـ. المخزون وقطع الغيار
    if (AppPermissions.has(AppPermissions.viewInventory)) {
      tabs.add(Tab(text: l10n.inventory, icon: const Icon(Icons.inventory_2)));
      tabViews.add(const ManageInventoryScreen());
    }

    // صمام أمان: في حال سُحبت كافة الصلاحيات من المستخدم
    if (tabs.isEmpty) {
      tabs.add(const Tab(text: 'الصلاحيات', icon: Icon(Icons.lock_rounded)));
      tabViews.add(
        const Center(
          child: Text(
            'لا تملك تصريحاً للوصول إلى أي قسم حالياً.\nيرجى مراجعة إدارة العمليات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 15, height: 1.5),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: tabs.length, // يتطابق تلقائياً مع عدد التبويبات المسموحة
      child: Scaffold(
        backgroundColor: _bgColor,
        resizeToAvoidBottomInset: false,
        drawer: _buildProfessionalDrawer(l10n),
        appBar: AppBar(
          backgroundColor: _appBarColor,
          elevation: 0,
          centerTitle: true,
          title: Text(
            l10n.home,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 20,
              color: Colors.white,
            ),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            // زر الإعدادات محصور بالإدارة فقط
            if (isAdmin)
              IconButton(
                tooltip: 'الإعدادات والضبط العام',
                icon: const Icon(
                  Icons.settings_suggest_rounded,
                  color: Color(0xFFFF9800),
                  size: 24,
                ),
                onPressed: () => Navigator.pushNamed(context, '/app_settings'),
              ),
            // 🔒 إظهار زر الواجبات فقط لمن لديه صلاحية الواجبات
            PermissionGate(
              permissionKey: AppPermissions.viewTasks,
              child: IconButton(
                tooltip: 'واجباتي',
                icon: const Icon(
                  Icons.assignment_turned_in,
                  color: Colors.deepPurpleAccent,
                ),
                onPressed: () => Navigator.pushNamed(context, '/my_tasks'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Image.asset('assets/images/logo.png', width: 30),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(160),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 4.0,
                  ),
                  child: Text(
                    l10n.adminDashboard,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _buildOperationalStatusBanner(),
                TabBar(
                  isScrollable: true,
                  labelColor: _primaryColor,
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: _primaryColor,
                  tabs: tabs, // التبويبات الديناميكية
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: tabViews, // الشاشات الديناميكية المطابقة
        ),
      ),
    );
  }

  Widget _buildProfessionalDrawer(AppLocalizations l10n) {
    final role = (ApiService.currentUser?['role'] ?? '')
        .toString()
        .toLowerCase();
    final bool isOwner =
        role == 'owner' ||
        ApiService.currentUser?['email'] == 'kloklop8@gmail.com';
    final bool isAdmin = role == 'admin' || isOwner;

    return Drawer(
      backgroundColor: const Color(0xFF1E2230),
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_secondaryColor, _bgColor],
                ),
              ),
              currentAccountPicture: GestureDetector(
                onTap: _goToProfile,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _primaryColor, width: 2),
                  ),
                  child: CircleAvatar(
                    backgroundColor: Colors.grey.shade800,
                    backgroundImage:
                        (_photoUrl != null && _photoUrl!.isNotEmpty)
                        ? CachedNetworkImageProvider(_photoUrl!)
                        : null,
                    child: (_photoUrl == null)
                        ? const Icon(Icons.person, color: Colors.white)
                        : null,
                  ),
                ),
              ),
              accountName: Text(
                _displayName ?? 'مشغل جوي',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              accountEmail: Text(
                _email ?? '',
                style: TextStyle(color: Colors.grey.shade400),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                children: [
                  // 👑 مركز السيطرة العليا للمالك
                  if (isOwner)
                    _buildHubTile(
                      title: 'مركز السيطرة العليا (Owner)',
                      subtitle: 'الصلاحيات، الحظر، حالة النظام، ومحرك الـ AI',
                      icon: Icons.shield_rounded,
                      color: const Color(0xFFFF9800),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/owner_hub');
                      },
                    ),

                  // 🎖️ غرفة العمليات الإدارية للأدمن
                  if (isAdmin)
                    _buildHubTile(
                      title: 'غرفة العمليات الإدارية (Admin)',
                      subtitle: 'الجداول الميدانية، بنك الاختبارات، والواجبات',
                      icon: Icons.military_tech_rounded,
                      color: const Color(0xFF38BDF8),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/admin_hub');
                      },
                    ),

                  const SizedBox(height: 8),
                  const Divider(color: Colors.white12, height: 16),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Text(
                      'العمليات الميدانية السريعة',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                  // 🔒 1. البرنامج والجدول اليومي
                  PermissionGate(
                    permissionKey: AppPermissions.viewSchedule,
                    child: _buildDrawerItem(
                      icon: Icons.calendar_month_rounded,
                      title: "البرنامج والجدول اليومي",
                      color: Colors.tealAccent,
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/daily-schedule');
                      },
                    ),
                  ),

                  // 🔒 2. قائمة الواجبات والمهمات
                  PermissionGate(
                    permissionKey: AppPermissions.viewTasks,
                    child: _buildDrawerItem(
                      icon: Icons.assignment_turned_in_rounded,
                      title: "قائمة الواجبات والمهمات",
                      color: Colors.deepPurpleAccent,
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/my_tasks');
                      },
                    ),
                  ),

                  // 🔒 3. قاموس المصطلحات التكتيكية
                  PermissionGate(
                    permissionKey: AppPermissions.viewTerminology,
                    child: _buildDrawerItem(
                      icon: Icons.translate_rounded,
                      title: "قاموس المصطلحات التكتيكية",
                      color: Colors.orangeAccent,
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/terminology');
                      },
                    ),
                  ),

                  _buildDrawerItem(
                    icon: Icons.person_outline_rounded,
                    title: l10n.editProfile,
                    color: Colors.blueAccent,
                    onTap: () {
                      Navigator.pop(context);
                      _goToProfile();
                    },
                  ),

                  const Divider(color: Colors.white12, height: 20),

                  // ⚙️ الإعدادات والضبط العام (محصورة بالمدراء والمشرفين فقط)
                  if (isAdmin)
                    _buildDrawerItem(
                      icon: Icons.tune_rounded,
                      title: "الإعدادات والضبط العام",
                      color: const Color(0xFFFF9800),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, '/app_settings');
                      },
                    ),

                  // 📞 التواصل والدعم الفني (متاحة لجميع المستخدمين)
                  _buildDrawerItem(
                    icon: Icons.support_agent_rounded,
                    title: l10n.contactDeveloperTitle,
                    color: Colors.yellowAccent,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ContactDeveloperScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              child: _buildDrawerItem(
                icon: Icons.logout_rounded,
                title: l10n.logout,
                color: Colors.redAccent,
                onTap: _logout,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHubTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35), width: 1.2),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Colors.white54, fontSize: 11),
        ),
        trailing: Icon(Icons.arrow_forward_ios_rounded, color: color, size: 14),
        onTap: onTap,
      ),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(
        title,
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      hoverColor: Colors.white.withOpacity(0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    );
  }
}
