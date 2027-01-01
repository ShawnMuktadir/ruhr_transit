import 'package:flutter/material.dart';

import 'package:ruhr_transit/core/widgets/tram_icon.dart';

/// Picks up where the launch screen leaves off: the first frame shows the
/// same icon on the same background, in the same spot, so the switch from
/// the system's launch screen to the app can't be seen. Then the icon
/// shrinks and fades while the app fades in. Quicker, with no shrinking,
/// when animations are removed. Taps go through to the app at once.
///
/// Must match res/drawable/launch_background.xml, Android 12's splash
/// (res/values-v31/styles.xml) and ios/Runner/Base.lproj/LaunchScreen.storyboard.
class SplashHandoff extends StatefulWidget {
  const SplashHandoff({required this.child, super.key});

  final Widget child;

  /// The launch screen's background, as res/values(-night)/app_colors.xml
  /// and the LaunchBackground colour on iPhone.
  static const lightBackground = Color(0xFFF9F9FF);
  static const darkBackground = Color(0xFF111318);

  /// The icon's tile colour (ic_launcher_background) and size: a 160 dp
  /// circle, with the icon's 108 units drawn at 240 dp.
  static const tileColor = Color(0xFF1565C0);
  static const tileSize = 160.0;
  static const _unit = 240 / 108;

  /// The layer over the app while the hand-off runs.
  @visibleForTesting
  static const overlayKey = ValueKey('splash-handoff');

  @override
  State<SplashHandoff> createState() => _SplashHandoffState();
}

class _SplashHandoffState extends State<SplashHandoff>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _done = true);
    });
  var _done = false;
  var _started = false;
  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _still = MediaQuery.disableAnimationsOf(context);
    _controller
      ..duration = Duration(milliseconds: _still ? 150 : 500)
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    // The launch screen follows the phone's setting, not the app's theme.
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final background = CurvedAnimation(
      parent: _controller,
      curve: Interval(_still ? 0 : 0.25, 1, curve: Curves.easeOut),
    );
    final icon = CurvedAnimation(
      parent: _controller,
      curve: Interval(0, _still ? 1 : 0.7, curve: Curves.easeInCubic),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          key: SplashHandoff.overlayKey,
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => ColoredBox(
                color:
                    (dark
                            ? SplashHandoff.darkBackground
                            : SplashHandoff.lightBackground)
                        .withValues(alpha: 1 - background.value),
                child: Center(
                  child: Opacity(
                    opacity: 1 - icon.value,
                    child: Transform.scale(
                      scale: _still ? 1 : 1 - 0.35 * icon.value,
                      child: const CustomPaint(
                        size: Size.square(240),
                        painter: _LaunchIconPainter(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The launch screen's icon: the white tram on its round tile, drawn in a
/// 240 x 240 box like the icon's 108 units on Android 12's splash.
class _LaunchIconPainter extends CustomPainter {
  const _LaunchIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    canvas
      ..drawCircle(
        centre,
        SplashHandoff.tileSize / 2,
        Paint()..color = SplashHandoff.tileColor,
      )
      ..translate(centre.dx, centre.dy)
      ..scale(SplashHandoff._unit)
      // The icon's centre is (54, 54); the launcher foreground moves the
      // tram down by 4 units.
      ..translate(-54, -54 + 4)
      ..drawPath(TramIcon.path, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_LaunchIconPainter oldDelegate) => false;
}
