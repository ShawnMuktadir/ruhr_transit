import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's loading indicator: the app icon (the white tram on a round tile)
/// with a ring turning around it. It shows that something is loading, not how
/// far along it is. The icon in a still, closed ring when animations are
/// removed.
class AppLoader extends StatefulWidget {
  /// Centered in the space it gets, for a page or section that is loading,
  /// with [message] below it.
  const AppLoader({this.message, super.key}) : _size = 64;

  /// Icon-sized, for a row or a button.
  const AppLoader.small({super.key}) : _size = 24, message = null;

  final double _size;
  final String? message;

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tram = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget._size),
        painter: _IconRingPainter(
          _controller,
          ring: colors.primary,
          tile: colors.primary,
          tram: colors.onPrimary,
          still: MediaQuery.disableAnimationsOf(context),
        ),
      ),
    );
    if (widget._size == 24) return tram;
    final message = widget.message;
    if (message == null) return Center(child: tram);
    final content = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tram,
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(message, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // In a list (e.g. below the trips while later ones load) the height
        // is unbounded: the list scrolls, so take only the space needed.
        if (!constraints.hasBoundedHeight) return Center(child: content);
        // Scrolls when the text does not fit, e.g. at large text sizes on a
        // short screen; centered otherwise.
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight,
              minWidth: constraints.maxWidth,
            ),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}

class _IconRingPainter extends CustomPainter {
  _IconRingPainter(
    this.progress, {
    required this.ring,
    required this.tile,
    required this.tram,
    required this.still,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color ring;
  final Color tile;
  final Color tram;
  final bool still;

  /// The tram's centre and height in the icon's coordinates.
  static const _tramCentre = Offset(54, 49.5);
  static const _tramHeight = 57.0;

  /// The shapes of res/drawable/ic_launcher_foreground.xml.
  static final _tram = Path()
    ..fillType = PathFillType.evenOdd
    ..addRRect(_rounded(36, 30, 72, 74, 4))
    ..addRRect(_rounded(40, 36, 68, 52, 2))
    ..addOval(Rect.fromCircle(center: const Offset(45, 63), radius: 3))
    ..addOval(Rect.fromCircle(center: const Offset(63, 63), radius: 3))
    ..addRect(const Rect.fromLTRB(53, 23.5, 55, 30))
    ..addRect(const Rect.fromLTRB(46, 21, 62, 23.5))
    ..addRect(const Rect.fromLTRB(41, 74, 47, 78))
    ..addRect(const Rect.fromLTRB(61, 74, 67, 78));

  static RRect _rounded(
    double left,
    double top,
    double right,
    double bottom,
    double radius,
  ) => RRect.fromLTRBR(left, top, right, bottom, Radius.circular(radius));

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final stroke = size.width * 0.07;
    final ringRadius = size.width / 2 - stroke / 2;
    final tileRadius = size.width / 2 - stroke * 2;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // The ring: a faint track, and an arc that turns and grows and shrinks
    // once a loop; the same length at the start and end, so it never jumps.
    canvas.drawCircle(
      centre,
      ringRadius,
      ringPaint..color = ring.withValues(alpha: still ? 1 : 0.2),
    );
    if (!still) {
      final t = progress.value;
      final grow = math.sin(math.pi * t);
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: ringRadius),
        -math.pi / 2 + 2 * math.pi * t,
        2 * math.pi * (0.15 + 0.5 * grow * grow),
        false,
        ringPaint..color = ring,
      );
    }

    // The icon: the tram on its round tile, as on the home screen.
    canvas.drawCircle(centre, tileRadius, Paint()..color = tile);
    final scale = tileRadius * 2 * 0.62 / _tramHeight;
    canvas
      ..translate(centre.dx, centre.dy)
      ..scale(scale)
      ..translate(-_tramCentre.dx, -_tramCentre.dy)
      ..drawPath(_tram, Paint()..color = tram);
  }

  @override
  bool shouldRepaint(_IconRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ring != ring ||
      oldDelegate.tile != tile ||
      oldDelegate.tram != tram ||
      oldDelegate.still != still;
}
