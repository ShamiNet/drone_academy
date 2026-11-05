import 'package:flutter/material.dart';

Future<String?> confirmBlockAction(
  BuildContext context, {
  required String name,
  required bool block,
  bool device = false,
}) {
  var reason = '';
  final action = block ? 'حظر' : 'فك حظر';
  final target = device ? 'الجهاز' : 'الحساب';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('$action $target'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('هل تريد $action $target المرتبط بـ «$name»؟'),
            if (device && block)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'سيمنع هذا الجهاز من دخول الأكاديمية بأي حساب، باستثناء حساب المالك الأساسي. لا يؤثر على التطبيق الآخر.',
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('block-reason'),
              onChanged: (value) => reason = value,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'السبب أو الملاحظة (اختياري)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm-block-action'),
          onPressed: () => Navigator.pop(dialogContext, reason.trim()),
          child: Text('تأكيد $action'),
        ),
      ],
    ),
  );
}
