// lib/widgets/permission_gate.dart
import 'package:flutter/material.dart';
import 'package:drone_academy/utils/app_permissions.dart';

class PermissionGate extends StatelessWidget {
  final String permissionKey; // اسم الصلاحية المطلوب فحصها
  final Widget child; // العنصر أو الزر المراد إظهاره
  final Widget?
  fallback; // بديل في حال عدم وجود الصلاحية (افتراضياً مساحة فارغة مخفية)

  const PermissionGate({
    super.key,
    required this.permissionKey,
    required this.child,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    // إذا كان المستخدم يملك الصلاحية (أو كان المالك Owner) يتم إظهار العنصر
    if (AppPermissions.has(permissionKey)) {
      return child;
    }
    // إذا لم يكن يملكها، يُخفى تماماً من الشاشة دون ترك أي فراغ
    return fallback ?? const SizedBox.shrink();
  }
}
