import 'package:flutter/material.dart';

class ChatSwipeReply extends StatelessWidget {
  const ChatSwipeReply({
    super.key,
    required this.messageId,
    required this.onReply,
    required this.child,
  });
  final String messageId;
  final VoidCallback onReply;
  final Widget child;
  @override
  Widget build(BuildContext context) => Dismissible(
    key: ValueKey(messageId),
    direction: DismissDirection.horizontal,
    background: const Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Icon(Icons.reply, color: Colors.tealAccent),
      ),
    ),
    secondaryBackground: const Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Icon(Icons.reply, color: Colors.tealAccent),
      ),
    ),
    confirmDismiss: (_) async {
      onReply();
      return false;
    },
    child: child,
  );
}
