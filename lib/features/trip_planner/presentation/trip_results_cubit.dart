import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_means.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_state.dart';

/// Journeys for one query. Loads on request only, like the departure board.
class TripResultsCubit extends Cubit<TripResultsState> {
  TripResultsCubit(
    this._repository,
    TripQuery query, {
    DateTime Function() now = DateTime.now,
  }) : _query = query,
       _now = now,
       super(const TripResultsLoading());

  final TripRepository _repository;
  final DateTime Function() _now;

  /// What is searched; the means of transport can change, see
  /// [changeExcluded].
  TripQuery get query => _query;
  TripQuery _query;

  /// Searches again without [excluded], after the user changed the filter.
  Future<void> changeExcluded(Set<TripMeans> excluded) async {
    if (setEquals(excluded, _query.excluded)) return;
    _query = _query.withExcluded(excluded);
    await load();
  }

  /// How long ago a journey may have left and still be shown, as phone
  /// clocks are often slightly off.
  static const _clockTolerance = Duration(minutes: 1);

  /// EFA answers with about three journeys per request, whatever is asked
  /// for (live: 3 for calcNumberOfTrips 5, 8 and 10), and some may have
  /// left already. Later journeys are fetched until this many are shown.
  static const minimumJourneys = 5;

  /// At most this many extra requests to reach [minimumJourneys], so a
  /// quiet night does not keep asking VRR.
  static const _maxFillRequests = 3;

  /// Searches from scratch, showing a spinner. Used on opening and to
  /// retry.
  Future<void> load() async {
    emit(const TripResultsLoading());
    final result = await _repository.trips(query);
    if (isClosed) return;
    switch (result) {
      case Ok(value: final journeys):
        emit(TripResultsLoaded(_unique(_withoutDeparted(journeys))));
        await _fillUp();
      // A newer request replaced this one and will set the state.
      case Err(failure: CancelledFailure()):
        return;
      case Err(:final failure):
        emit(TripResultsFailed(failure));
    }
  }

  /// Searches again an hour later (or, arriving by a time, earlier), after
  /// nothing was found. EFA looks only a while ahead: on a Sunday morning
  /// Bochum to Hattingen found nothing from 08:00 but buses from 09:54 when
  /// asked from 10:00 (live, 2026-11-20). Only when the user asks.
  Future<void> searchShifted() async {
    final time = switch (_query.time) {
      LeaveNow() => DepartAt(_now().toLocal().add(_shift)),
      DepartAt(:final time) => DepartAt(time.toLocal().add(_shift)),
      ArriveBy(:final time) => ArriveBy(time.toLocal().subtract(_shift)),
    };
    _query = _query.withTime(time);
    await load();
  }

  static const _shift = Duration(hours: 1);

  /// Fetches later journeys until [minimumJourneys] are shown, EFA finds no
  /// new ones, or [_maxFillRequests] were made. The list shows meanwhile.
  ///
  /// Not for a trip leaving NRW: each request can take minutes, so more trips are left
  /// to the "later trips" button.
  Future<void> _fillUp() async {
    if (query.leavesNrw) return;
    for (var i = 0; i < _maxFillRequests; i++) {
      final current = state;
      if (current is! TripResultsLoaded ||
          current.journeys.length >= minimumJourneys) {
        return;
      }
      // Nothing new (or a failure): asking again would not help.
      if (await _appendLater(reportFailure: false) == 0) return;
    }
  }

  /// Appends the journeys leaving after the last one shown ("later trips").
  Future<void> loadLater() => _appendLater(reportFailure: true);

  /// Returns how many journeys were added. A failure only shows when the
  /// user asked; while filling up automatically the list just stays.
  Future<int> _appendLater({required bool reportFailure}) async {
    final current = state;
    if (current is! TripResultsLoaded ||
        current.isLoadingLater ||
        current.journeys.isEmpty) {
      return 0;
    }
    emit(TripResultsLoaded(current.journeys, isLoadingLater: true));

    // A minute after the last departure; EFA would return it again
    // otherwise. The query time is local, like a picked time.
    final after = current.journeys.last.departure.time.toLocal().add(
      const Duration(minutes: 1),
    );
    final result = await _repository.trips(query.withTime(DepartAt(after)));
    if (isClosed) return 0;
    switch (result) {
      case Ok(value: final later):
        // EFA may send journeys again, also ones that have left by now.
        final journeys = _unique([
          ...current.journeys,
          ..._withoutDeparted(later),
        ]);
        emit(TripResultsLoaded(journeys));
        return journeys.length - current.journeys.length;
      case Err(failure: CancelledFailure()):
        return 0;
      case Err(:final failure):
        emit(
          TripResultsLoaded(
            current.journeys,
            laterFailure: reportFailure ? failure : null,
          ),
        );
        return 0;
    }
  }

  /// EFA also returns journeys leaving before the time asked for: for
  /// "leave now" ones that left minutes ago (seen live: 14 minutes), for
  /// "depart at 8:50 tomorrow" a Flixtrain that left at 15:01 today (seen
  /// live 2026-11-20). Nobody can take those; a delayed train counts by
  /// when it actually leaves. An arrive-by search for a past time keeps
  /// everything: the user is looking back on purpose.
  List<Journey> _withoutDeparted(List<Journey> journeys) {
    final now = _now();
    final from = switch (query.time) {
      LeaveNow() => now,
      DepartAt(:final time) => time,
      ArriveBy(:final time) when time.isAfter(now) => now,
      ArriveBy() => null,
    };
    if (from == null) return journeys;
    final earliest = from.subtract(_clockTolerance);
    return [
      for (final journey in journeys)
        if (!journey.departure.time.isBefore(earliest)) journey,
    ];
  }

  /// Each journey once, in order. EFA sends some long-distance trains twice
  /// in one answer, a live copy and a timetable-only one (seen live
  /// 2026-11-29: ICE 548 at 16:27 "timetable only" and at 16:27 +6); of
  /// two copies the one with live data stays, in the first one's place.
  static List<Journey> _unique(List<Journey> journeys) {
    final index = <String, int>{};
    final unique = <Journey>[];
    for (final journey in journeys) {
      switch (index[_key(journey)]) {
        case final i?:
          if (unique[i].isTimetableOnly && !journey.isTimetableOnly) {
            unique[i] = journey;
          }
        case null:
          index[_key(journey)] = unique.length;
          unique.add(journey);
      }
    }
    return unique;
  }

  /// Journeys have no ID; the same lines at the same planned times are the
  /// same journey.
  static String _key(Journey journey) => [
    for (final leg in journey.legs)
      switch (leg) {
        TransitLeg(:final line) => '$line@${leg.origin.plannedTime}',
        WalkLeg() => 'walk@${leg.origin.plannedTime}',
      },
  ].join('|');
}
