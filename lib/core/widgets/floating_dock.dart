import 'package:flutter/material.dart';

/// Room at the bottom of a list, so its end can scroll clear of the
/// [FloatingDock]. A list that sets its own padding ignores the screen's
/// insets; this adds them back. Elsewhere the bottom inset is just the
/// system's, so the list looks as before.
extension ClearOfDock on EdgeInsets {
  EdgeInsets clearOfDock(BuildContext context) =>
      copyWith(bottom: bottom + MediaQuery.paddingOf(context).bottom);
}

/// One destination in a [FloatingDock].
class DockItem<T> {
  const DockItem({
    required this.value,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.shortLabel,
  });

  final T value;
  final IconData icon;
  final IconData selectedIcon;

  /// The item's name: its tooltip and what screen readers hear.
  final String label;

  /// Shown under the icon instead of [label] when that is too long for the
  /// dock.
  final String? shortLabel;

  String get shown => shortLabel ?? label;
}

/// The app's bottom navigation: a floating rounded dock with a round button
/// in a notch at its centre.
///
/// Every item shows its icon and name: grey, or in the app's colour when
/// selected. Every item has a
/// tooltip and is read as its name and "tab n of m".
///
/// Put it in a [Scaffold] with `extendBody: true`: content then scrolls
/// behind the dock, and the body's [MediaQuery] padding grows by the dock's
/// height, which lists without their own padding take into account.
class FloatingDock<T> extends StatelessWidget {
  const FloatingDock({
    required this.leading,
    required this.centre,
    required this.trailing,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  /// The items left of the notch, and right of it.
  final List<DockItem<T>> leading;
  final List<DockItem<T>> trailing;

  /// The round button in the notch.
  final DockItem<T> centre;

  final T selected;
  final ValueChanged<T> onSelected;

  static const double dockHeight = 64;
  static const double buttonSize = 56;

  /// How far the round button rises above the dock.
  static const double overhang = buttonSize / 2;

  /// Space between the round button and the notch's edge.
  static const double notchMargin = 8;

  /// The notch's width with its shoulders; the round button's slot.
  static const double notchWidth = 2 * (overhang + notchMargin + 12);

  static const double _sideMargin = 16;
  static const double _bottomGap = 8;

  /// Free space above the round button, so the last line of a page (the
  /// VRR credit) never touches it.
  static const double _topGap = 12;

  /// How far the page fades out behind the dock: from a little above it
  /// to halfway down the round button, from where it is hidden.
  static const double _fadeAbove = 12;
  static const double _fade = _fadeAbove + _topGap + overhang / 2;

  // The design's colours, used in light mode.
  static const Color _lightDock = Color(0xFFFFFFFF);
  static const Color _lightActive = Color(0xFF3B5B8A);
  static const Color _lightInactive = Color(0xFF6B7280);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final colors = _DockColors(
      dock: light ? _lightDock : scheme.surfaceContainerHigh,
      active: light ? _lightActive : scheme.primary,
      inactive: light ? _lightInactive : scheme.onSurfaceVariant,
      button: light ? _lightActive : scheme.primary,
      onButton: light ? Colors.white : scheme.onPrimary,
      outline: scheme.outlineVariant.withValues(alpha: light ? 0.6 : 1),
      page: scheme.surface,
    );
    final all = [...leading, centre, ...trailing];
    final localizations = MaterialLocalizations.of(context);
    Widget item(DockItem<T> item) => _DockButton(
      item: item,
      selected: item.value == selected,
      semanticsLabel: localizations.tabLabel(
        tabIndex: all.indexOf(item) + 1,
        tabCount: all.length,
      ),
      colors: colors,
      onTap: () => onSelected(item.value),
    );

    final dock = Padding(
      padding: EdgeInsets.fromLTRB(
        _sideMargin,
        _topGap,
        _sideMargin,
        MediaQuery.paddingOf(context).bottom + _bottomGap,
      ),
      // Tab names stay short; past 1.15x they no longer fit a narrow slot.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: SizedBox(
          height: overhang + dockHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: overhang,
                child: CustomPaint(
                  painter: _DockPainter(
                    color: colors.dock,
                    outline: colors.outline,
                  ),
                  child: Row(
                    children: [
                      for (final i in leading) Expanded(child: item(i)),
                      const SizedBox(width: notchWidth),
                      for (final i in trailing) Expanded(child: item(i)),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: _CentreButton(
                    item: centre,
                    selected: centre.value == selected,
                    semanticsLabel: localizations.tabLabel(
                      tabIndex: all.indexOf(centre) + 1,
                      tabCount: all.length,
                    ),
                    colors: colors,
                    onTap: () => onSelected(centre.value),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // The page fades out behind the dock, so text scrolling under it does
    // not show through round the dock or in the notch, and the dock reads
    // as a layer of its own.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          top: -_fadeAbove,
          child: IgnorePointer(
            child: Column(
              children: [
                Container(
                  height: _fade,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [colors.page.withValues(alpha: 0), colors.page],
                    ),
                  ),
                ),
                Expanded(child: ColoredBox(color: colors.page)),
              ],
            ),
          ),
        ),
        dock,
      ],
    );
  }
}

class _DockColors {
  const _DockColors({
    required this.dock,
    required this.active,
    required this.inactive,
    required this.button,
    required this.onButton,
    required this.outline,
    required this.page,
  });

