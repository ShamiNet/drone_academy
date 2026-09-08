import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';

class TacticalSettingsAction extends StatelessWidget {
  final VoidCallback? onSettingsClosed;

  const TacticalSettingsAction({
    super.key,
    this.onSettingsClosed,
  });

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser ?? {};
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();
    final bool isOwner = role == 'owner';
    final bool isAdmin = role == 'admin' || isOwner;

    Color badgeColor = const Color(0xFF38BDF8);
    IconData badgeIcon = Icons.settings_rounded;

    if (isOwner) {
      badgeColor = const Color(0xFFFF9800);
      badgeIcon = Icons.shield_rounded;
    } else if (isAdmin) {
      badgeColor = const Color(0xFF38BDF8);
      badgeIcon = Icons.military_tech_rounded;
    }

    return IconButton(
      tooltip: 'الإعدادات والضبط',
      splashRadius: 22,
      icon: Stack(
        alignment: Alignment.topRight,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF1E2230),
              shape: BoxShape.circle,
              border: Border.all(
                color: badgeColor.withOpacity(0.4),
                width: 1.2,
              ),
            ),
            child: Icon(badgeIcon, color: badgeColor, size: 20),
          ),
          if (isAdmin)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: badgeColor.withOpacity(0.8),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
        ],
      ),
      onPressed: () async {
        await Navigator.pushNamed(context, '/app_settings');
        if (onSettingsClosed != null) {
          onSettingsClosed!();
        }
      },
    );
  }
}
