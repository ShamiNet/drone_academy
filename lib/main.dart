import 'package:drone_academy/screens/org_chart_screen.dart';
import 'package:drone_academy/screens/user_org_chart_screen.dart';
import 'package:drone_academy/screens/data_operations_screen.dart';
import 'package:drone_academy/utils/admin_access.dart';
import 'package:drone_academy/widgets/admin_route_guard.dart';
import 'dart:async';

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:toastification/toastification.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';

import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/isar_service.dart';
import 'package:drone_academy/services/language_service.dart';
import 'package:drone_academy/services/offline_sync_service.dart';
import 'package:drone_academy/services/offline_evaluation_sync_service.dart';
import 'package:drone_academy/services/notification_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';

import 'package:drone_academy/screens/trainee_challenge_history_screen.dart';
import 'package:drone_academy/screens/app_status_wrapper.dart';
import 'package:drone_academy/screens/splash_screen.dart';
import 'package:drone_academy/screens/daily_schedule_screen.dart';
import 'package:drone_academy/screens/admin_daily_schedule_screen.dart';
import 'package:drone_academy/screens/owner_control_center_screen.dart';
import 'package:drone_academy/screens/admin_app_control_panel.dart';
import 'package:drone_academy/screens/error_logs_screen.dart';
import 'package:drone_academy/screens/organization_workspace_screen.dart';
import 'package:drone_academy/screens/user_blocking_screen.dart';
import 'package:drone_academy/screens/ai_admin_screen.dart';
import 'package:drone_academy/screens/ai_history_screen.dart';
import 'package:drone_academy/screens/admin_quizzes_screen.dart';
import 'package:drone_academy/screens/admin_review_results_screen.dart';
import 'package:drone_academy/screens/admin_progress_access_screen.dart';
import 'package:drone_academy/screens/manage_competitions_tab.dart';
import 'package:drone_academy/screens/manage_tasks_screen.dart';
import 'package:drone_academy/screens/manage_users_screen.dart';
import 'package:drone_academy/screens/manage_trainings_tab.dart';
import 'package:drone_academy/screens/manage_equipment_screen.dart';
import 'package:drone_academy/screens/manage_inventory_screen.dart';
import 'package:drone_academy/screens/bulk_task_import_screen.dart';
import 'package:drone_academy/screens/my_tasks_screen.dart';
import 'package:drone_academy/screens/my_progress_screen.dart';
import 'package:drone_academy/screens/notifications_screen.dart';
import 'package:drone_academy/screens/terminology_screen.dart';
import 'package:drone_academy/screens/advanced_permissions_screen.dart';
import 'package:drone_academy/screens/owner_challenge_reports_screen.dart';
import 'package:drone_academy/screens/owner_challenge_settings_screen.dart';
import 'package:drone_academy/screens/broadcast_control_screen.dart';
import 'package:drone_academy/screens/settings/app_settings_screen.dart';
import 'package:drone_academy/screens/settings/admin_hub_screen.dart';
import 'package:drone_academy/screens/settings/owner_hub_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 2));
  } catch (_) {}

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    ApiService().logAppError(
      error: details.exceptionAsString(),
      stackTrace: details.stack.toString(),
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    ApiService().logAppError(
      error: error.toString(),
      stackTrace: stack.toString(),
    );
    return true;
  };

  await IsarService().init();
  OfflineEvaluationSyncService().listenToNetworkChanges();
  OfflineEvaluationSyncService().syncPendingEvaluations();

  runApp(const MyApp());
}

