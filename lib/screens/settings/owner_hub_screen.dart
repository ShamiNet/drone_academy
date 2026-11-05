import 'package:flutter/material.dart';
import '../../widgets/administration_hub.dart';

class OwnerHubScreen extends StatelessWidget {
  const OwnerHubScreen({super.key});
  @override
  Widget build(BuildContext context) => const AdministrationHub(owner: true);
}
