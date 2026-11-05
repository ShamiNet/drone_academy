import 'package:flutter/material.dart';
import 'package:drone_academy/screens/settings/app_settings_screen.dart';
import 'package:drone_academy/main.dart' show MyAppState;

class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final myAppState = context.findAncestorStateOfType<MyAppState>();

    return AppSettingsScreen(
      setLocale: (locale) {
        if (myAppState != null) {
          myAppState.setLocale(locale);
        }
      },
      setThemeMode: (mode) {
        if (myAppState != null) {
          myAppState.setThemeMode(mode);
        }
      },
    );
  }
}