Widget _buildPermissionGuard({
  required String permissionKey,
  required Widget child,
  required String deniedMessage,
}) {
  final hasAccess = AppPermissions.has(permissionKey);

  if (hasAccess) {
    return child;
  }

  return Scaffold(
    appBar: AppBar(
      title: const Text('عدم الوصول'),
      backgroundColor: const Color(0xFF1E293B),
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          deniedMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );
}

typedef MyAppState = _MyAppState;

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  Locale? _locale;
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSavedLanguage();
    OfflineSyncService.instance.startListening();
    OfflineSyncService.instance.syncPendingMutations();
    NotificationService().initNotifications(context: context);
  }

  @override
  void dispose() {
    unawaited(OfflineSyncService.instance.stopListening());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ApiService().revalidateSessionAccess();
      OfflineSyncService.instance.syncPendingMutations();
      OfflineEvaluationSyncService().syncPendingEvaluations();
    }
  }

  Future<void> _loadSavedLanguage() async {
    final savedLocale = await LanguageService.getSavedLocale();
    if (savedLocale != null && mounted) {
      setState(() => _locale = savedLocale);
    }
  }

  void setLocale(Locale locale) => setState(() => _locale = locale);
  void setThemeMode(ThemeMode mode) => setState(() => _themeMode = mode);

  @override
  Widget build(BuildContext context) {
    return ToastificationWrapper(
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'Drone Academy',
        debugShowCheckedModeBanner: false,
        theme: FlexThemeData.light(
          scheme: FlexScheme.blueWhale,
          surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
          blendLevel: 7,
          visualDensity: FlexColorScheme.comfortablePlatformDensity,
          useMaterial3: true,
          swapColors: true,
        ),
        darkTheme: FlexThemeData.dark(
          scheme: FlexScheme.blueWhale,
          surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
          blendLevel: 13,
          visualDensity: FlexColorScheme.comfortablePlatformDensity,
          useMaterial3: true,
        ),
        themeMode: _themeMode,
        locale: _locale,
        supportedLocales: const [Locale('en'), Locale('ar'), Locale('ru')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routes:
            <String, WidgetBuilder>{
              '/data_operations': (context) => const DataOperationsScreen(),
              '/trainee_challenge_history': (context) =>
                  const TraineeChallengeHistoryScreen(
                    traineeUid: '',
                    traineeName: '',
                  ),
              '/app_settings': (context) => AppSettingsScreen(
                setLocale: setLocale,
                setThemeMode: setThemeMode,
              ),
              '/admin_hub': (context) => const AdminHubScreen(),
              '/owner_hub': (context) => const OwnerHubScreen(),
              '/broadcast_control': (context) => const BroadcastControlScreen(),
              '/owner_control': (context) => const OwnerControlCenterScreen(),
              '/admin_app_control': (context) => const AdminAppControlPanel(),
              '/system_errors': (context) => const ErrorLogsScreen(),
              '/user_blocking': (context) => const UserBlockingScreen(),
              '/advanced_permissions': (context) =>
                  const AdvancedPermissionsScreen(),
              '/owner_challenge_reports': (context) =>
                  const OwnerChallengeReportsScreen(),
              '/owner_challenge_settings': (context) =>
                  const OwnerChallengeSettingsScreen(),
              '/organization_workspace': (context) =>
                  const OrganizationWorkspaceScreen(),
              '/org_chart': (context) => const OrgChartScreen(),
              '/user_org_chart': (context) => const UserOrgChartScreen(),
              '/ai_admin_query': (context) => const AiAdminScreen(),
              '/ai_history': (context) => const AiHistoryScreen(),
              '/admin-schedule': (context) => const AdminDailyScheduleScreen(),
              '/daily-schedule': (context) => _buildPermissionGuard(
                permissionKey: AppPermissions.viewSchedule,
                child: const DailyScheduleScreen(),
                deniedMessage: 'ليس لديك صلاحية عرض البرنامج والجدول اليومي.',
              ),
              '/admin_quizzes': (context) => const AdminQuizzesScreen(),
              '/admin_review_results': (context) =>
                  const AdminReviewResultsScreen(),
              '/admin_progress_access': (context) =>
                  const AdminProgressAccessScreen(),
              '/manage_access': (context) => Scaffold(
                appBar: AppBar(title: const Text('الأدوار وصلاحيات الحسابات')),
                body: const SafeArea(child: ManageUsersScreen()),
              ),
              '/manage_users': (context) => Scaffold(
                appBar: AppBar(title: const Text('حسابات التدريب')),
                body: const SafeArea(child: ManageUsersScreen()),
              ),
              '/manage_trainings': (context) => Scaffold(
                appBar: AppBar(title: const Text('إدارة التدريبات والمناهج')),
                body: const SafeArea(child: ManageTrainingsTab()),
              ),
              '/manage_equipment': (context) => Scaffold(
                appBar: AppBar(title: const Text('إدارة المعدات')),
                body: const SafeArea(child: ManageEquipmentScreen()),
              ),
              '/manage_inventory': (context) => Scaffold(
                appBar: AppBar(title: const Text('إدارة المخزون')),
                body: const SafeArea(child: ManageInventoryScreen()),
              ),
              '/bulk_task_import': (context) => const BulkTaskImportScreen(),
              '/manage_competitions': (context) => Scaffold(
                appBar: AppBar(title: const Text('إدارة المسابقات')),
                body: const SafeArea(child: ManageCompetitionsTab()),
              ),
              '/manage_tasks': (context) => const ManageTasksScreen(),
              '/my_progress': (context) => _buildPermissionGuard(
                permissionKey: AppPermissions.viewProgress,
                child: const MyProgressScreen(),
                deniedMessage: 'ليس لديك صلاحية عرض سجل الإنجاز والتقدم.',
              ),
              '/my_tasks': (context) => _buildPermissionGuard(
                permissionKey: AppPermissions.viewTasks,
                child: const MyTasksScreen(),
                deniedMessage: 'ليس لديك صلاحية عرض الواجبات والمهمات.',
              ),
              '/notifications': (context) => const NotificationsScreen(),
              '/terminology': (context) => _buildPermissionGuard(
                permissionKey: AppPermissions.viewTerminology,
                child: const TerminologyScreen(),
                deniedMessage:
                    'ليس لديك صلاحية الدخول إلى قاموس المصطلحات وتحدي السرعة.',
              ),
            }.map(
              (route, builder) => MapEntry(
                route,
                AdminAccess.ownerRoutes.contains(route) ||
                        AdminAccess.adminRoutes.contains(route)
                    ? (context) => AdminRouteGuard(
                        builder: builder,
                        ownerOnly: AdminAccess.ownerRoutes.contains(route),
                      )
                    : builder,
              ),
            ),
        home: AppStatusWrapper(
          child: SplashScreen(setLocale: setLocale, setThemeMode: setThemeMode),
        ),
      ),
    );
  }
}
