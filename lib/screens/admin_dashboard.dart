import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/admin_quizzes_screen.dart';
import 'package:drone_academy/screens/admin_settings_screen.dart';
import 'package:drone_academy/screens/contact_developer_screen.dart';
import 'package:drone_academy/screens/manage_competitions_tab.dart';
import 'package:drone_academy/screens/manage_equipment_screen.dart';
import 'package:drone_academy/screens/manage_inventory_screen.dart';
import 'package:drone_academy/screens/manage_tasks_screen.dart';
import 'package:drone_academy/screens/manage_trainings_tab.dart';
import 'package:drone_academy/screens/manage_users_screen.dart';
import 'package:drone_academy/screens/owner_control_center_screen.dart';
import 'package:drone_academy/screens/profile_screen.dart';
import 'package:drone_academy/screens/commanders_dashboard_screen.dart';
import 'package:drone_academy/screens/notifications_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/screens/trainee_quizzes_screen.dart';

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

  void _goToSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AdminSettingsScreen()),
    );
  }

  void _goToSupport() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ContactDeveloperScreen()),
    );
  }

  Future<void> _logout() async {
    await _apiService.logout();
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  void _showThemeDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "اختر مظهر التطبيق",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              _buildThemeOption(
                ctx,
                "حسب النظام",
                Icons.settings_brightness,
                ThemeMode.system,
              ),
              _buildThemeOption(
                ctx,
                "فاتح (Light)",
                Icons.light_mode,
                ThemeMode.light,
              ),
              _buildThemeOption(
                ctx,
                "داكن (Dark)",
                Icons.dark_mode,
                ThemeMode.dark,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemeOption(
    BuildContext ctx,
    String title,
    IconData icon,
    ThemeMode mode,
  ) {
    return ListTile(
      leading: Icon(icon, color: Colors.white70),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      onTap: () async {
        widget.setThemeMode(mode);
        await ThemeService.saveThemeMode(mode);
        if (mounted) Navigator.pop(ctx);
      },
    );
  }

  Widget _buildLatestNotificationBanner() {
    final uid =
        (ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'])
            ?.toString();

    if (uid == null) return const SizedBox.shrink();

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('user_notifications')
          .where('uid', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting ||
            !snapshot.hasData ||
            snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }

        final doc = snapshot.data!.docs.first;
        final data = doc.data() as Map<String, dynamic>;
        final bool isRead = data['isRead'] == true;
        final type = (data['data']?['type'] ?? '').toString();

        Color notifColor = _primaryColor;
        if (type == 'task_completed') notifColor = Colors.green;
        if (type == 'task_overdue' || type == 'user_overdue') {
          notifColor = Colors.redAccent;
        }

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            );
          },
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E2230),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isRead
                    ? Colors.white.withValues(alpha: 0.05)
                    : notifColor.withValues(alpha: 0.4),
                width: 1.5,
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
                CircleAvatar(
                  radius: 16,
                  backgroundColor: notifColor.withValues(alpha: 0.15),
                  child: Icon(
                    isRead
                        ? Icons.notifications_none
                        : Icons.notifications_active,
                    color: notifColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              data['title']?.toString() ?? 'تنبيه جديد',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: isRead
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!isRead)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: notifColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'جديد',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data['body']?.toString() ?? '',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.white30,
                  size: 10,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return DefaultTabController(
      length: 5,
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
            IconButton(
              tooltip: 'واجباتي',
              icon: const Icon(
                Icons.assignment_turned_in,
                color: Colors.deepPurpleAccent,
              ),
              onPressed: () => Navigator.pushNamed(context, '/my_tasks'),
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
                _buildLatestNotificationBanner(),
                TabBar(
                  isScrollable: true,
                  labelColor: _primaryColor,
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: _primaryColor,
                  tabs: [
                    Tab(
                      text: l10n.trainings,
                      icon: const Icon(Icons.model_training),
                    ),
                    Tab(
                      text: l10n.competitions,
                      icon: const Icon(Icons.emoji_events),
                    ),
                    Tab(text: l10n.users, icon: const Icon(Icons.people)),
                    Tab(
                      text: l10n.equipment,
                      icon: const Icon(Icons.construction),
                    ),
                    Tab(
                      text: l10n.inventory,
                      icon: const Icon(Icons.inventory_2),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: const TabBarView(
          children: [
            ManageTrainingsTab(),
            ManageCompetitionsTab(),
            ManageUsersScreen(),
            ManageEquipmentScreen(),
            ManageInventoryScreen(),
          ],
        ),
      ),
    );
  }

  Widget _buildProfessionalDrawer(AppLocalizations l10n) {
    final role = (ApiService.currentUser?['role'] ?? '')
        .toString()
        .toLowerCase();
    final bool isSupervisor = (role == 'owner' || role == 'admin');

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
                _displayName ?? 'Admin',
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
                padding: EdgeInsets.zero,
                children: [
                  if (ApiService.currentUser?['email'] == 'kloklop8@gmail.com')
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 4.0,
                      ),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(
                            color: Colors.redAccent,
                            width: 1.5,
                          ),
                        ),
                        tileColor: Colors.redAccent.withValues(alpha: 0.1),
                        leading: const Icon(
                          Icons.security,
                          color: Colors.redAccent,
                          size: 28,
                        ),
                        title: const Text(
                          'مركز تحكم المالك',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.redAccent,
                          size: 16,
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const OwnerControlCenterScreen(),
                            ),
                          );
                        },
                      ),
                    ),

                  if (isSupervisor)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.0,
                        vertical: 4.0,
                      ),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: _primaryColor.withValues(alpha: 0.7),
                            width: 1.5,
                          ),
                        ),
                        tileColor: _primaryColor.withValues(alpha: 0.05),
                        leading: Icon(
                          Icons.analytics_outlined,
                          color: _primaryColor,
                          size: 28,
                        ),
                        title: const Text(
                          'غرفة العمليات والإحصائيات',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        subtitle: const Text(
                          'مراقبة الطيران والجاهزية والمخزن',
                          style: TextStyle(color: Colors.grey, fontSize: 11),
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white70,
                          size: 16,
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const CommandersDashboardScreen(),
                            ),
                          );
                        },
                      ),
                    ),

                  _buildDrawerItem(
                    icon: Icons.calendar_month_rounded,
                    title: "البرنامج اليومي الميداني",
                    color: Colors.tealAccent,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.pushNamed(context, '/admin-schedule');
                    },
                  ),
                  _buildDrawerItem(
                    icon: Icons.calendar_today_rounded,
                    title: "البرنامج اليومي الميداني",
                    color: Colors.tealAccent,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.pushNamed(context, '/daily-schedule');
                    },
                  ),
                  _buildDrawerItem(
                    icon: Icons.person_outline,
                    title: l10n.editProfile,
                    color: Colors.blueAccent,
                    onTap: () {
                      Navigator.pop(context);
                      _goToProfile();
                    },
                  ),
                  _buildDrawerItem(
                    icon: Icons.settings_outlined,
                    title: l10n.appControl,
                    color: Colors.greenAccent,
                    onTap: () {
                      Navigator.pop(context);
                      _goToSettings();
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.translate,
                      color: Color(0xFFFF9800),
                    ),
                    title: const Text('قاموس المصطلحات والأوامر', style: TextStyle(color: Colors.white)),
                    subtitle: const Text('بطاقات ذكية وتحدي سرعة الحفظ', style: TextStyle(color: Colors.white60)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white30),
                    onTap: () => Navigator.pushNamed(context, '/terminology'),
                  ),
                  _buildDrawerItem(
                    icon: Icons.help_outline,
                    title: l10n.contactDeveloperTitle,
                    color: Colors.yellowAccent,
                    onTap: () {
                      Navigator.pop(context);
                      _goToSupport();
                    },
                  ),
                  if (ApiService.currentUser?['canViewQuizzes'] == true ||
                      ApiService.currentUser?['role'] == 'owner')
                    _buildDrawerItem(
                      icon: Icons.quiz_outlined,
                      title: "الاختبارات النظرية",
                      color: Colors.cyanAccent,
                      onTap: () {
                        Navigator.pop(context);
                        final currentUser = ApiService.currentUser;
                        final String uid =
                            currentUser?['uid'] ?? currentUser?['id'] ?? '';
                        final int level =
                            int.tryParse(
                              currentUser?['level']?.toString() ?? '1',
                            ) ??
                            1;

                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => TraineeQuizzesScreen(
                              traineeUid: uid,
                              currentLevel: level,
                            ),
                          ),
                        );
                      },
                    ),
                  ListTile(
                    leading: const Icon(
                      Icons.emoji_events,
                      color: Colors.amber,
                    ),
                    title: const Text(
                      'إدارة المسابقات والاختبارات',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    subtitle: const Text('إضافة أسئلة وعرض لوحة الصدارة', style: TextStyle(color: Colors.white60)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white30),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const AdminQuizzesScreen(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.assignment_turned_in,
                      color: Colors.deepPurpleAccent,
                    ),
                    title: const Text(
                      'الواجبات اليومية',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    subtitle: const Text('إنشاء ومتابعة واجبات المستخدمين', style: TextStyle(color: Colors.white60)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white30),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ManageTasksScreen(),
                        ),
                      );
                    },
                  ),
                  _buildDrawerItem(
                    icon: Icons.wb_sunny_outlined,
                    title: "المظهر (Theme)",
                    color: Colors.orangeAccent,
                    onTap: () {
                      Navigator.pop(context);
                      _showThemeDialog();
                    },
                  ),
                  const Divider(color: Colors.grey),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              child: _buildDrawerItem(
                icon: Icons.logout,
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

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: TextStyle(
          color: color,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      hoverColor: Colors.white.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
    );
  }
}


