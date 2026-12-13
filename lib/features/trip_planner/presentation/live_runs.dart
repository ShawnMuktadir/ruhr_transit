import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/live_status.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/vehicle_run_cubit.dart';

/// The runs of a trip's live rides, shared by everything in trip details
/// that shows them: the rides' timelines, the times to change and the map.
/// So each ride's run is requested once, and all of them show the same
/// times.
///
/// A run is loaded the first time it is asked for while its ride is live
/// ([liveStatusOf]), refreshed by its [VehicleRunCubit], and stopped once
/// the ride is no longer live. Listeners hear of every new answer.
class LiveRuns extends ChangeNotifier {
  LiveRuns(this._repository, {this.now = DateTime.now});

  /// One repository per ride, so their refreshes do not cancel each other.
  final VehicleRunRepository Function() _repository;

  /// The clock that decides whether a ride is live.
  final DateTime Function() now;

  final _cubits = Map<TransitLeg, VehicleRunCubit>.identity();
  final _listening = Map<TransitLeg, StreamSubscription<void>>.identity();
  var _disposed = false;

  /// The run of [ride] while it is live; null before and after, or when
  /// VRR gave no way to ask for it.
  VehicleRunCubit? of(TransitLeg ride) {
    final key = ride.runKey;
    if (_disposed ||
        key == null ||
        liveStatusOf(ride, now()) != LiveStatus.live) {
      _stop(ride);
      return null;
    }
    return _cubits[ride] ??= _start(
      ride,
      VehicleRunCubit(_repository(), key, now: now),
    );
  }

  /// The run of [ride] once it is loaded.
  VehicleRunLoaded? loaded(TransitLeg ride) => switch (of(ride)?.state) {
    final VehicleRunLoaded state => state,
    _ => null,
  };

  VehicleRunCubit _start(TransitLeg ride, VehicleRunCubit cubit) {
    _listening[ride] = cubit.stream.listen((_) => notifyListeners());
    unawaited(cubit.start());
    return cubit;
  }

  void _stop(TransitLeg ride) {
    unawaited(_listening.remove(ride)?.cancel());
    unawaited(_cubits.remove(ride)?.close());
  }

  @override
  void dispose() {
    _disposed = true;
    for (final ride in _cubits.keys.toList()) {
      _stop(ride);
    }
    super.dispose();
  }
}
