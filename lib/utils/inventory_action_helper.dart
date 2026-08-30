// lib/utils/inventory_action_helper.dart

import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drone_academy/models/offline_request.dart';
import 'package:drone_academy/services/isar_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class InventoryActionHelper {
  static final ApiService _apiService = ApiService();

  static Future<bool> _hasInternet() async {
    final results = await Connectivity().checkConnectivity();
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }

  /// نافذة منبثقة تفاعلية لصرف مواد من المخزون مع دعم كامل للعمل بدون اتصال
  static Future<void> showConsumeDialog(
    BuildContext context,
    Map<String, dynamic> item,
    VoidCallback onSuccess,
  ) async {
    final TextEditingController quantityController = TextEditingController(
      text: '1',
    );
    final TextEditingController noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;

    int availableQty =
        int.tryParse(item['availableQuantity']?.toString() ?? '0') ?? 0;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E2230),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.remove_shopping_cart, color: Colors.orange),
                SizedBox(width: 10),
                Text(
                  'صرف قطع غيار / مواد',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              ],
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'القطعة: ${item['name']}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'المتاح حالياً: $availableQty قطعة',
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: quantityController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'الكمية المراد صرفها',
                      labelStyle: const TextStyle(color: Colors.grey),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) return 'مطلوب';
                      final qty = int.tryParse(val) ?? 0;
                      if (qty <= 0) return 'يجب أن تكون الكمية أكبر من صفر';
                      if (qty > availableQty) {
                        return 'الكمية تتجاوز المتاح في المخزن';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: noteController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'سبب الصرف / الملاحظات',
                      labelStyle: const TextStyle(color: Colors.grey),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() => isSubmitting = true);

                        final int qtyToConsume = int.parse(
                          quantityController.text,
                        );
                        final int newAvailable = availableQty - qtyToConsume;

                        final inventoryUpdate = {
                          'name': item['name'],
                          'totalQuantity': item['totalQuantity'],
                          'availableQuantity': newAvailable,
                        };

                        bool online = await _hasInternet();
                        if (online) {
                          final updated = await _apiService.updateInventoryItem(
                            item['id'],
                            inventoryUpdate,
                          );
                          if (updated) {
                            await _apiService.addInventoryLog({
                              'itemId': item['id'],
                              'itemName': item['name'],
                              'action': 'consume',
                              'quantity': qtyToConsume,
                              'notes': noteController.text.trim().isEmpty
                                  ? 'صرف رقمي دوري للصيانة'
                                  : noteController.text.trim(),
                              'date': DateTime.now().toIso8601String(),
                            });
                          }
                        } else {
                          final request = OfflineRequest()
                            ..endpoint = '/inventory/${item['id']}'
                            ..jsonData = jsonEncode(inventoryUpdate)
                            ..createdAt = DateTime.now();

                          await IsarService().isar.writeTxn(() async {
                            await IsarService().isar.offlineRequests.put(
                              request,
                            );
                          });
                        }

                        if (context.mounted) {
                          Navigator.pop(ctx);
                          onSuccess();
                          AppNotifications.showSuccess(
                            context,
                            online
                                ? 'تم صرف $qtyToConsume قطعة بنجاح'
                                : 'تم حفظ حركة الصرف محلياً وجاري جدولة المزامنة التلقائية 💾',
                          );
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.black,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'تأكيد الصرف',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
