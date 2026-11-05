import 'package:flutter/material.dart';
import '../widgets/admin_route_guard.dart';
import 'settings/owner_hub_screen.dart';

/// Retains the legacy entry point while sharing the complete owner tools.
class OwnerDashboardScreen extends StatelessWidget {
  const OwnerDashboardScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      AdminRouteGuard(ownerOnly: true, builder: (_) => const OwnerHubScreen());
}
