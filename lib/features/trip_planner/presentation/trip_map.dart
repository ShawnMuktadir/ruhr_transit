import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:ruhr_transit/core/domain/geo_point.dart';
import 'package:ruhr_transit/core/domain/transport_mode.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/map/base_map.dart';
import 'package:ruhr_transit/core/widgets/cards.dart';
import 'package:ruhr_transit/core/widgets/clock_time.dart';
import 'package:ruhr_transit/core/widgets/transport_mode_icon.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/live_status.dart';
import 'package:ruhr_transit/features/trip_planner/domain/ride_progress.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/vehicle_run_cubit.dart';

/// The points a leg is drawn with: its path, or failing that a straight
/// line between its stops.
List<GeoPoint> legLine(Leg leg) => leg.path.length >= 2
    ? leg.path
    : [?leg.origin.position, ?leg.destination.position];

/// Whether [journey] has anything to draw.
bool hasMap(Journey journey) =>
    journey.legs.any((leg) => legLine(leg).length >= 2);

/// The trip on a map, the "Map" tab of trip details: rides in their
/// mode's colour, walks dotted, markers at the start, the changes and the
/// destination. While a ride is live, its vehicle is shown on the ride's
/// path, and the part of the path it has covered is drawn grey.
class TripMap extends StatefulWidget {
  const TripMap({
    required this.journey,
    this.runs,
    this.now = DateTime.now,
    this.showVehicles = true,
    super.key,
  });

  final Journey journey;

  /// One repository per ride for its vehicle; null shows no vehicles.
  final VehicleRunRepository Function()? runs;
  final DateTime Function() now;

  /// False while the tab is not shown: the map keeps where it was zoomed
  /// to, but asks VRR for no runs.
  final bool showVehicles;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  /// The runs of the rides that are live, by ride.
  final _runs = Map<TransitLeg, VehicleRunCubit>.identity();
  final _listening = Map<TransitLeg, StreamSubscription<void>>.identity();

  /// Between the runs' 30-second refreshes the vehicles still move on.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _syncRuns();
  }

  @override
  void didUpdateWidget(TripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRuns();
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final listening in _listening.values) {
      unawaited(listening.cancel());
    }
    for (final cubit in _runs.values) {
      unawaited(cubit.close());
    }
    super.dispose();
  }

  /// Loads the run of every ride that is live now, the same rule as in
  /// trip details, and stops the others.
  void _syncRuns() {
    final runs = widget.runs;
    final live = {
      if (runs != null && widget.showVehicles)
        for (final ride in widget.journey.legs.whereType<TransitLeg>())
          if (liveStatusOf(ride, widget.now()) == LiveStatus.live) ride,
    };
    _runs.removeWhere((ride, cubit) {
      if (live.any((r) => identical(r, ride))) return false;
      unawaited(_listening.remove(ride)?.cancel());
      unawaited(cubit.close());
      return true;
    });
    for (final ride in live) {
      if (_runs.containsKey(ride) || runs == null) continue;
      final cubit = VehicleRunCubit(runs(), ride.runKey!, now: widget.now);
      _runs[ride] = cubit;
      _listening[ride] = cubit.stream.listen((_) {
        if (mounted) setState(() {});
      });
      unawaited(cubit.start());
    }
    if (_runs.isEmpty) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(
        const Duration(seconds: 5),
        (_) => setState(() {}),
      );
    }
  }

  /// Where a live ride's vehicle is, once its run is loaded.
  _LiveRide? _live(TransitLeg ride, VehicleRunCubit cubit) {
    final state = cubit.state;
    if (state is! VehicleRunLoaded) return null;
    // Paused without a connection, like in the trip details.
    final at = state.isPaused ? state.now : widget.now();
    final run = state.run;
    final on = rideOnRun(ride, run);
    final split = on == null ? null : splitRidePath(legLine(ride), run, on, at);
    return _LiveRide(
      ride: ride,
      state: state,
      split: split,
      // On the path while on the ride's part of its run, else on the
      // straight line between its stops.
      vehicle: split?.vehicle ?? run.pointAt(at),
      progress: on == null ? null : rideProgressOf(run, on, at),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final legs = widget.journey.legs;
    final rides = legs.whereType<TransitLeg>().toList();
    final points = [for (final leg in legs) ...legLine(leg)];
    final colors = _LineColors(theme);
    final live = [
      for (final MapEntry(key: ride, value: cubit) in _runs.entries)
        ?_live(ride, cubit),
    ];
    // The card follows the ride the user is on or waits for: the first
    // one not arrived, else the last one.
    final current = live
        .where((ride) => ride.progress != null)
        .fold<_LiveRide?>(
          null,
          (chosen, ride) =>
              chosen != null && chosen.progress is! RideArrived ? chosen : ride,
        );

    final lines = [
      for (final leg in legs)
        if (legLine(leg) case final line when line.length >= 2)
          switch (leg) {
            // Live rides are drawn with their run, below.
            TransitLeg() when _runs.containsKey(leg) => null,
            TransitLeg(:final mode) => colors.ride(line, mode),
            WalkLeg() => Polyline(
              points: [for (final p in line) toLatLng(p)],
              strokeWidth: 4,
              color: theme.colorScheme.onSurfaceVariant,
              pattern: const StrokePattern.dotted(),
            ),
          },
    ].nonNulls.toList();

    // Start, every change between two rides, destination.
    final stops = <(GeoPoint, IconData, String)>[
      if (legs.first.origin.position case final p?)
        (p, Icons.trip_origin, l10n.mapStart),
      for (final ride in rides.skip(1))
        if (ride.origin.position case final p?)
          (p, Icons.transfer_within_a_station, l10n.mapChange),
      if (legs.last.destination.position case final p?)
        (p, Icons.place, l10n.mapDestination),
    ];

    final map = Semantics(
      // The map is for looking; the details list and the card above are
      // the accessible view.
      label: l10n.mapTripSummary(
        legs.first.origin.name,
        legs.last.destination.name,
        rides.length,
      ),
      excludeSemantics: true,
      child: FlutterMap(
        options: MapOptions(
          initialCameraFit: CameraFit.coordinates(
            coordinates: [for (final p in points) toLatLng(p)],
            padding: const EdgeInsets.all(48),
            maxZoom: 17,
          ),
          maxZoom: BaseMap.maxZoom,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
          ),
        ),
        children: [
          BaseMap.tiles(context),
          PolylineLayer(polylines: lines),
          for (final ride in _runs.keys)
            if (legLine(ride) case final line when line.length >= 2)
              PolylineLayer(
                polylines: switch (live
                    .where((l) => identical(l.ride, ride))
                    .firstOrNull
                    ?.split) {
                  null => [colors.ride(line, ride.mode)],
                  final split => [
                    if (split.covered.length >= 2)
                      colors.covered(split.covered),
                    if (split.ahead.length >= 2)
                      colors.ride(split.ahead, ride.mode),
                  ],
                },
              ),
          MarkerLayer(
            markers: [
              for (final (point, icon, label) in stops)
                Marker(
                  point: toLatLng(point),
                  width: 36,
                  height: 36,
                  child: _StopMarker(icon: icon, label: label),
                ),
            ],
          ),
          // Above the stops, so a vehicle at a change is seen.
          for (final ride in live)
            if (ride.vehicle case final point?)
              _VehicleMarker(ride.ride, point: point),
          BaseMap.credit(context, widget.now()),
        ],
      ),
    );
    if (current == null) return map;
    return Column(
      children: [
        _ProgressCard(current),
        Expanded(child: map),
      ],
    );
  }
}

