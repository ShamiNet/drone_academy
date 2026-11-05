import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/home_screen.dart';
import 'package:drone_academy/screens/login_screen.dart';
import 'package:drone_academy/widgets/loading_view.dart';
import 'package:drone_academy/main.dart' show MyAppState;

class AuthGate extends StatefulWidget {
  final void Function(Locale)? setLocale;
  final void Function(ThemeMode)? setThemeMode;

  const AuthGate({super.key, this.setLocale, this.setThemeMode});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<bool> _authCheckFuture;

  @override
  void initState() {
    super.initState();
    _authCheckFuture = ApiService().tryAutoLogin();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _authCheckFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(message: "جاري تجهيز بيئة التدريب...");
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
