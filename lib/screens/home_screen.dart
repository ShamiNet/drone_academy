import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/utils/admin_access.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/admin_dashboard.dart';
import 'package:drone_academy/screens/equipment_checkout_screen.dart';
import 'package:drone_academy/screens/inventory_screen.dart';
import 'package:drone_academy/screens/login_screen.dart';
import 'package:drone_academy/screens/notifications_screen.dart';
import 'package:drone_academy/screens/profile_screen.dart';
import 'package:drone_academy/screens/trainee_competitions_screen.dart';
import 'package:drone_academy/screens/trainee_dashboard.dart';
import 'package:drone_academy/screens/trainer_dashboard.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/notification_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/widgets/loading_view.dart';
import 'package:drone_academy/widgets/permission_gate.dart';
import 'package:flutter/material.dart';

class ThemeService {
  static Future<void> saveThemeMode(ThemeMode mode) async {
    debugPrint('Theme mode saved: ${mode.name}');
  }
}

class HomeScreen extends StatefulWidget {
  final void Function(Locale) setLocale;
  final void Function(ThemeMode)? setThemeMode;
  const HomeScreen({super.key, required this.setLocale, this.setThemeMode});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService();
  String? _userName;
  String? _userRole;
  String? _photoUrl;
  bool _isLoading = true;
  bool _hasInventoryAccess = false;

  final Map<int, Widget> _traineeScreenCache = {};
  Stream<QuerySnapshot>? _notificationsStream;
  Animation<double>? _entryAnimation;
  AnimationStatusListener? _entryListener;

