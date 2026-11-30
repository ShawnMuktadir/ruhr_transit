import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';

/// Sealed, so the page's `switch` must render every state.
sealed class TripResultsState {
  const TripResultsState();
}

final class TripResultsLoading extends TripResultsState {
  const TripResultsLoading();
}

/// The journeys found, possibly none.
final class TripResultsLoaded extends TripResultsState {
  const TripResultsLoaded(
    this.journeys, {
    required this.fetchedAt,
    this.earlierCount = 0,
    this.isLoadingEarlier = false,
    this.earlierFailure,
    this.noEarlier = false,
    this.isLoadingLater = false,
    this.laterFailure,
    this.noLater = false,
    this.refreshFailure,
  });

  /// By departure, earliest first.
  final List<Journey> journeys;

  /// When the search ran; earlier and later trips do not change it, as the
  /// journeys first shown keep their age.
  final DateTime fetchedAt;

  /// How many of [journeys], from the start, came from "earlier trips". The
  /// list grows upwards by these, so what the user looks at stays in place.
  final int earlierCount;

  /// "Earlier trips" is running; the list stays visible.
  final bool isLoadingEarlier;

  /// Set when loading earlier trips failed; [journeys] are unchanged.
  final Failure? earlierFailure;

  /// The last "earlier trips" found nothing new that can still be taken.
  final bool noEarlier;

  /// "Later trips" is running; the list stays visible.
  final bool isLoadingLater;

  /// Set when loading later trips failed; [journeys] are unchanged.
  final Failure? laterFailure;

  /// The last "later trips" the user asked for found nothing new.
  final bool noLater;

  /// Set when searching again failed; the journeys shown before stay, with
  /// their [fetchedAt], so it is clear how old they are.
  final Failure? refreshFailure;

  /// A copy with the given changes. Loading flags and failures are one-off,
  /// so they are cleared unless given again; the rest is kept.
  TripResultsLoaded copyWith({
    List<Journey>? journeys,
    int? earlierCount,
    bool isLoadingEarlier = false,
    Failure? earlierFailure,
    bool? noEarlier,
    bool isLoadingLater = false,
    Failure? laterFailure,
    bool? noLater,
    Failure? refreshFailure,
  }) => TripResultsLoaded(
    journeys ?? this.journeys,
    fetchedAt: fetchedAt,
    earlierCount: earlierCount ?? this.earlierCount,
    isLoadingEarlier: isLoadingEarlier,
    earlierFailure: earlierFailure,
    noEarlier: noEarlier ?? this.noEarlier,
    isLoadingLater: isLoadingLater,
    laterFailure: laterFailure,
    noLater: noLater ?? this.noLater,
    refreshFailure: refreshFailure,
  );
}

final class TripResultsFailed extends TripResultsState {
  const TripResultsFailed(this.failure);

  final Failure failure;
}
