import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';

/// What trip details can say about where a ride's vehicle is.
enum LiveStatus {
  /// Too early: the position is shown from [liveFrom] before departure.
  upcoming,

  /// From shortly before departure until shortly after arrival: the
  /// vehicle's run is loaded and refreshed.
  live,

  /// More than [liveUntil] after the ride arrived.
  ended,

  /// VRR gave no way to ask for this vehicle's run.
  unavailable,
}

/// How long before the expected departure the position is shown: enough
/// to see the vehicle approach, without asking VRR for hours ahead.
const liveFrom = Duration(minutes: 30);

/// How long after the expected arrival it is still shown, so a ride that
/// just ended does not vanish while the user gets off.
const liveUntil = Duration(minutes: 10);

/// The one rule for when a ride's live position applies, at [now].
///
/// Uses the expected times, so a delayed ride stays live until it really
/// arrives. All times are instants (UTC), so a ride across midnight or
/// across a clock change is judged like any other.
LiveStatus liveStatusOf(TransitLeg ride, DateTime now) {
  if (ride.runKey == null) return LiveStatus.unavailable;
  if (now.isBefore(ride.origin.time.subtract(liveFrom))) {
    return LiveStatus.upcoming;
  }
  if (now.isAfter(ride.destination.time.add(liveUntil))) {
    return LiveStatus.ended;
  }
  return LiveStatus.live;
}

/// How old trip results may be before they are searched again when the
/// user comes back to them or opens one. Longer than the departure
/// board's 2 minutes, as a trip search takes longer and the list is
/// mostly about which connection to take.
const resultsMaxAge = Duration(minutes: 5);

/// Whether results fetched at [fetchedAt] are too old to show as current
/// at [now]. A clock set back since (a time zone change, a corrected clock)
/// also counts: the age is then unknown.
bool isOutdated(DateTime fetchedAt, DateTime now) =>
    now.isBefore(fetchedAt) || now.difference(fetchedAt) >= resultsMaxAge;
