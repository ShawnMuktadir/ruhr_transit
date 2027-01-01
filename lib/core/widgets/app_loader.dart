import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's loading indicator: the app icon (the white tram on a round tile)
/// in a ring, moving as one. The ring fills clockwise like a progress bar
/// while the tram fills from the bottom, in step. When both are full the icon
/// gives a small pop and a shine passes over it. Then the fill flows on: the
/// ring's tail follows its head round and the tram empties from the bottom,
/// so the loop starts again without a pause. It shows that something is
/// loading, not how far along it is. A full tram in a closed ring, standing
/// still, when animations are removed.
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
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = _IconRingPainter.full;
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

  /// Parts of the loop: filling, full (pop and shine), emptying.
  static const _fillEnd = 0.42;
  static const full = 0.5;
  static const _emptyStart = 0.62;

  /// The tram's top and bottom in the icon's coordinates.
  static const _tramTop = 21.0;
  static const _tramBottom = 78.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t = still ? full : progress.value;
    // How far the head (leading edge) and the tail have gone, 0 to 1. Both
    // move forward only, so the fill flows round and through the tram.
    final head = Curves.easeInOutCubic.transform(
      (t / _fillEnd).clamp(0.0, 1.0),
    );
    final tail = Curves.easeInOutCubic.transform(
      ((t - _emptyStart) / (1 - _emptyStart)).clamp(0.0, 1.0),
    );
    // A small pop while full: up and back, over the full part of the loop.
    final popT = ((t - _fillEnd) / (_emptyStart - _fillEnd)).clamp(0.0, 1.0);
    final pop = still ? 0.0 : math.sin(math.pi * popT) * 0.06;

    final centre = size.center(Offset.zero);
    final stroke = size.width * 0.07;
    final ringRadius = size.width / 2 - stroke / 2;
    final tileRadius = (size.width / 2 - stroke * 2) * (1 + pop);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // The ring: a faint track, and the arc from the tail to the head,
    // clockwise from the top.
    canvas.drawCircle(
      centre,
      ringRadius,
      ringPaint..color = ring.withValues(alpha: 0.2),
    );
    if (head > tail) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: ringRadius),
        -math.pi / 2 + 2 * math.pi * tail,
        2 * math.pi * (head - tail),
        false,
        ringPaint..color = ring,
      );
    }

    // The tile.
    final tileRect = Rect.fromCircle(center: centre, radius: tileRadius);
    canvas.drawCircle(centre, tileRadius, Paint()..color = tile);

    // The tram: faint, and solid between the tail and the head, which rise
    // from the bottom in step with the ring.
    final scale = tileRadius * 2 * 0.62 / _tramHeight;
    double level(double v) => _tramBottom - (_tramBottom - _tramTop) * v;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale)
      ..translate(-_tramCentre.dx, -_tramCentre.dy)
      ..drawPath(_tram, Paint()..color = tram.withValues(alpha: 0.35));
    if (head > tail) {
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(0, level(head), 108, tail == 0 ? 108 : level(tail)),
        )
        ..drawPath(_tram, Paint()..color = tram)
        ..restore();
    }
    canvas.restore();

    // The shine: a soft diagonal band of light across the tile while full.
    if (!still && popT > 0 && popT < 1) {
      final x = tileRect.left - tileRect.width + popT * tileRect.width * 3;
      final band = Rect.fromLTWH(
        x - tileRect.width * 0.35,
        tileRect.top,
        tileRect.width * 0.7,
        tileRect.height,
      );
      final light = tram.withValues(alpha: 0.5);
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
  bool shouldRepaint(_IconRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ring != ring ||
      oldDelegate.tile != tile ||
      oldDelegate.tram != tram ||
      oldDelegate.still != still;
}
