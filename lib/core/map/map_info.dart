import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/heading.dart';

/// The ⓘ button of [MapControls]. It opens [MapInfoSheet], which says in a
/// few plain lines what the map covers, so a blank area abroad is not taken
/// for an error.
class MapInfoButton extends StatelessWidget {
  const MapInfoButton({super.key});

  @override
  Widget build(BuildContext context) => MapButton(
    tooltip: AppLocalizations.of(context).mapInfo,
    icon: Icons.info_outline,
    onPressed: () => MapInfoSheet.show(context),
  );
}

/// A round button on the map, readable on the light and the dark map alike,
/// like the credit.
class MapButton extends StatelessWidget {
  const MapButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  /// Shows a spinner and ignores taps, e.g. while the location is read.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: colors.surface.withValues(alpha: 0.9),
        foregroundColor: colors.onSurface,
      ),
      icon: busy
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Icon(icon),
      onPressed: busy ? null : onPressed,
    );
  }
}

/// What the map covers, in short lines with an icon each.
abstract final class MapInfoSheet {
  static Future<void> show(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    Widget line(IconData icon, String text, {Color? color}) => ListTile(
      leading: Icon(icon, color: color),
      title: Text(text),
    );
    return showModalBottomSheet<void>(
      context: context,
      // Over the whole screen, tab bar included, not just the tab.
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Heading(l10n.mapInfo),
              ),
              line(
                Icons.check_circle_outline,
                l10n.mapInfoGermany,
                color: colors.primary,
              ),
              line(
                Icons.check_circle_outline,
                l10n.mapInfoBorder,
                color: colors.primary,
              ),
              line(
                Icons.block,
                l10n.mapInfoFurther,
                color: colors.onSurfaceVariant,
              ),
              const Divider(indent: 16, endIndent: 16),
              line(
                Icons.map_outlined,
                l10n.mapInfoSource,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
