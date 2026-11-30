import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/live_status.dart';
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
        emit(
          TripResultsLoaded(
            _unique(_withoutDeparted(journeys)),
            fetchedAt: _now(),
          ),
        );
        await _fillUp();
      // A newer request replaced this one and will set the state.
      case Err(failure: CancelledFailure()):
        return;
      case Err(:final failure):
        emit(TripResultsFailed(failure));
    }
  }

  /// Searches again when the user comes back to results that are outdated
  /// ([isOutdated]), e.g. left open overnight: they would show yesterday's
  /// journeys and delays as if current. A failed search is left to Retry.
  Future<void> revisited() async {
    if (state case TripResultsLoaded(
      :final fetchedAt,
    ) when isOutdated(fetchedAt, _now())) {
      await refresh();
    }
  }

  /// Searches again while the list stays on screen (pull to refresh, the
  /// refresh button, coming back). A failure keeps the list and is reported
  /// once ([TripResultsLoaded.refreshFailure]), like on the departure
  /// board: a bad connection must not wipe what the user was looking at.
  /// Without a list it is a fresh [load].
  Future<void> refresh() async {
    if (state is! TripResultsLoaded) return load();
    final result = await _repository.trips(query);
    if (isClosed) return;
    final latest = state;
    if (latest is! TripResultsLoaded) return;
    switch (result) {
      case Ok(value: final journeys):
        emit(
          TripResultsLoaded(
            _unique(_withoutDeparted(journeys)),
            fetchedAt: _now(),
          ),
        );
        await _fillUp();
      // Earlier or later trips replaced this request; the list stays.
      case Err(failure: CancelledFailure()):
        return;
      case Err(:final failure):
        emit(latest.copyWith(refreshFailure: failure));
    }
  }

  /// [journey] as it is now, for opening its details: itself while the
  /// results are fresh, else the same journey from a new search. Null when
  /// the new search no longer has it, e.g. because it has left. When the
  /// new search fails, [journey] itself: its details then say that live
  /// data cannot be loaded, which is truer than "no longer offered".
  Future<Journey?> current(Journey journey) async {
    final loaded = state;
    if (loaded is! TripResultsLoaded) return null;
    if (!isOutdated(loaded.fetchedAt, _now())) return journey;
    await refresh();
    final fresh = state;
    if (fresh is! TripResultsLoaded) return null;
    if (fresh.refreshFailure != null) return journey;
    final key = _key(journey);
    return fresh.journeys.where((found) => _key(found) == key).firstOrNull;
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

  /// The clock the results are judged by, e.g. which journeys have left.
  DateTime now() => _now();

  /// Whether [journey] has left by now, judged by when it actually leaves.
  /// Only earlier trips are shown after that: the user looked back on
  /// purpose, e.g. for the train just missed.
  bool hasLeft(Journey journey) =>
      journey.departure.time.isBefore(_now().subtract(_clockTolerance));

  /// Puts the journeys before the first one shown above it ("earlier
  /// trips"), also those that have left: they are marked ([hasLeft]), and
  /// show which train was just missed or how late it left. EFA's answers carry no session to page back with, and
  /// `command=tripPrev` is ignored (tested live, 2026-11-30), so this asks
  /// again: arriving a minute before the first journey arrives, which
  /// gives the journeys right before it. Repeating it goes further back.
  Future<int> loadEarlier() async {
    final current = state;
    if (current is! TripResultsLoaded ||
        current.isLoadingEarlier ||
        // One request at a time: the repository cancels the one before.
        current.isLoadingLater ||
        current.journeys.isEmpty) {
      return 0;
    }
    emit(current.copyWith(isLoadingEarlier: true));

    final first = current.journeys.first;
    final before = first.arrival.plannedTime.toLocal().subtract(
      const Duration(minutes: 1),
    );
    final result = await _repository.trips(query.withTime(ArriveBy(before)));
    if (isClosed) return 0;
    // The latest state: "later trips" may have changed it meanwhile.
    final latest = state;
    if (latest is! TripResultsLoaded) return 0;
    switch (result) {
      case Ok(value: final found):
        final known = {for (final journey in latest.journeys) _key(journey)};
        // Only journeys leaving before the first one shown go on top; an
        // arrive-by answer can hold a faster one leaving after it, which
        // would push the list the user looks at down.
        final earlier = _unique([
          for (final journey in found)
            if (!known.contains(_key(journey)) &&
                journey.departure.plannedTime.isBefore(
                  first.departure.plannedTime,
                ))
              journey,
        ])..sort((a, b) => a.departure.time.compareTo(b.departure.time));
        emit(
          latest.copyWith(
            journeys: [...earlier, ...latest.journeys],
            earlierCount: latest.earlierCount + earlier.length,
            noEarlier: earlier.isEmpty,
          ),
        );
        return earlier.length;
      case Err(failure: CancelledFailure()):
        emit(latest.copyWith());
        return 0;
      case Err(:final failure):
        emit(latest.copyWith(earlierFailure: failure));
        return 0;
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
        current.isLoadingEarlier ||
        current.journeys.isEmpty) {
      return 0;
    }
    emit(current.copyWith(isLoadingLater: true));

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
        final added = journeys.length - current.journeys.length;
        emit(
          current.copyWith(
            journeys: journeys,
            // Only worth saying when the user asked.
            noLater: reportFailure && added == 0,
          ),
        );
        return added;
      // Only a new search cancels this, and it sets the state itself.
      case Err(failure: CancelledFailure()):
        return 0;
      case Err(:final failure):
        emit(current.copyWith(laterFailure: reportFailure ? failure : null));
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