/// A live ride with its loaded run, as far as it can be placed.
class _LiveRide {
  const _LiveRide({
    required this.ride,
    required this.state,
    required this.split,
    required this.vehicle,
    required this.progress,
  });

  final TransitLeg ride;
  final VehicleRunLoaded state;
  final PathSplit? split;
  final GeoPoint? vehicle;

  /// Null when the run does not contain the ride as expected.
  final RideProgress? progress;
}

/// How far the current ride has got, above the map: what the map shows,
/// in words, for everyone and for TalkBack.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard(this.live);

  final _LiveRide live;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ride = live.ride;
    final state = live.state;
    final (title, detail) = switch (live.progress!) {
      RideNotReached() => (
        l10n.mapProgressOnTheWay(ride.line, ride.origin.name),
        null,
      ),
      RideUnderway(
        :final done,
        :final total,
        :final stopsPassed,
        :final stopsTotal,
        :final next,
      ) =>
        (
          l10n.mapProgressUnderway(ride.line, done.inMinutes, total.inMinutes),
          [
            l10n.mapProgressStops(stopsPassed, stopsTotal),
            l10n.mapProgressNext(
              next.name,
              formatClockTime(context, next.arrival),
            ),
          ].join(' · '),
        ),
      RideArrived() => (
        l10n.mapProgressArrived(ride.line, ride.destination.name),
        null,
      ),
    };
    final note = state.isPaused
        ? l10n.runPaused(formatClockTime(context, state.now))
        : state.run.isRealtime
        ? l10n.mapProgressEstimated
        : l10n.runByTimetable;
    return AccentCard(
      mode: ride.mode,
      child: MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                if (detail != null)
                  Text(detail, style: theme.textTheme.bodyMedium),
                Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How the rides are drawn: in their mode's colour, the part already
/// covered grey.
class _LineColors {
  const _LineColors(this.theme);

  final ThemeData theme;

  Polyline<Object> ride(List<GeoPoint> line, TransportMode? mode) => Polyline(
    points: [for (final p in line) toLatLng(p)],
    strokeWidth: 5,
    color: switch (mode) {
      final mode? => modeAccent(mode, theme.brightness),
      null => theme.colorScheme.outline,
    },
    borderStrokeWidth: 1.5,
    borderColor: theme.colorScheme.surface,
  );

  Polyline<Object> covered(List<GeoPoint> line) => Polyline(
    points: [for (final p in line) toLatLng(p)],
    strokeWidth: 5,
    color: theme.colorScheme.outline,
    borderStrokeWidth: 1.5,
    borderColor: theme.colorScheme.surface,
  );
}

class _StopMarker extends StatelessWidget {
  const _StopMarker({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: colors.primary, width: 2),
          boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
        ),
        child: Icon(icon, size: 20, color: colors.primary),
      ),
    );
  }
}

/// The ride's vehicle at [point], estimated from the run's times.
class _VehicleMarker extends StatelessWidget {
  const _VehicleMarker(this.ride, {required this.point});

  final TransitLeg ride;
  final GeoPoint point;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final mode = ride.mode;
    final color = switch (mode) {
      final mode? => modeAccent(mode, theme.brightness),
      null => theme.colorScheme.outline,
    };
    return MarkerLayer(
      markers: [
        Marker(
          point: toLatLng(point),
          width: 34,
          height: 34,
          child: Tooltip(
            message: l10n.mapVehicle(ride.line),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(blurRadius: 4, color: Colors.black38),
                ],
              ),
              child: switch (mode) {
                final mode? => TransportModeIcon(
                  mode,
                  size: 18,
                  color: Colors.white,
                ),
                null => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ],
    );
  }
}
