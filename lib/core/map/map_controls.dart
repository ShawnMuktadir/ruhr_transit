import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/map/map_info.dart';

/// The buttons in the map's top corner: ⓘ (what the map covers) and, when
/// [onLocate] is given, "show my location". One line in every map's
/// children.
class MapControls extends StatelessWidget {
  const MapControls({this.onLocate, this.locating = false, super.key});

  /// Moves the map to the user. Null: no location button.
  final VoidCallback? onLocate;

  /// The location is being read: the button shows a spinner.
  final bool locating;

  @override
  Widget build(BuildContext context) {
    final onLocate = this.onLocate;
    return Align(
      alignment: AlignmentDirectional.topEnd,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MapInfoButton(),
            if (onLocate != null) ...[
              const SizedBox(height: 8),
              MapButton(
                tooltip: AppLocalizations.of(context).mapShowMyLocation,
                icon: Icons.my_location,
                busy: locating,
                onPressed: onLocate,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The user's position on a map: a dot in the app's colour, ringed white.
Marker youMarker(BuildContext context, LatLng point) {
  final colors = Theme.of(context).colorScheme;
  return Marker(
    point: point,
    width: 22,
    height: 22,
    child: Tooltip(
      message: AppLocalizations.of(context).mapYou,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
        ),
      ),
    ),
  );
}
