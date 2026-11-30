import 'package:flutter/widgets.dart';

/// Calls [onShownAgain] when [child] comes back into view: the app returns
/// from the background while it is shown, or its tab or page is shown
/// again after another covered it ([TickerMode]).
///
/// For data that should be loaded again when the user comes back to it,
/// such as a departure board or trip results left open.
class WhenShownAgain extends StatefulWidget {
  const WhenShownAgain({
    required this.onShownAgain,
    required this.child,
    super.key,
  });

  final VoidCallback onShownAgain;
  final Widget child;

  @override
  State<WhenShownAgain> createState() => _WhenShownAgainState();
}

class _WhenShownAgainState extends State<WhenShownAgain> {
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_visible) widget.onShownAgain();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) widget.onShownAgain();
    _visible = visible;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
