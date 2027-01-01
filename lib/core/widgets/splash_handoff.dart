import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:ruhr_transit/core/widgets/tram_icon.dart';

/// Picks up where the launch screen leaves off: the first frame shows the
/// same icon on the same background, in the same spot, so the switch from
/// the system's launch screen to the app can't be seen. Then a ring draws
/// round the icon, the icon pops with a shine, and it shrinks and fades
/// while the app fades in (1.5 s, starting with a short still moment while
/// the system takes its launch screen away). Just a quick fade when
/// animations are removed, or when the app opens for a page ([quick], e.g.
/// from a notification). Taps go through to the app at once.
///
/// Always light, like the launch screens: they show before the app runs,
/// so they can't know the theme chosen in the app.
///
/// Must match res/drawable/launch_background.xml, Android 12's splash
/// (res/values-v31/styles.xml) and ios/Runner/Base.lproj/LaunchScreen.storyboard.
class SplashHandoff extends StatefulWidget {
  const SplashHandoff({required this.child, this.quick = false, super.key});

  final Widget child;

  /// Just a quick fade, for when the app opens for a page (a notification
  /// or the home-screen widget) and should show it at once.
  final bool quick;

  /// The launch screen's background, as res/values/app_colors.xml and the
  /// LaunchBackground colour on iPhone.
  static const background = Color(0xFFF9F9FF);

  /// The icon's tile colour (ic_launcher_background) and size: a 160 dp
  /// circle, with the icon's 108 units drawn at 240 dp.
  static const tileColor = Color(0xFF1565C0);
  static const tileSize = 160.0;
  static const _unit = 240 / 108;

  /// The layer over the app while the hand-off runs.
  @visibleForTesting
  static const overlayKey = ValueKey('splash-handoff');

  /// Completes when the hand-off below [context] has finished, at once
  /// when there is none. Sheets and notices shown at start wait for it, so
  /// they aren't opened unseen under the splash.
  static Future<void> finished(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_SplashScope>()?.finished ??
      Future.value();

  @override
  State<SplashHandoff> createState() => _SplashHandoffState();
}

class _SplashScope extends InheritedWidget {
  const _SplashScope({required this.finished, required super.child});

  final Future<void> finished;

  @override
  bool updateShouldNotify(_SplashScope oldWidget) => false;
}

class _SplashHandoffState extends State<SplashHandoff>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      setState(() => _done = true);
      _finished.complete();
    });
  final _finished = Completer<void>();
  var _done = false;
  var _started = false;
  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _still = widget.quick || MediaQuery.disableAnimationsOf(context);
    _controller.duration = Duration(milliseconds: _still ? 150 : 1500);
    // Start once the first frame is on screen: the app's first frames are
    // slow, and the ring would be drawn while they are still being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SplashScope(finished: _finished.future, child: _build());

  Widget _build() {
    if (_done) return widget.child;
    // A still moment first (0.2 s of 1.5 s), then the icon's part.
    final lead = _still ? 0.0 : 0.2 / 1.5;
    double after(double v) => lead + v * (1 - lead);
    final background = CurvedAnimation(
      parent: _controller,
      curve: Interval(_still ? 0 : after(0.75), 1, curve: Curves.easeOut),
    );
    final icon = CurvedAnimation(
      parent: _controller,
      curve: Interval(_still ? 0 : after(0.62), 1, curve: Curves.easeInCubic),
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
                color: SplashHandoff.background.withValues(
                  alpha: 1 - background.value,
                ),
                child: Center(
                  child: Opacity(
                    opacity: 1 - icon.value,
                    child: Transform.scale(
                      scale: _still ? 1 : 1 - 0.35 * icon.value,
                      child: CustomPaint(
                        size: const Size.square(240),
                        painter: _LaunchIconPainter(
                          _still
                              ? 0
                              : ((_controller.value - lead) / (1 - lead)).clamp(
                                  0.0,
                                  1.0,
                                ),
                        ),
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
/// 240 x 240 box like the icon's 108 units on Android 12's splash. At
/// [t] 0 it is exactly the launch screen; then a ring draws round it (to
/// 0.45) and the tile pops with a shine (0.4 to 0.65).
class _LaunchIconPainter extends CustomPainter {
  const _LaunchIconPainter(this.t);

  final double t;

  static const _ringEnd = 0.45;
  static const _popStart = 0.4;
  static const _popEnd = 0.65;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final popT = ((t - _popStart) / (_popEnd - _popStart)).clamp(0.0, 1.0);
    final pop = 1 + math.sin(math.pi * popT) * 0.06;
    final tileRadius = SplashHandoff.tileSize / 2 * pop;

    // The ring: a faint track that fades in, and an arc drawn clockwise
    // from the top.
    final sweep = Curves.easeInOutCubic.transform(
      (t / _ringEnd).clamp(0.0, 1.0),
    );
    if (t > 0) {
      const ringRadius = SplashHandoff.tileSize / 2 + 14;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round;
      final trackAlpha = 0.2 * (t / 0.1).clamp(0.0, 1.0);
      canvas.drawCircle(
        centre,
        ringRadius,
        paint..color = SplashHandoff.tileColor.withValues(alpha: trackAlpha),
      );
      if (sweep > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: centre, radius: ringRadius),
          -math.pi / 2,
          2 * math.pi * sweep,
          false,
          paint..color = SplashHandoff.tileColor,
        );
      }
    }

    final tileRect = Rect.fromCircle(center: centre, radius: tileRadius);
    canvas
      ..drawCircle(centre, tileRadius, Paint()..color = SplashHandoff.tileColor)
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(SplashHandoff._unit * pop)
      // The icon's centre is (54, 54); the launcher foreground moves the
      // tram down by 4 units.
      ..translate(-54, -54 + 4)
      ..drawPath(TramIcon.path, Paint()..color = const Color(0xFFFFFFFF))
      ..restore();

    // The shine: a soft diagonal band of light across the tile.
    if (popT > 0 && popT < 1) {
      final x = tileRect.left - tileRect.width + popT * tileRect.width * 3;
      final band = Rect.fromLTWH(
        x - tileRect.width * 0.35,
        tileRect.top,
        tileRect.width * 0.7,
        tileRect.height,
      );
      const light = Color(0x80FFFFFF);
      canvas
        ..save()
        ..clipPath(Path()..addOval(tileRect))
        ..drawRect(
          tileRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                light.withValues(alpha: 0),
                light,
                light.withValues(alpha: 0),
              ],
            ).createShader(band),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_LaunchIconPainter oldDelegate) => oldDelegate.t != t;
}