  final Color dock;
  final Color active;
  final Color inactive;
  final Color button;
  final Color onButton;

  /// A hairline round the dock, so it keeps its edge on a white page.
  final Color outline;

  /// The page colour, faded in behind the dock.
  final Color page;
}

Duration _duration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 200);

/// An item's name: one line, shrunk a little if a long word does not fit
/// its slot.
class _Label extends StatelessWidget {
  const _Label({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: AnimatedDefaultTextStyle(
          duration: _duration(context),
          style: Theme.of(context).textTheme.labelSmall!.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
          child: Text(label, maxLines: 1),
        ),
      ),
    );
  }
}

class _DockButton<T> extends StatelessWidget {
  const _DockButton({
    required this.item,
    required this.selected,
    required this.semanticsLabel,
    required this.colors,
    required this.onTap,
  });

  final DockItem<T> item;
  final bool selected;
  final String semanticsLabel;
  final _DockColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? colors.active : colors.inactive;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '${item.label}\n$semanticsLabel',
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 32,
          child: SizedBox.expand(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: color),
                  duration: _duration(context),
                  builder: (_, value, _) => Icon(
                    selected ? item.selectedIcon : item.icon,
                    color: value,
                  ),
                ),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _Label(label: item.shown, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round button in the notch; its name shows on the dock below it.
class _CentreButton<T> extends StatelessWidget {
  const _CentreButton({
    required this.item,
    required this.selected,
    required this.semanticsLabel,
    required this.colors,
    required this.onTap,
  });

  final DockItem<T> item;
  final bool selected;
  final String semanticsLabel;
  final _DockColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const size = FloatingDock.buttonSize;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '${item.label}\n$semanticsLabel',
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: FloatingDock.notchWidth,
        height: FloatingDock.overhang + FloatingDock.dockHeight,
        child: Column(
          children: [
            Tooltip(
              message: item.label,
              excludeFromSemantics: true,
              child: Material(
                color: colors.button,
                shape: const CircleBorder(),
                elevation: 3,
                shadowColor: Colors.black.withValues(alpha: 0.3),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: SizedBox.square(
                    dimension: size,
                    child: Icon(
                      selected ? item.selectedIcon : item.icon,
                      color: colors.onButton,
                    ),
                  ),
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Label(
                label: item.shown,
                color: selected ? colors.active : colors.inactive,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The dock: a rounded bar with a smooth notch around the round button.
class _DockPainter extends CustomPainter {
  const _DockPainter({required this.color, required this.outline});

  final Color color;
  final Color outline;

  static const double _radius = 28;

  /// The notch's radius at its deepest point.
  static const double _notch = FloatingDock.overhang + FloatingDock.notchMargin;

  /// How far the notch's soft shoulders reach past it on each side.
  static const double _shoulder = 12;

  static Path dockPath(Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    const r = _radius;
    const n = _notch;
    const s = _shoulder;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(cx - n - s, 0)
      // Two cubic curves per side: flat into the notch, round at its
      // bottom, so the edge has no corner anywhere.
      ..cubicTo(cx - n * 0.6, 0, cx - n, n, cx, n)
      ..cubicTo(cx + n, n, cx + n * 0.6, 0, cx + n + s, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = dockPath(size);
    canvas
      // A wide soft shadow lifts the dock off the page, a tight one gives
      // it an edge; together they read as raised, not just grey.
      ..drawPath(
        path.shift(const Offset(0, 8)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..drawPath(
        path.shift(const Offset(0, 1)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.08)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
        path,
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(_DockPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.outline != outline;
}
