import 'package:drone_academy/screens/admin_daily_schedule_screen.dart';
import 'package:drone_academy/screens/daily_schedule_screen.dart';
// lib/main.dart

import 'dart:ui';
import 'package:drone_academy/screens/advanced_permissions_screen.dart';
import 'package:drone_academy/screens/my_progress_screen.dart';
import 'package:drone_academy/screens/owner_challenge_reports_screen.dart';
import 'package:drone_academy/screens/owner_challenge_settings_screen.dart';
import 'package:drone_academy/screens/terminology_screen.dart';
import 'package:drone_academy/services/isar_service.dart';
import 'package:drone_academy/services/offline_evaluation_sync_service.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:toastification/toastification.dart';

// الاستيرادات الأساسية للخدمات والثيم
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/app_status_wrapper.dart';
import 'package:drone_academy/screens/splash_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/language_service.dart';
import 'package:drone_academy/services/offline_sync_service.dart';

// استيراد شاشات لوحة تحكم المالك
import 'package:drone_academy/screens/owner_control_center_screen.dart';
import 'package:drone_academy/screens/admin_app_control_panel.dart';
import 'package:drone_academy/screens/error_logs_screen.dart';
import 'package:drone_academy/screens/org_chart_screen.dart';
import 'package:drone_academy/screens/user_org_chart_screen.dart';
import 'package:drone_academy/screens/user_blocking_screen.dart';
import 'package:drone_academy/screens/ai_admin_screen.dart';
import 'package:drone_academy/screens/ai_history_screen.dart';
import 'package:drone_academy/screens/admin_quizzes_screen.dart';
import 'package:drone_academy/screens/admin_review_results_screen.dart';
import 'package:drone_academy/screens/admin_progress_access_screen.dart';
import 'package:drone_academy/screens/manage_competitions_tab.dart';
import 'package:drone_academy/screens/manage_tasks_screen.dart';
import 'package:drone_academy/screens/my_tasks_screen.dart';
import 'package:drone_academy/screens/notifications_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// 📊 متغير عام لقياس الأداء
class PerformanceTracker {
  static final DateTime appStartTime = DateTime.now();
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ⚡ تهيئة Firebase
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint("Firebase init error: $e");
  }

  // ⚡ تفعيل المداومة في Firestore
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
  );

  // التقاط أخطاء Flutter
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    ApiService().logAppError(
      error: details.exceptionAsString(),
      stackTrace: details.stack.toString(),
    );
  };

  // التقاط الأخطاء غير المتزامنة
  PlatformDispatcher.instance.onError = (error, stack) {
    ApiService().logAppError(
      error: error.toString(),
      stackTrace: stack.toString(),
    );
    return true;
  };

  // تهيئة Isar
  await IsarService().init();

  // 🆕 تشغيل واستدعاء الخدمة التكتيكية للعمل بدون إنترنت
  OfflineEvaluationSyncService().listenToNetworkChanges();

  // محاولة المزامنة الفورية عند الإقلاع إذا كان هناك بيانات معلقة مسبقاً
  await OfflineEvaluationSyncService().syncPendingEvaluations();

  runApp(const MyApp());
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
    OfflineSyncService.instance.syncPendingMutations();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      OfflineSyncService.instance.syncPendingMutations();
    }
  }

  Future<void> _loadSavedLanguage() async {
    final savedLocale = await LanguageService.getSavedLocale();
    if (savedLocale != null && mounted) {
      setState(() {
        _locale = savedLocale;
      });
    }
  }

  void setLocale(Locale locale) {
    setState(() {
      _locale = locale;
    });
  }

  void setThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ToastificationWrapper(
      child: MaterialApp(
        navigatorKey: navigatorKey, // 👈 أضف هذا السطر هنا
        title: 'Drone Academy',
        theme: FlexThemeData.light(
          scheme: FlexScheme.blueWhale,
          surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
          blendLevel: 7,
          subThemesData: const FlexSubThemesData(
            blendOnLevel: 10,
            useM2StyleDividerInM3: true,
            alignedDropdown: true,
            useInputDecoratorThemeInDialogs: true,
          ),
          visualDensity: FlexColorScheme.comfortablePlatformDensity,
          useMaterial3: true,
          swapColors: true,
        ),
        darkTheme: FlexThemeData.dark(
          scheme: FlexScheme.blueWhale,
          surfaceMode: FlexSurfaceMode.highSurfaceLowScaffold,
          blendLevel: 13,
          subThemesData: const FlexSubThemesData(
            blendOnLevel: 20,
            useM2StyleDividerInM3: true,
          ),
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

        // 🛡️ تعريف المسارات (Routes)
        routes: {
          '/admin-schedule': (context) => const AdminDailyScheduleScreen(),
          '/daily-schedule': (context) => const DailyScheduleScreen(),
          '/owner_control': (context) => const OwnerControlCenterScreen(),
          '/admin_app_control': (context) => const AdminAppControlPanel(),
          '/system_errors': (context) => const ErrorLogsScreen(),
          '/org_chart': (context) => const OrgChartScreen(),
          '/user_org_chart': (context) => const UserOrgChartScreen(),
          '/user_blocking': (context) => const UserBlockingScreen(),
          '/ai_admin_query': (context) => const AiAdminScreen(),
          '/ai_history': (context) => const AiHistoryScreen(),
          '/admin_quizzes': (context) => const AdminQuizzesScreen(),
          '/admin_review_results': (context) =>
              const AdminReviewResultsScreen(),
          '/admin_progress_access': (context) =>
              const AdminProgressAccessScreen(),
          '/manage_competitions': (context) =>
              const Scaffold(body: SafeArea(child: ManageCompetitionsTab())),
          '/advanced_permissions': (context) =>
              const AdvancedPermissionsScreen(),
          '/my_progress': (context) => const MyProgressScreen(),
          '/manage_tasks': (context) => const ManageTasksScreen(),
          '/my_tasks': (context) => const MyTasksScreen(),
          '/notifications': (context) => const NotificationsScreen(),
          '/terminology': (context) => const TerminologyScreen(),
          '/owner_challenge_reports': (context) =>
              const OwnerChallengeReportsScreen(),
          '/owner_challenge_settings': (context) =>
              const OwnerChallengeSettingsScreen(),
        },

        home: AppStatusWrapper(
          child: SplashScreen(setLocale: setLocale, setThemeMode: setThemeMode),
        ),
      ),
    );
  }
}
