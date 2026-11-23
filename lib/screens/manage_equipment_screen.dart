import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/safe_image_avatar.dart';
import '../widgets/context_actions.dart';
// lib/screens/manage_equipment_screen.dart

import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/edit_equipment_screen.dart';
import 'package:drone_academy/screens/equipment_history_screen.dart';
import 'package:drone_academy/services/api_service.dart'; // استيراد الخدمة
import 'package:drone_academy/widgets/empty_state_widget.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/utils/equipment_action_helper.dart';

class ManageEquipmentScreen extends StatefulWidget {
  const ManageEquipmentScreen({super.key});

  @override
  State<ManageEquipmentScreen> createState() => _ManageEquipmentScreenState();
}

class _ManageEquipmentScreenState extends State<ManageEquipmentScreen> {
  final ApiService _apiService = ApiService(); // استخدام الخدمة
  late AppLocalizations l10n;
  late Future<List<dynamic>> _equipmentFuture;

  @override
  void initState() {
    super.initState();
    _equipmentFuture = _apiService.getEquipment();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    l10n = AppLocalizations.of(context)!;
  }

  Future<void> _onRefresh() async {
    setState(() {
      _equipmentFuture = _apiService.getEquipment(forceRefresh: true);
    });
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'available':
        return const Color(0xFF4CAF50);
      case 'inUse':
        return const Color(0xFFFF9800);
      case 'inMaintenance':
        return const Color(0xFFF44336);
      default:
        return Colors.grey;
    }
  }

  String _translateKey(String key) {
    switch (key) {
      case 'drone':
        return l10n.drone;
      case 'battery':
        return l10n.battery;
      case 'controller':
        return l10n.controller;
      case 'other':
        return l10n.other;
      case 'available':
        return l10n.available;
      case 'inUse':
        return l10n.inUse;
      case 'inMaintenance':
        return l10n.inMaintenance;
      default:
        return key;
    }
  }

  IconData _getIconForType(String type) {
    switch (type) {
      case 'drone':
        return Icons.flight;
      case 'battery':
        return Icons.battery_std;
      case 'controller':
        return Icons.gamepad;
      default:
        return Icons.build;
    }
  }

  void _showDeleteConfirmationDialog(String id, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          l10n.confirmDeletion,
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          '${l10n.areYouSureDelete} $name?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          TextButton(
            child: Text(l10n.delete, style: const TextStyle(color: Colors.red)),
            onPressed: () async {
              final deleted = await _apiService.deleteEquipment(id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (!mounted) return;

              if (deleted) {
                _onRefresh();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حذف المعدة بنجاح')),
                );
              } else {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(l10n.failed)));
              }
            },
          ),
        ],
      ),
    );
  }

  void _openEditEquipment(Map<String, dynamic> eq) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditEquipmentScreen(equipment: eq)),
    ).then((_) => _onRefresh());
  }

  // وبدجت بطاقة المعدة المطورة الشاملة لشريط العمليات التكتيكية السريعة وإدارة العهدة
  Widget _buildEquipmentTile(
    Map<String, dynamic> eq,
    VoidCallback onRefreshNeeded,
  ) {
    final status = eq['status'] ?? 'available';
    final isAvailable = status == 'available';
    final isBattery = eq['type'] == 'battery';
    final String? imageUrl = eq['imageUrl'];

    return ContextActionRegion(
      actions: [
        (
          label: "سجل المعدات",
          icon: Icons.history,
          run: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EquipmentHistoryScreen(
                equipmentId: eq['id'],
                equipmentName: eq['name'] ?? '',
              ),
            ),
          ),
        ),
        (
          label: "تعديل المعدة",
          icon: Icons.edit_outlined,
          run: () => _openEditEquipment(eq),
        ),
        (
          label: "حذف المعدة",
          icon: Icons.delete_outline,
          run: () => _showDeleteConfirmationDialog(eq['id'], eq['name'] ?? ''),
        ),
      ],
      child: Card(
        color: const Color(
          0xFF111318,
        ), // تغميق لون الكارت الداخلي للتناسق الشجري البصري
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EquipmentHistoryScreen(
                      equipmentId: eq['id'],
                      equipmentName: eq['name'] ?? '',
                    ),
                  ),
                ),
                child: SafeImageAvatar(
                  radius: 24,
                  backgroundColor: Colors.grey.shade800,
                  image: (imageUrl != null && imageUrl.isNotEmpty)
                      ? CachedNetworkImageProvider(imageUrl)
                      : null,
                  placeholder: Icon(
                    _getIconForType(eq['type'] ?? 'other'),
                    color: Colors.grey,
                    size: 22,
                  ),
                ),
              ),
              title: Text(
                eq['name'] ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _getStatusColor(status).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: _getStatusColor(status),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          _translateKey(status),
                          style: TextStyle(
                            color: _getStatusColor(status),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isAvailable
                              ? 'متوفرة في المخزن'
                              : 'مع: ${eq['assignedToName'] ?? 'مجهول'}',
                          style: TextStyle(
                            color: isAvailable
                                ? Colors.greenAccent
                                : Colors.orangeAccent,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (isBattery) ...[
                    const SizedBox(height: 6),
                    Text(
                      'دورات الشحن: ${eq['totalChargeCycles'] ?? 0}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue, size: 20),
                    onPressed: () => _openEditEquipment(eq),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                    onPressed: () => _showDeleteConfirmationDialog(
                      eq['id'],
                      eq['name'] ?? '',
                    ),
                  ),
                ],
              ),
            ),

            // شريط العمليات السريعة الجديد للتحكم بالبطاريات والعهدة الإدارية بنقرة واحدة
            Container(
              color: Colors.black.withValues(
                alpha: 0.25,
              ), // ✅ حل احترافي باستخدام الشفافية المطلوبة بدقة
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isBattery)
                    TextButton.icon(
                      icon: const Icon(
                        Icons.bolt,
                        color: Colors.yellow,
                        size: 16,
                      ),
                      label: const Text(
                        'شحنة جديدة',
                        style: TextStyle(color: Colors.yellow, fontSize: 12),
                      ),
                      onPressed: () => EquipmentActionHelper.addChargeCycle(
                        context,
                        eq,
                        onRefreshNeeded,
                      ),
                    ),
                  const Spacer(),
                  if (isAvailable)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF9800),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      icon: const Icon(
                        Icons.outbox,
                        color: Colors.black,
                        size: 16,
                      ),
                      label: const Text(
                        'تسليم عهدة',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => EquipmentActionHelper.showCheckoutDialog(
                        context,
                        eq,
                        onRefreshNeeded,
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4CAF50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      icon: const Icon(
                        Icons.move_to_inbox,
                        color: Colors.white,
                        size: 16,
                      ),
                      label: const Text(
                        'استرجاع العهدة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => EquipmentActionHelper.handleReturn(
                        context,
                        eq,
                        onRefreshNeeded,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF111318);
    const cardColor = Color(0xFF1E2230);

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgColor,
        floatingActionButton: FloatingActionButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const EditEquipmentScreen()),
          ).then((_) => _onRefresh()),
          backgroundColor: const Color(0xFFFF9800),
          child: const Icon(Icons.add, color: Colors.black),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,

        body: RefreshIndicator(
          onRefresh: _onRefresh,
          child: FutureBuilder<List<dynamic>>(
            future: _equipmentFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'خطأ: ${snapshot.error}',
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }

              final equipmentList = snapshot.data ?? [];
              if (equipmentList.isEmpty) {
                return EmptyStateWidget(
                  message: l10n.noEquipmentAddedYet,
                  imagePath: 'assets/illustrations/no_data.svg',
                );
              }

              final Map<String, List<dynamic>> equipmentByType = {};
              for (var equipment in equipmentList) {
                final type = equipment['type'] as String? ?? 'other';
                if (equipmentByType[type] == null) equipmentByType[type] = [];
                equipmentByType[type]!.add(equipment);
              }
              final sortedTypes = equipmentByType.keys.toList()..sort();

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: sortedTypes.length,
                itemBuilder: (context, index) {
                  final type = sortedTypes[index];
                  final items = equipmentByType[type]!;

                  // ✅ تم تحويل الـ Container إلى Material لتلافي مشكلة حجب الـ Ink Splash
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Material(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: Theme(
                        data: Theme.of(
                          context,
                        ).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          initiallyExpanded: false,
                          collapsedIconColor: Colors.grey,
                          iconColor: const Color(0xFF8FA1B4),
                          title: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: const Color(
                                  0xFF3F51B5,
                                ).withValues(alpha: 0.2),
                                child: Icon(
                                  _getIconForType(type),
                                  color: const Color(0xFF5C6BC0),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${_translateKey(type)} (${items.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          children: items.map((item) {
                            // استدعاء وبدجت الكارت المطور الداخلي وتمرير تابع تحديث الـ Future الفوري تلقائياً
                            return _buildEquipmentTile(
                              item as Map<String, dynamic>,
                              _onRefresh,
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