  @override
  void initState() {
    super.initState();
    _initNotificationsStream();
    _loadUserData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final animation = ModalRoute.of(context)?.animation;
      if (animation == null || animation.status == AnimationStatus.completed) {
        NotificationService().markNavigationReady();
        return;
      }
      _entryAnimation = animation;
      _entryListener = (status) {
        if (status == AnimationStatus.completed && mounted) {
          animation.removeStatusListener(_entryListener!);
          NotificationService().markNavigationReady();
        }
      };
      animation.addStatusListener(_entryListener!);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ApiService().startUserStatusMonitoring(context);
    });
  }

  void _initNotificationsStream() {
    final uid = ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
    if (uid != null) {
      _notificationsStream = FirebaseFirestore.instance
          .collection('user_notifications')
          .where('uid', isEqualTo: uid)
          .where('isRead', isEqualTo: false)
          .snapshots();
    }
  }

  @override
  void dispose() {
    if (_entryListener != null) {
      _entryAnimation?.removeStatusListener(_entryListener!);
    }
    ApiService().stopMonitoring();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    var user = ApiService.currentUser;

    if (user == null) {
      await _apiService.tryAutoLogin();
      user = ApiService.currentUser;
    }

    if (user != null) {
      final uid = user['uid'] ?? user['id'];
      if (_notificationsStream == null && uid != null) {
        _initNotificationsStream();
      }

      if (mounted) {
        setState(() {
          _userName = user!['displayName'];
          _userRole = user['role'];
          _photoUrl = user['photoUrl'];
          _hasInventoryAccess = AppPermissions.has(
            AppPermissions.viewInventory,
          );
          _isLoading = false;
        });
      }

      try {
        final freshData = await _apiService.fetchUser(uid);
        if (freshData != null &&
            mounted &&
            ApiService.currentUser?['uid'] == uid) {
          ApiService.currentUser = freshData;
          final hasFreshInventoryAccess = AppPermissions.has(
            AppPermissions.viewInventory,
          );
          final isChanged =
              _userName != freshData['displayName'] ||
              _userRole != freshData['role'] ||
              _photoUrl != freshData['photoUrl'] ||
              _hasInventoryAccess != hasFreshInventoryAccess;

          if (isChanged) {
            setState(() {
              _userName = freshData['displayName'];
              _userRole = freshData['role'];
              _photoUrl = freshData['photoUrl'];
              _hasInventoryAccess = hasFreshInventoryAccess;
            });
          }
          if (ApiService.currentUser?['uid'] == uid) {
            await _apiService.saveUserToPrefs(freshData);
          }
        }
      } catch (e) {
        debugPrint("Failed to refresh user data: $e");
      }
    } else {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    }
  }

  Widget _buildNotificationsBell() {
    if (_notificationsStream == null) return const SizedBox.shrink();

    return StreamBuilder<QuerySnapshot>(
      stream: _notificationsStream,
      builder: (context, snapshot) {
        final unreadCount = snapshot.data?.docs.length ?? 0;
        return IconButton(
          tooltip: 'الإشعارات',
          icon: Badge(
            label: Text('$unreadCount'),
            isLabelVisible: unreadCount > 0,
            backgroundColor: Colors.redAccent,
            child: const Icon(Icons.notifications_outlined),
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const NotificationsScreen(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _getCachedScreen(int tabIndex) {
    if (!_traineeScreenCache.containsKey(tabIndex)) {
      late Widget screen;
      switch (tabIndex) {
        case 0:
          screen = const TraineeDashboard();
          break;
        case 1:
          screen = const TraineeCompetitionsScreen();
          break;
        case 2:
          screen = const EquipmentCheckoutScreen();
          break;
        case 3:
          screen = const InventoryScreen();
          break;
        default:
          screen = const SizedBox();
      }
      _traineeScreenCache[tabIndex] = screen;
    }

    return _traineeScreenCache[tabIndex]!;
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (AdminAccess.isAdmin(ApiService.currentUser)) {
      return AdminDashboard(
        setThemeMode: widget.setThemeMode ?? (ThemeMode m) {},
      );
    } else if (_userRole == 'trainer') {
      return TrainerDashboard(onLocaleChange: widget.setLocale);
    } else if (_userRole == 'trainee') {
      List<Tab> tabs = [
        Tab(text: l10n.trainings, icon: const Icon(Icons.model_training)),
      ];
      List<Widget> tabViews = [_getCachedScreen(0)];

      if (_hasInventoryAccess) {
        tabs.addAll([
          Tab(text: l10n.equipment, icon: const Icon(Icons.construction)),
          Tab(text: l10n.inventory, icon: const Icon(Icons.all_inbox)),
        ]);
        tabViews.addAll([_getCachedScreen(2), _getCachedScreen(3)]);
      }

      return DefaultTabController(
        length: tabs.length,
        child: Column(
          children: [
            PermissionGate(
              permissionKey: AppPermissions.viewSchedule,
              child: Card(
                color: const Color(0xFF1E293B),
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Colors.tealAccent.withValues(alpha: 0.3),
                  ),
                ),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Colors.teal,
                    child: Icon(
                      Icons.calendar_month_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: const Text(
                    "البرنامج اليومي الميداني",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  subtitle: const Text(
                    "استعراض مواعيد المحاضرات والتدريب العملي",
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios,
                    size: 16,
                    color: Colors.tealAccent,
                  ),
                  onTap: () => Navigator.pushNamed(context, '/daily-schedule'),
                ),
              ),
            ),
            TabBar(tabs: tabs),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: tabViews,
              ),
            ),
          ],
        ),
      );
    } else {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Card(
              color: const Color(0xFF1E293B),
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: Colors.tealAccent.withValues(alpha: 0.3),
                ),
              ),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.teal,
                  child: Icon(
                    Icons.calendar_month_rounded,
                    color: Colors.white,
                  ),
                ),
                title: const Text(
                  "البرنامج اليومي الميداني",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                subtitle: const Text(
                  "استعراض مواعيد المحاضرات والتدريب العملي",
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                trailing: const Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                  color: Colors.tealAccent,
                ),
                onTap: () => Navigator.pushNamed(context, '/daily-schedule'),
              ),
            ),
            Text(l10n.welcome, style: const TextStyle(fontSize: 24)),
            const SizedBox(height: 10),
            const Text("Role unknown or loading..."),
            ElevatedButton(
              onPressed: _loadUserData,
              child: const Text("Retry"),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brightness = Theme.of(context).brightness;

    if (_isLoading) {
      return const LoadingView(message: "جاري تحضير ملفك الشخصي...");
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(
          title: Text(_userName ?? l10n.home),
          actions: [
            IconButton(
              tooltip: 'دردشة الأكاديمية',
              onPressed: () => Navigator.pushNamed(context, '/chats'),
              icon: const Icon(Icons.chat_bubble_outline),
            ),
            _buildNotificationsBell(),
            IconButton(
              icon: Icon(
                brightness == Brightness.dark
                    ? Icons.light_mode
                    : Icons.dark_mode,
              ),
              onPressed: () async {
                final newMode = brightness == Brightness.dark
                    ? ThemeMode.light
                    : ThemeMode.dark;
                widget.setThemeMode?.call(newMode);
                await ThemeService.saveThemeMode(newMode);
              },
            ),
            if (_userRole == 'trainer')
              IconButton(
                tooltip: 'واجباتي',
                icon: const Icon(
                  Icons.assignment_turned_in,
                  color: Colors.deepPurpleAccent,
                ),
                onPressed: () => Navigator.pushNamed(context, '/my_tasks'),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          ProfileScreen(setLocale: widget.setLocale),
                    ),
                  ).then((_) => _loadUserData());
                },
                child: CircleAvatar(
                  backgroundColor: Colors.grey.shade300,
                  child: ClipOval(
                    child: (_photoUrl != null && _photoUrl!.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: _photoUrl!,
                            width: double.infinity,
                            height: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            errorWidget: (context, url, error) =>
                                const Icon(Icons.person, color: Colors.grey),
                            useOldImageOnUrlChange: true,
                          )
                        : const Icon(Icons.person, color: Colors.grey),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: _buildBody(l10n),
      ),
    );
  }
}
