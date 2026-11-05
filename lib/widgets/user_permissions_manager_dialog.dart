import '../utils/admin_access.dart';
// lib/widgets/user_permissions_manager_dialog.dart
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:drone_academy/utils/app_permissions.dart';

class UserPermissionsManagerDialog extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback? onSaved;

  const UserPermissionsManagerDialog({
    super.key,
    required this.user,
    this.onSaved,
  });

  static void show(
    BuildContext context,
    Map<String, dynamic> user, {
    VoidCallback? onSaved,
  }) {
    if (!AdminAccess.isOwner(ApiService.currentUser)) {
      AppNotifications.showError(context, 'إدارة الصلاحيات متاحة للمالك فقط.');
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) =>
          UserPermissionsManagerDialog(user: user, onSaved: onSaved),
    );
  }

  @override
  State<UserPermissionsManagerDialog> createState() =>
      _UserPermissionsManagerDialogState();
}

class _UserPermissionsManagerDialogState
    extends State<UserPermissionsManagerDialog> {
  late Map<String, bool> _currentPermissions;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _currentPermissions = {};
    final rawPerms = widget.user['permissions'] as Map<String, dynamic>? ?? {};
    debugPrint('[UserPermissions] Received permissions: $rawPerms');

    for (var item in AppPermissions.allPermissions) {
      _currentPermissions[item.key] =
          rawPerms[item.key] == true || widget.user[item.key] == true;
    }
    debugPrint(
      '[UserPermissions] Initialized permissions: $_currentPermissions',
    );
  }

  void _toggleAll(bool value) {
    setState(() {
      for (var key in _currentPermissions.keys) {
        _currentPermissions[key] = value;
      }
    });
  }

  Future<void> _savePermissions() async {
    setState(() => _isSaving = true);
    final uid = (widget.user['uid'] ?? widget.user['id']).toString();

    if (uid.isEmpty) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppNotifications.showError(
          context,
          'تعذر تحديد المستخدم لحفظ الصلاحيات',
        );
      }
      return;
    }

    try {
      await AdminAccess.verify(ownerOnly: true);
      final permissionsMap = Map<String, dynamic>.from(_currentPermissions);
      final payload = <String, dynamic>{
        'uid': uid,
        'permissions': permissionsMap,
        ...permissionsMap,
      };

      debugPrint(
        '[UserPermissions] Submitting permission changes: $permissionsMap',
      );
      final success = await ApiService().updateUser(payload);
      debugPrint('[UserPermissions] Permission update succeeded: $success');
      if (!mounted) return;

      if (success) {
        widget.user['permissions'] = permissionsMap;
        for (final entry in permissionsMap.entries) {
          widget.user[entry.key] = entry.value;
        }

        if (widget.onSaved != null) {
          widget.onSaved!();
        }

        Navigator.pop(context);
        AppNotifications.showSuccess(
          context,
          'تم تحديث صلاحيات ${widget.user['displayName'] ?? ''} بنجاح',
        );
      } else {
        AppNotifications.showError(
          context,
          'فشل حفظ الصلاحيات: تحديث المستخدم لم ينجح',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppNotifications.showError(context, 'فشل حفظ الصلاحيات: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // تجميع الصلاحيات حسب التصنيف
    final categories = <String, List<AppPermissionItem>>{};
    for (var p in AppPermissions.allPermissions) {
      categories.putIfAbsent(p.category, () => []).add(p);
    }

    return AlertDialog(
      backgroundColor: const Color(0xFF1E2230),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.admin_panel_settings_rounded, color: Colors.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'صلاحيات: ${widget.user['displayName'] ?? 'مستخدم'}',
              style: const TextStyle(color: Colors.white, fontSize: 16),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          children: [
            // أزرار التحكم السريع
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () => _toggleAll(true),
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('تفعيل الكل'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.greenAccent,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _toggleAll(false),
                  icon: const Icon(Icons.remove_done_rounded, size: 16),
                  label: const Text('تعطيل الكل'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                  ),
                ),
              ],
            ),
            const Divider(color: Colors.white12),

            // قائمة الصلاحيات المصنفة
            Expanded(
              child: ListView(
                children: categories.entries.map((entry) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Text(
                          entry.key,
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      ...entry.value.map((item) {
                        final isEnabled =
                            _currentPermissions[item.key] ?? false;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isEnabled
                                  ? Colors.orange.withValues(alpha: 0.3)
                                  : Colors.transparent,
                            ),
                          ),
                          child: SwitchListTile(
                            dense: true,
                            secondary: Icon(
                              item.icon,
                              color: isEnabled ? Colors.orange : Colors.white38,
                              size: 20,
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                color: isEnabled
                                    ? Colors.white
                                    : Colors.white54,
                                fontSize: 13,
                                fontWeight: isEnabled
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            activeThumbColor: Colors.orange,
                            value: isEnabled,
                            onChanged: (val) {
                              setState(() {
                                _currentPermissions[item.key] = val;
                              });
                            },
                          ),
                        );
                      }),
                      const SizedBox(height: 10),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.black,
          ),
          onPressed: _isSaving ? null : _savePermissions,
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black,
                  ),
                )
              : const Icon(Icons.save_rounded, size: 18),
          label: const Text(
            'حفظ التعديلات',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
