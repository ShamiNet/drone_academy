import 'package:flutter/material.dart';

class ChatTextDialog extends StatefulWidget {
  const ChatTextDialog({
    super.key,
    required this.title,
    this.initialValue = '',
    this.helper,
    this.maxLength = 4000,
  });
  final String title, initialValue;
  final String? helper;
  final int maxLength;
  @override
  State<ChatTextDialog> createState() => _ChatTextDialogState();
}

class _ChatTextDialogState extends State<ChatTextDialog> {
  late final _input = TextEditingController(text: widget.initialValue);
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _input,
      maxLength: widget.maxLength,
      minLines: 1,
      maxLines: 6,
      decoration: InputDecoration(helperText: widget.helper),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _input.text.trim()),
        child: const Text('حفظ'),
      ),
    ],
  );
}
