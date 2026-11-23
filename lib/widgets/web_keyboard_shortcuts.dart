import 'context_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../utils/admin_access.dart';
import '../utils/app_permissions.dart';

class WebNavigationHistory extends NavigatorObserver {
  final _forward = <RouteSettings>[];
  bool _restoring = false;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    if (route.settings.name == null) {
      _forward.clear();
    } else {
      _forward.add(route.settings);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && !_restoring) _forward.clear();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _forward.clear();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _forward.clear();
  }

  bool goForward() {
    final nav = navigator;
    if (nav == null || _forward.isEmpty) return false;
    final route = _forward.removeLast();
    _restoring = true;
    try {
      nav.pushNamed(route.name!, arguments: route.arguments);
    } finally {
      _restoring = false;
    }
    return true;
  }
}

class WebKeyboardShortcuts extends StatefulWidget {
  const WebKeyboardShortcuts({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.history,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final WebNavigationHistory? history;

  @override
  State<WebKeyboardShortcuts> createState() => _WebKeyboardShortcutsState();
}

class _WebKeyboardShortcutsState extends State<WebKeyboardShortcuts> {
  static final _keys = {
    PhysicalKeyboardKey.digit0: 0,
    PhysicalKeyboardKey.digit1: 1,
    PhysicalKeyboardKey.digit2: 2,
    PhysicalKeyboardKey.digit3: 3,
    PhysicalKeyboardKey.digit4: 4,
    PhysicalKeyboardKey.digit5: 5,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent || keyboard.isAltPressed) return false;
    final profile = ApiService.currentUser;
    final navigator = widget.navigatorKey.currentState;
    final context = navigator?.overlay?.context;
    if (profile == null ||
        navigator == null ||
        context == null ||
        !context.mounted) {
      return false;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.widget is EditableText ||
        focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return false;
    }
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!command && event.logicalKey == LogicalKeyboardKey.backspace) {
      if (keyboard.isShiftPressed) return widget.history?.goForward() ?? false;
      if (!navigator.canPop()) return false;
      navigator.maybePop();
      return true;
    }
    if (command && !keyboard.isShiftPressed) return false;
    final number = _keys[event.physicalKey];
    if (number == 0 ||
        (!command && event.logicalKey == LogicalKeyboardKey.question)) {
      showWebShortcutHelp(context);
      return true;
    }
    final route = switch (number) {
      1 => '/notifications',
      2 when AppPermissions.has(AppPermissions.viewTasks) => '/my_tasks',
      3 when AppPermissions.has(AppPermissions.viewSchedule) =>
        '/daily-schedule',
      4 => '/app_settings',
      5 when AdminAccess.isOwner(profile) => '/owner_hub',
      5 when AdminAccess.isAdmin(profile) => '/admin_hub',
      _ => null,
    };
    if (route == null) return false;
    navigator.pushNamed(route);
    return true;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onSecondaryTapUp: (details) {
      final nav = widget.navigatorKey.currentState;
      final overlay = nav?.overlay?.context;
      if (ApiService.currentUser == null || nav == null || overlay == null) {
        return;
      }
      showContextActions(overlay, details.globalPosition, [
        if (nav.canPop())
          (
            label: 'رجوع',
            icon: Icons.arrow_back,
            run: () {
              nav.maybePop();
            },
          ),
        (
          label: 'الإشعارات',
          icon: Icons.notifications_outlined,
          run: () {
            nav.pushNamed('/notifications');
          },
        ),
        (
          label: 'الإعدادات',
          icon: Icons.settings_outlined,
          run: () {
            nav.pushNamed('/app_settings');
          },
        ),
        (
          label: 'اختصارات لوحة المفاتيح',
          icon: Icons.keyboard,
          run: () {
            showWebShortcutHelp(overlay);
          },
        ),
      ]);
    },
    child: widget.child,
  );
}

Future<void> showWebShortcutHelp(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('اختصارات لوحة المفاتيح'),
    content: const Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        child: Text(
          'Backspace  رجوع\n'
          'Shift + Backspace  تقدّم إلى آخر صفحة معروفة\n'
          'اضغط الرقم مباشرةً خارج حقول الكتابة.\n\n'
          '٠  عرض الاختصارات\n'
          '١  الإشعارات\n'
          '٢  الواجبات\n'
          '٣  الجدول اليومي\n'
          '٤  الإعدادات\n'
          '٥  لوحة المالك أو المدير حسب الحساب\n\n'
          'تعمل الاختصارات خارج حقول الكتابة وللصفحات المسموح بها لحسابك.',
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إغلاق'),
      ),
    ],
  ),
);
