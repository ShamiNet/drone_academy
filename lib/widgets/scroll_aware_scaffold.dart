import 'package:flutter/material.dart';

/// Shared page chrome: scrolling towards later content frees vertical space.
/// Keeps each page's Scaffold key, drawer, keyboard insets and bottom controls.
class ScrollAwareScaffold extends StatefulWidget {
  const ScrollAwareScaffold({super.key, required this.child});
  final Scaffold child;
  @override
  State<ScrollAwareScaffold> createState() => _ScrollAwareScaffoldState();
}

class _ScrollAwareScaffoldState extends State<ScrollAwareScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _visibility = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );
  double _travel = 0;
  bool _onScroll(ScrollNotification notice) {
    if (axisDirectionToAxis(notice.metrics.axisDirection) != Axis.vertical) {
      return false;
    }
    // Ignore bouncing overscroll and viewport changes caused by the animation.
    if (notice is ScrollUpdateNotification && notice.scrollDelta != null) {
      final delta = notice.scrollDelta!;
      final logicalDelta = notice.metrics.axisDirection == AxisDirection.up
          ? -delta
          : delta;
      if (logicalDelta == 0) return false;
      if (_travel.sign != logicalDelta.sign) _travel = 0;
      _travel += logicalDelta;
      if (_travel.abs() >= 12) {
        final show =
            _travel < 0 ||
            notice.metrics.pixels <= notice.metrics.minScrollExtent;
        _visibility.animateTo(show ? 1 : 0, curve: Curves.easeOutCubic);
        _travel = 0;
      }
    }
    return false; // Ancestor page chrome must receive nested list scrolling too.
  }

  @override
  void dispose() {
    _visibility.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final original = widget.child;
    if (original.appBar == null && original.floatingActionButton == null) {
      return original;
    }
    return AnimatedBuilder(
      animation: _visibility,
      builder: (context, _) {
        final fraction = MediaQuery.disableAnimationsOf(context)
            ? (_visibility.value > .5 ? 1.0 : 0.0)
            : _visibility.value;
        final bar = original.appBar;
        final barHeight = bar == null
            ? 0.0
            : AppBar.preferredHeightFor(context, bar.preferredSize);
        final expandedHeight =
            barHeight +
            (original.primary ? MediaQuery.paddingOf(context).top : 0.0);
        return Scaffold(
          key: original.key,
          appBar: bar == null
              ? null
              : PreferredSize(
                  preferredSize: Size.fromHeight(barHeight * fraction),
                  child: IgnorePointer(
                    ignoring: fraction < .95,
                    child: ExcludeSemantics(
                      excluding: fraction < .95,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.bottomCenter,
                          minHeight: expandedHeight,
                          maxHeight: expandedHeight,
                          child: bar,
                        ),
                      ),
                    ),
                  ),
                ),
          body: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: original.body ?? const SizedBox.shrink(),
          ),
          floatingActionButton: original.floatingActionButton == null
              ? null
              : IgnorePointer(
                  ignoring: fraction < .95,
                  child: ExcludeSemantics(
                    excluding: fraction < .95,
                    child: Opacity(
                      opacity: fraction,
                      child: Transform.translate(
                        offset: Offset(0, 90 * (1 - fraction)),
                        child: original.floatingActionButton,
                      ),
                    ),
                  ),
                ),
          floatingActionButtonLocation: original.floatingActionButtonLocation,
          floatingActionButtonAnimator: original.floatingActionButtonAnimator,
          persistentFooterButtons: original.persistentFooterButtons,
          persistentFooterAlignment: original.persistentFooterAlignment,
          persistentFooterDecoration: original.persistentFooterDecoration,
          drawer: original.drawer,
          onDrawerChanged: original.onDrawerChanged,
          endDrawer: original.endDrawer,
          onEndDrawerChanged: original.onEndDrawerChanged,
          bottomNavigationBar: original.bottomNavigationBar,
          bottomSheet: original.bottomSheet,
          backgroundColor: original.backgroundColor,
          resizeToAvoidBottomInset: original.resizeToAvoidBottomInset,
          primary: original.primary,
          drawerDragStartBehavior: original.drawerDragStartBehavior,
          extendBody: original.extendBody,
          drawerBarrierDismissible: original.drawerBarrierDismissible,
          extendBodyBehindAppBar: original.extendBodyBehindAppBar,
          drawerScrimColor: original.drawerScrimColor,
          bottomSheetScrimBuilder: original.bottomSheetScrimBuilder,
          drawerEdgeDragWidth: original.drawerEdgeDragWidth,
          drawerEnableOpenDragGesture: original.drawerEnableOpenDragGesture,
          endDrawerEnableOpenDragGesture:
              original.endDrawerEnableOpenDragGesture,
          restorationId: original.restorationId,
        );
      },
    );
  }
}
