import 'package:flutter/material.dart';

import 'package:ruhr_transit/core/widgets/scroll_move.dart';

/// A button over the bottom corner of a scrolling [child] that brings it
/// back to the top. It shows once the list is scrolled to its end, and
/// hides from TalkBack and taps while it is not shown.
///
/// The list needs [space] of padding below its last item, so the button
/// does not cover it.
class BackToTop extends StatefulWidget {
  const BackToTop({required this.tooltip, required this.child, super.key});

  /// Also what TalkBack reads.
  final String tooltip;
  final Widget child;

  /// Room the button needs below the list's last item.
  static const space = 80.0;

  @override
  State<BackToTop> createState() => _BackToTopState();
}

class _BackToTopState extends State<BackToTop> {
  ScrollPosition? _position;
  bool _shown = false;

  bool _onScroll(BuildContext? scrollable, ScrollMetrics metrics) {
    _position = switch (scrollable) {
      final context? => Scrollable.maybeOf(context)?.position,
      null => _position,
    };
    // At the end, give or take the button's own room.
    final shown =
        metrics.extentBefore > 1 && metrics.extentAfter < BackToTop.space;
    if (shown != _shown) setState(() => _shown = shown);
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => n.depth == 0 && _onScroll(n.context, n.metrics),
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) =>
              n.depth == 0 && _onScroll(n.context, n.metrics),
          child: widget.child,
        ),
      ),
      PositionedDirectional(
        end: 16,
        bottom: 16,
        child: SafeArea(
          child: AnimatedOpacity(
            opacity: _shown ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: ExcludeSemantics(
              excluding: !_shown,
              child: IgnorePointer(
                ignoring: !_shown,
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: widget.tooltip,
                  onPressed: () =>
                      _position?.glideTo(context, _position!.minScrollExtent),
                  child: const Icon(Icons.keyboard_double_arrow_up),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
