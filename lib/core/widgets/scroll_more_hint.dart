import 'package:flutter/material.dart';

/// An arrow that shows there is more below, inside a scrolling list: it
/// fades out once the list is scrolled to its end, and a tap scrolls there.
/// Keeps its place while hidden, so the row it sits in does not jump.
class ScrollMoreHint extends StatefulWidget {
  const ScrollMoreHint({required this.tooltip, super.key});

  /// Also what TalkBack reads.
  final String tooltip;

  @override
  State<ScrollMoreHint> createState() => _ScrollMoreHintState();
}

class _ScrollMoreHintState extends State<ScrollMoreHint> {
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _position)) return;
    _position?.removeListener(_onScroll);
    _position = position?..addListener(_onScroll);
    // The list's length is only known after it is laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (mounted) setState(() {});
  }

  bool get _more {
    final position = _position;
    return position != null &&
        position.hasContentDimensions &&
        position.extentAfter > 1;
  }

  void _scrollToEnd() {
    final position = _position;
    if (position == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(position.maxScrollExtent);
    } else {
      position.animateTo(
        position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final more = _more;
    return AnimatedOpacity(
      opacity: more ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: ExcludeSemantics(
        excluding: !more,
        child: IgnorePointer(
          ignoring: !more,
          child: IconButton(
            icon: const Icon(Icons.keyboard_double_arrow_down),
            tooltip: widget.tooltip,
            onPressed: _scrollToEnd,
          ),
        ),
      ),
    );
  }
}
