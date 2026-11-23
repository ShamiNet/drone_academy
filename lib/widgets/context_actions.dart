import 'package:flutter/material.dart';

typedef ContextMenuEntry = ({String label, IconData icon, VoidCallback run});

Future<void> showContextActions(
  BuildContext context,
  Offset point,
  List<ContextMenuEntry> actions,
) async {
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;
  final local = overlay.globalToLocal(point);
  final selected = await showMenu<ContextMenuEntry>(
    context: context,
    position: RelativeRect.fromSize(local & Size.zero, overlay.size),
    items: [
      for (final action in actions)
        PopupMenuItem(
          value: action,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(action.icon, size: 18),
              const SizedBox(width: 10),
              Flexible(child: Text(action.label)),
            ],
          ),
        ),
    ],
  );
  if (context.mounted) selected?.run();
}

class ContextActionRegion extends StatelessWidget {
  const ContextActionRegion({
    super.key,
    required this.actions,
    required this.child,
  });

  final List<ContextMenuEntry> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onSecondaryTapUp: (details) =>
        showContextActions(context, details.globalPosition, actions),
    child: child,
  );
}
