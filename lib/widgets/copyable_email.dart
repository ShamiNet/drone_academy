import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CopyableEmail extends StatelessWidget {
  const CopyableEmail(this.email, {super.key, this.style});
  final String email;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'انقر لنسخ البريد الإلكتروني',
    child: InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: email.trim().isEmpty
          ? null
          : () async {
              try {
                await Clipboard.setData(ClipboardData(text: email.trim()));
                if (context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(
                      content: Text('تم نسخ البريد الإلكتروني'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(content: Text('تعذّر النسخ. أعد المحاولة.')),
                  );
                }
              }
            },
      child: Text(
        email,
        style: style,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
