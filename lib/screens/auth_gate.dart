import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/home_screen.dart';
import 'package:drone_academy/screens/login_screen.dart';
import 'package:drone_academy/widgets/loading_view.dart';
import 'package:drone_academy/main.dart' show MyAppState;

class AuthGate extends StatefulWidget {
  final void Function(Locale)? setLocale;
  final void Function(ThemeMode)? setThemeMode;
  final Future<bool> Function()? restoreSession;

  const AuthGate({
    super.key,
    this.setLocale,
    this.setThemeMode,
    this.restoreSession,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Future<bool> _authCheckFuture;

  @override
  void initState() {
    super.initState();
    _authCheckFuture = (widget.restoreSession ?? ApiService().tryAutoLogin)();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _authCheckFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(message: "جاري تجهيز بيئة التدريب...");
        }

        if (snapshot.hasError) {
          return ScrollAwareScaffold(
            child: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wifi_off_rounded, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'جلسة الدخول محفوظة. تعذّر التحقق منها الآن؛ تحقّق من الاتصال وأعد المحاولة.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => setState(() {
                          _authCheckFuture =
                              (widget.restoreSession ??
                              ApiService().tryAutoLogin)();
                        }),
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (snapshot.hasData && snapshot.data == true) {
          final myAppState = context.findAncestorStateOfType<MyAppState>();
          return HomeScreen(
            setLocale:
                widget.setLocale ??
                (myAppState != null
                    ? (Locale locale) => myAppState.setLocale(locale)
                    : (Locale locale) {}),
            setThemeMode:
                widget.setThemeMode ??
                (myAppState != null
                    ? (ThemeMode mode) => myAppState.setThemeMode(mode)
                    : (ThemeMode mode) {}),
          );
        }

        return const LoginScreen();
      },
    );
  }
}
