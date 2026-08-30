// lib/utils/equipment_action_helper.dart

import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drone_academy/models/offline_request.dart';
import 'package:drone_academy/services/isar_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';

class EquipmentActionHelper {
  static final ApiService _apiService = ApiService();

  // دالة مساعدة لفحص الإنترنت
  static Future<bool> _hasInternet() async {
    final results = await Connectivity().checkConnectivity();
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }

  /// 1. نافذة تسليم العهدة (Check-out) مع دعم العمل بدون اتصال
  static Future<void> showCheckoutDialog(
    BuildContext context,
    Map<String, dynamic> equipment,
    VoidCallback onSuccess,
  ) async {
    String? selectedUserId;
    String? selectedUserName;
    bool isSubmitting = false;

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
                Icon(Icons.assignment_ind, color: Colors.orange),
                SizedBox(width: 10),
                Text(
                  'تسليم عهدة',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المعدة: ${equipment['name']}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                FutureBuilder<List<dynamic>>(
                  future: _apiService.getUsers(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.orange),
                      );
                    }
                    final users = snapshot.data ?? [];
                    if (users.isEmpty) {
                      return const Text(
                        'لا يوجد مستخدمين متاحين في الكاش',
                        style: TextStyle(color: Colors.red),
                      );
                    }

                    return DropdownButtonFormField<String>(
                      dropdownColor: const Color(0xFF1E2230),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'اختر المستلم',
                        labelStyle: const TextStyle(color: Colors.grey),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      items: users.map((u) {
                        return DropdownMenuItem<String>(
                          value: (u['uid'] ?? u['id']).toString(),
                          child: Text(
                            (u['displayName'] ?? u['email'] ?? 'مجهول')
                                .toString(),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setDialogState(() {
                          selectedUserId = val;
                          selectedUserName = users.firstWhere(
                            (u) => (u['uid'] ?? u['id']).toString() == val,
                          )['displayName'];
                        });
                      },
                    );
                  },
                ),
              ],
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
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: isSubmitting || selectedUserId == null
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);

                        final checkoutData = {
                          'status': 'inUse',
                          'assignedToUid': selectedUserId,
                          'assignedToName': selectedUserName,
                        };

                        bool online = await _hasInternet();
                        if (online) {
                          // إرسال فوري للسيرفر لوجود اتصال نشط
                          final updated = await _apiService.updateEquipment(
                            equipment['id'],
                            checkoutData,
                          );
                          if (updated) {
                            await _apiService.addEquipmentLog({
                              'equipmentId': equipment['id'],
                              'equipmentName': equipment['name'],
                              'userId': selectedUserId,
                              'userName': selectedUserName,
                              'action': 'checkout',
                              'checkOutTime': DateTime.now().toIso8601String(),
                              'status': 'inUse',
                            });
                          }
                        } else {
                          // حفظ تكتيكي في قاعدة البيانات المحلية Isar في حال انقطاع التغطية
                          final request = OfflineRequest()
                            ..endpoint = '/equipment/${equipment['id']}'
                            ..jsonData = jsonEncode(checkoutData)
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
                                ? 'تم تسليم العهدة لـ $selectedUserName بنجاح'
                                : 'تم حفظ عهدة $selectedUserName محلياً (سيتم الرفع عند توفر التغطية) 💾',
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
                        'تأكيد التسليم',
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

  /// 2. استرجاع العهدة (Check-in) مع دعم العمل بدون اتصال
  static Future<void> handleReturn(
    BuildContext context,
    Map<String, dynamic> equipment,
    VoidCallback onSuccess,
  ) async {
    final returnData = {
      'status': 'available',
      'assignedToUid': null,
      'assignedToName': null,
    };

    bool online = await _hasInternet();
    if (online) {
      final updated = await _apiService.updateEquipment(
        equipment['id'],
        returnData,
      );
      if (updated) {
        await _apiService.addEquipmentLog({
          'equipmentId': equipment['id'],
          'equipmentName': equipment['name'],
          'action': 'checkin',
          'checkInTime': DateTime.now().toIso8601String(),
          'status': 'returned',
        });
      }
    } else {
      final request = OfflineRequest()
        ..endpoint = '/equipment/${equipment['id']}'
        ..jsonData = jsonEncode(returnData)
        ..createdAt = DateTime.now();

      await IsarService().isar.writeTxn(() async {
        await IsarService().isar.offlineRequests.put(request);
      });
    }

    onSuccess();
    if (context.mounted) {
      AppNotifications.showSuccess(
        context,
        online
            ? 'تم استرجاع المعدة للمخزن بنجاح'
            : 'تم تسجيل الإرجاع محلياً وجاري جدولة الرفع بالخلفية 💾',
      );
    }
  }

  /// 3. زر التحديث السريع لدورات شحن البطارية مع دعم العمل بدون اتصال
  static Future<void> addChargeCycle(
    BuildContext context,
    Map<String, dynamic> equipment,
    VoidCallback onSuccess,
  ) async {
    int currentCycles =
        int.tryParse(equipment['totalChargeCycles']?.toString() ?? '0') ?? 0;
    final cycleData = {'totalChargeCycles': currentCycles + 1};

    bool online = await _hasInternet();
    if (online) {
      await _apiService.updateEquipment(equipment['id'], cycleData);
    } else {
      final request = OfflineRequest()
        ..endpoint = '/equipment/${equipment['id']}'
        ..jsonData = jsonEncode(cycleData)
        ..createdAt = DateTime.now();

      await IsarService().isar.writeTxn(() async {
        await IsarService().isar.offlineRequests.put(request);
      });
    }

    onSuccess();
    if (context.mounted) {
      AppNotifications.showSuccess(
        context,
        online
            ? 'تمت إضافة دورة شحن جديدة للبطارية 🔋'
            : 'تمت إضافة دورة الشحن محلياً بنجاح 🔋💾',
      );
    }
  }
}
