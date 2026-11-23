import '../utils/drawer_catalog.dart';
import '../widgets/release_share_dialog.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/safe_image_avatar.dart';
import 'package:drone_academy/utils/admin_access.dart';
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
import 'package:drone_academy/screens/manage_trainings_tab.dart';
import 'package:drone_academy/screens/manage_competitions_tab.dart';
import 'package:drone_academy/screens/manage_users_screen.dart';
import 'package:drone_academy/screens/manage_equipment_screen.dart';
import 'package:drone_academy/screens/manage_inventory_screen.dart';

// استيراد مراكز السيطرة والإعدادات المحدثة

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
  bool _showBanner = false;
  late final Stream<Map<String, dynamic>> _drawerConfig = _apiService
      .streamAppConfig();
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
    _loadBannerPreference();
  }

  Future<void> _loadBannerPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(
          () => _showBanner =
              prefs.getBool('academy_dashboard_banner_visible') ?? false,
        );
      }
    } catch (_) {}
  }

  Future<void> _toggleBanner() async {
    setState(() => _showBanner = !_showBanner);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('academy_dashboard_banner_visible', _showBanner);
    } catch (_) {}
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
    if (!_showBanner) {
      return SizedBox(
        height: 30,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: _toggleBanner,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 28),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.expand_more, size: 16),
            label: const Text(
              'إظهار بطاقة المنظومة',
              style: TextStyle(fontSize: 10),
            ),
          ),
        ),
      );
    }
    final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      2.0,
    );
    return Container(
      height: 54 + 26 * (scale - 1),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2230),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF9800).withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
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
              color: const Color(0xFFFF9800).withValues(alpha: 0.15),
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
                  'منظومة إدارة الأكاديمية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'إدارة البرامج والمستخدمين والموارد من لوحة واحدة',
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'إخفاء بطاقة المنظومة',
            onPressed: _toggleBanner,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
            icon: const Icon(Icons.close, size: 16, color: Colors.white54),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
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

    final bool isAdmin = AdminAccess.isAdmin(ApiService.currentUser);

    // 1. بناء التبويبات والشاشات ديناميكياً بحسب الصلاحيات المفعلة للمستخدم
    final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      2.0,
    );
    final tabHeight = 44.0 + 18 * (scale - 1);
    Widget compactTab(String label, IconData icon) => Tab(
      height: tabHeight,
      iconMargin: const EdgeInsets.only(bottom: 2),
      text: label,
      icon: Icon(icon, size: 18),
    );
    final List<Widget> tabs = [];
    final List<Widget> tabViews = [];

    // أ. المناهج والتدريبات
    if (AppPermissions.has(AppPermissions.viewTrainings)) {
      tabs.add(compactTab(l10n.trainings, Icons.model_training));
      tabViews.add(const ManageTrainingsTab());
    }

    // ب. المسابقات الميدانية
    if (AppPermissions.has(AppPermissions.viewCompetitions)) {
      tabs.add(compactTab(l10n.competitions, Icons.emoji_events));
      tabViews.add(const ManageCompetitionsTab());
    }

    // ج. إدارة المستخدمين (محصورة بالإدارة فقط)
    if (isAdmin) {
      tabs.add(compactTab(l10n.users, Icons.people));
      tabViews.add(const ManageUsersScreen());
    }

    // د. العتاد والمعدات
    if (AppPermissions.has(AppPermissions.viewEquipment)) {
      tabs.add(compactTab(l10n.equipment, Icons.construction));
      tabViews.add(const ManageEquipmentScreen());
    }

    // هـ. المخزون وقطع الغيار
    if (AppPermissions.has(AppPermissions.viewInventory)) {
      tabs.add(compactTab(l10n.inventory, Icons.inventory_2));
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
      child: ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: _bgColor,
          resizeToAvoidBottomInset: false,
          drawer: _buildProfessionalDrawer(l10n),
          appBar: AppBar(
            backgroundColor: _appBarColor,
            elevation: 0,
            centerTitle: true,
            title: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: l10n.home),
                  TextSpan(
                    text: ' · ${l10n.adminDashboard}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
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
                  onPressed: () =>
                      Navigator.pushNamed(context, '/app_settings'),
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
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(
                (_showBanner ? 106 : 74) + 56 * (scale - 1),
              ),
              child: Column(
                children: [
                  _buildOperationalStatusBanner(),
                  TabBar(
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    labelStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    unselectedLabelStyle: const TextStyle(fontSize: 11),
                    dividerHeight: 0,
                    indicatorWeight: 2,
                    isScrollable: false,
                    tabAlignment: TabAlignment.fill,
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
      ),
    );
  }

  Widget _buildProfessionalDrawer(AppLocalizations l10n) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: _drawerConfig,
      builder: (context, snapshot) {
        final items = DrawerCatalog.parse(snapshot.data?['drawerItems']);
        return Theme(
          data: Theme.of(context).copyWith(
            textTheme: Theme.of(context).textTheme.apply(fontFamily: 'Cairo'),
          ),
          child: Drawer(
            backgroundColor: const Color(0xFF1E2230),
            child: Column(
              children: [
                UserAccountsDrawerHeader(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_secondaryColor, _bgColor],
                    ),
                  ),
                  currentAccountPicture: GestureDetector(
                    onTap: _goToProfile,
                    child: SafeImageAvatar(
                      image: (_photoUrl?.isNotEmpty ?? false)
                          ? CachedNetworkImageProvider(_photoUrl!)
                          : null,
                      placeholder: const Icon(
                        Icons.person,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  accountName: Text(
                    _displayName ?? 'مستخدم الأكاديمية',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  accountEmail: Text(_email ?? ''),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: [
                      for (final item in items)
                        if (item['enabled'] == true &&
                            DrawerCatalog.find(
                              item['route'],
                            )!.allowed(ApiService.currentUser))
                          _buildDrawerItem(
                            icon: DrawerCatalog.find(item['route'])!.icon,
                            title: item['label'],
                            onTap: () {
                              Navigator.pop(context);
                              switch (item['route']) {
                                case 'profile':
                                  _goToProfile();
                                  break;
                                case 'contact':
                                  Navigator.of(this.context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ContactDeveloperScreen(),
                                    ),
                                  );
                                  break;
                                case 'share_release':
                                  showReleaseShareDialog(this.context);
                                  break;
                                default:
                                  Navigator.of(
                                    this.context,
                                  ).pushNamed(item['route']);
                              }
                            },
                          ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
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
      },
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
          fontFamily: 'Cairo',
          fontSize: 13,
          height: 1.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
      hoverColor: Colors.white.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    );
  }
}
