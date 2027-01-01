import 'dart:ui';

/// The tram from the app icon, as in res/drawable/ic_launcher_foreground.xml
/// (without its 4 unit shift down), in the icon's 108 x 108 units. Shared by
/// the loader and the splash hand-off, so they draw the same tram.
abstract final class TramIcon {
  /// The tram's centre and height, in the icon's units.
  static const centre = Offset(54, 49.5);
  static const height = 57.0;

  /// The tram's top and bottom, in the icon's units.
  static const top = 21.0;
  static const bottom = 78.0;

  /// Body minus windshield and headlights, plus pantograph and wheels.
  static final path = Path()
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
}
