import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/context_actions.dart';
// lib/screens/manage_inventory_screen.dart

import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/edit_inventory_item_screen.dart';
import 'package:drone_academy/screens/inventory_history_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:drone_academy/widgets/empty_state_widget.dart';
import 'package:drone_academy/utils/inventory_action_helper.dart'; // استيراد الـ الـ Helper الجديد
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class ManageInventoryScreen extends StatefulWidget {
  const ManageInventoryScreen({super.key});

  @override
  State<ManageInventoryScreen> createState() => _ManageInventoryScreenState();
}

class _ManageInventoryScreenState extends State<ManageInventoryScreen> {
  final ApiService _apiService = ApiService();
  AppLocalizations get l10n => AppLocalizations.of(context)!;
  final String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final String currentUserName =
      FirebaseAuth.instance.currentUser?.displayName ?? 'Unknown';

  late Future<List<dynamic>> _inventoryFuture;

  @override
  void initState() {
    super.initState();
    _inventoryFuture = _apiService.getInventory();
  }

  Future<void> _refreshInventory() async {
    setState(() {
      _inventoryFuture = _apiService.getInventory(forceRefresh: true);
    });
  }

  // دالة ميكانيكية ديناميكية لتحديد لون التنبيه بناءً على النسبة المتاحة للمخزون
  Color _getStockAlertColor(double percent) {
    if (percent <= 0.20) {
      return const Color(0xFFEF4444); // أحمر صارخ: مخزون حرج (أقل من 20%)
    } else if (percent <= 0.50) {
      return const Color(0xFFFF9800); // برتقالي: مخزون متوسط
    } else {
      return const Color(0xFF4CAF50); // أخضر: مستقر وآمن
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF111318);

    return DefaultTabController(
      length: 2,
      child: ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: bgColor,
          appBar: AppBar(
            backgroundColor: bgColor,
            elevation: 0,
            toolbarHeight: 0,
            bottom: TabBar(
              indicatorColor: const Color(0xFF8FA1B4),
              labelColor: const Color(0xFF8FA1B4),
              unselectedLabelColor: Colors.grey,
              tabs: [
                Tab(text: l10n.inventoryList, icon: const Icon(Icons.list_alt)),
                Tab(text: l10n.operations, icon: const Icon(Icons.sync_alt)),
              ],
            ),
          ),
          body: TabBarView(
            children: [_buildInventoryListTab(), _buildOperationsTab()],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const EditInventoryItemScreen(),
              ),
            ).then((_) => _refreshInventory()),
            backgroundColor: const Color(0xFFFF9800),
            child: const Icon(Icons.add, color: Colors.black),
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
        ),
      ),
    );
  }

  Widget _buildInventoryListTab() {
    return RefreshIndicator(
      onRefresh: _refreshInventory,
      child: FutureBuilder<List<dynamic>>(
        future: _inventoryFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('خطأ: ${snapshot.error}'));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) return _buildEmptyState();

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final int available = item['availableQuantity'] ?? 0;
              final int total = item['totalQuantity'] ?? 1;
              final double percent = (total > 0) ? (available / total) : 0.0;
              final Color alertColor = _getStockAlertColor(percent);

              return ContextActionRegion(
                actions: [
                  (
                    label: 'سجل الصنف',
                    icon: Icons.history,
                    run: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InventoryHistoryScreen(
                          itemId: item['id'],
                          itemName: item['name'],
                        ),
                      ),
                    ),
                  ),
                  (
                    label: 'تعديل الصنف',
                    icon: Icons.edit_outlined,
                    run: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => EditInventoryItemScreen(item: item),
                      ),
                    ).then((_) => _refreshInventory()),
                  ),
                  (
                    label: 'حذف الصنف',
                    icon: Icons.delete_outline,
                    run: () => _showDeleteDialog(item['id'], item['name']),
                  ),
                ],
                child: Card(
                  color: const Color(0xFF1E2230),
                  margin: const EdgeInsets.only(bottom: 12),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: alertColor.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.inventory_2,
                            color: alertColor,
                            size: 24,
                          ),
                        ),
                        title: Text(
                          item['name'] ?? '',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.right,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              'الكمية المتاحة: $available / $total',
                              style: TextStyle(
                                color: alertColor,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.right,
                            ),
                            if (percent <= 0.20)
                              const Text(
                                '⚠️ تنبيه: المخزون منخفض جداً! يرجى إعادة الطلب',
                                style: TextStyle(
                                  color: Color(0xFFEF4444),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.right,
                              ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => InventoryHistoryScreen(
                              itemId: item['id'],
                              itemName: item['name'],
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.edit,
                                color: Colors.blue,
                                size: 20,
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      EditInventoryItemScreen(item: item),
                                ),
                              ).then((_) => _refreshInventory()),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: Colors.red,
                                size: 20,
                              ),
                              onPressed: () =>
                                  _showDeleteDialog(item['id'], item['name']),
                            ),
                          ],
                        ),
                      ),
                      // شريط مؤشر استهلاك المخزون الملون التكتيكي
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: percent,
                            minHeight: 5,
                            backgroundColor: Colors.black26,
                            color: alertColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildOperationsTab() {
    return RefreshIndicator(
      onRefresh: _refreshInventory,
      child: FutureBuilder<List<dynamic>>(
        future: _inventoryFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('خطأ: ${snapshot.error}'));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) return _buildEmptyState();

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final int available = item['availableQuantity'] ?? 0;
              final int total = item['totalQuantity'] ?? 1;
              final double percent = (total > 0) ? (available / total) : 0.0;
              final Color alertColor = _getStockAlertColor(percent);

              return Card(
                color: const Color(0xFF1E2230),
                margin: const EdgeInsets.only(bottom: 16),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF2C3246).withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              _buildOperationButton(
                                l10n.checkIn,
                                () => _showCheckInDialog(item),
                                isPrimary: false,
                              ),
                              const SizedBox(width: 6),
                              _buildOperationButton(
                                l10n.checkOut,
                                () => _showCheckoutDialog(item),
                                isPrimary: true,
                              ),
                              const SizedBox(width: 6),
                              // إضافة زر الصرف الفوري الجديد المتوافق مع معايير الـ Helper
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(
                                    0xFFEF4444,
                                  ).withValues(alpha: 0.15),
                                  foregroundColor: const Color(0xFFEF4444),
                                  side: const BorderSide(
                                    color: Color(0xFFEF4444),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  minimumSize: const Size(0, 36),
                                  elevation: 0,
                                ),
                                onPressed: () =>
                                    InventoryActionHelper.showConsumeDialog(
                                      context,
                                      item,
                                      _refreshInventory,
                                    ),
                                child: const Text(
                                  'صرف استهلاك',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                item['name'] ?? '',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'متاح: $available / $total',
                                style: TextStyle(
                                  color: alertColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: percent,
                          minHeight: 6,
                          backgroundColor: Colors.black26,
                          valueColor: AlwaysStoppedAnimation<Color>(alertColor),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return EmptyStateWidget(
      message: l10n.noInventoryItems,
      imagePath: 'assets/illustrations/no_data.svg',
    );
  }

  Widget _buildOperationButton(
    String label,
    VoidCallback onPressed, {
    required bool isPrimary,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: isPrimary
            ? const Color(0xFF8FA1B4)
            : Colors.transparent,
        foregroundColor: isPrimary ? Colors.black : const Color(0xFF8FA1B4),
        side: isPrimary ? null : const BorderSide(color: Color(0xFF8FA1B4)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        minimumSize: const Size(0, 36),
        elevation: 0,
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Future<void> _showCheckoutDialog(Map<String, dynamic> item) async {
    final qtyController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          'استعارة: ${item['name']}',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: qtyController,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: l10n.quantityToCheckout,
            labelStyle: const TextStyle(color: Colors.grey),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.grey),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () async {
              int qty = int.tryParse(qtyController.text) ?? 0;
              if (qty > 0 && qty <= (item['availableQuantity'] ?? 0)) {
                await _updateInventory(item, qty, 0, 'checkout');
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  showCustomSnackBar(
                    context,
                    l10n.checkoutSuccess,
                    isError: false,
                  );
                }
              } else {
                showCustomSnackBar(context, 'الكمية غير صالحة');
              }
            },
            child: Text(l10n.checkOut),
          ),
        ],
      ),
    );
  }

  Future<void> _showCheckInDialog(Map<String, dynamic> item) async {
    final returnController = TextEditingController();
    final lostController = TextEditingController(text: '0');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          'إرجاع: ${item['name']}',
          style: const TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: returnController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: l10n.quantityToReturn,
                labelStyle: const TextStyle(color: Colors.grey),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.grey),
                ),
              ),
            ),
            TextField(
              controller: lostController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: l10n.quantityLost,
                labelStyle: const TextStyle(color: Colors.grey),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.grey),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () async {
              int ret = int.tryParse(returnController.text) ?? 0;
              int lost = int.tryParse(lostController.text) ?? 0;
              await _updateInventory(item, -ret, lost, 'checkin');
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                showCustomSnackBar(context, l10n.returnSuccess, isError: false);
              }
            },
            child: Text(l10n.checkIn),
          ),
        ],
      ),
    );
  }

  Future<void> _updateInventory(
    Map<String, dynamic> item,
    int checkoutQty,
    int lostQty,
    String actionType,
  ) async {
    final int newAvailable =
        (item['availableQuantity'] ?? 0) - checkoutQty - lostQty;
    final int newTotal = (item['totalQuantity'] ?? 0) - lostQty;

    await _apiService.updateInventoryItem(item['id'], {
      'name': item['name'],
      'availableQuantity': newAvailable,
      'totalQuantity': newTotal,
    });

    await _apiService.addInventoryLog({
      'itemId': item['id'],
      'itemName': item['name'],
      'userId': currentUserId,
      'userName': currentUserName,
      'action': actionType,
      'date': DateTime.now().toIso8601String(),
      'quantityCheckedOut': checkoutQty > 0 ? checkoutQty : 0,
      'quantityReturned': checkoutQty < 0 ? -checkoutQty : 0,
      'quantityLost': lostQty,
    });

    _refreshInventory(); // تحديث فوري للقائمة
  }

  void _showDeleteDialog(String itemId, String itemName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          l10n.confirmDeletion,
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          '${l10n.areYouSureDelete} $itemName?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () async {
              await _apiService.deleteInventoryItem(itemId);
              if (ctx.mounted) Navigator.pop(ctx);
              if (!mounted) return;
              _refreshInventory();
            },
            child: Text(l10n.delete, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
