import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';

/// Less spare time than this, after walking, is a short connection.
const shortConnection = Duration(minutes: 3);

/// How a change between two rides looks with the best known times.
enum ChangeRisk {
  /// Enough time to spare.
  ok,

  /// Less than [shortConnection] to spare.
  short,

  /// The walk takes longer than the time between the rides: the next ride
  /// leaves before the user gets there, unless it waits.
  atRisk,
}

/// One change: from getting off [from] to boarding [to].
class Change {
  const Change({
    required this.from,
    required this.to,
    required this.arrival,
    required this.departure,
    required this.walking,
  });

  final TransitLeg from;
  final TransitLeg to;

  /// When [from] arrives where the user gets off, live if known.
  final DateTime arrival;

  /// When [to] leaves where the user boards, live if known.
  final DateTime departure;

  /// The walk between the two, as VRR gives it; zero when it gives none.
  final Duration walking;

  /// From arriving to the next departure.
  Duration get gap => departure.difference(arrival);

  /// What is left after walking; negative when the walk is longer.
  Duration get spare => gap - walking;

  ChangeRisk get risk => spare.isNegative
      ? ChangeRisk.atRisk
      : spare < shortConnection
      ? ChangeRisk.short
      : ChangeRisk.ok;
}

/// The changes of [journey] in travel order, one between every two rides
/// that follow each other.
///
/// [arrivalOf] and [departureOf] give a ride's live times where they are
/// newer than the trip's (from its vehicle's run); null keeps the trip's.
/// The walk is the walk legs in between, or failing those the way inside
/// the station that VRR puts on the ride before.
List<Change> changesOf(
  Journey journey, {
  DateTime? Function(TransitLeg ride)? arrivalOf,
  DateTime? Function(TransitLeg ride)? departureOf,
}) {
  final changes = <Change>[];
  TransitLeg? previous;
  var walking = Duration.zero;
  for (final leg in journey.legs) {
    switch (leg) {
      case WalkLeg(:final duration):
        walking += duration;
      case TransitLeg():
        if (previous != null) {
          final inStation = walking == Duration.zero
              ? previous.transferSteps.fold(
                  Duration.zero,
                  (sum, step) => sum + step.duration,
                )
              : Duration.zero;
          changes.add(
            Change(
              from: previous,
              to: leg,
              arrival: arrivalOf?.call(previous) ?? previous.destination.time,
              departure: departureOf?.call(leg) ?? leg.origin.time,
              walking: walking + inStation,
            ),
          );
        }
        previous = leg;
        walking = Duration.zero;
    }
  }
  return changes;
}
