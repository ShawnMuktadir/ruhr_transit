import 'dart:math' as math;

import 'package:ruhr_transit/core/domain/geo_point.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';

/// Where a ride lies in its vehicle's run: the indexes of the stops where
/// the user boards and gets off.
typedef RideOnRun = ({int board, int alight});

/// Finds [ride] in [run]; null when the run does not contain the ride as
/// expected (a stop missing, or in the wrong order), so it is not shown
/// rather than shown wrong.
RideOnRun? rideOnRun(TransitLeg ride, VehicleRun run) {
  final boardId = ride.originId?.id ?? ride.runKey?.stopId;
  final alightRef = ride.destinationId;
  if (boardId == null || alightRef == null) return null;
  final board = run.indexOf(boardId, parentId: ride.originId?.parentId);
  final alight = run.indexOf(alightRef.id, parentId: alightRef.parentId);
  if (board == null || alight == null || board >= alight) return null;
  return (board: board, alight: alight);
}

/// A ride's path split where its vehicle is: the part already covered and
/// the part still ahead. Both are empty or hold at least two points.
class PathSplit {
  const PathSplit({required this.covered, required this.ahead, this.vehicle});

  final List<GeoPoint> covered;
  final List<GeoPoint> ahead;

  /// The vehicle on the path; null while it is not on the ride's part of
  /// its run (before the boarding stop or after the stop to get off).
  final GeoPoint? vehicle;
}

/// Splits [path], the way the ride takes from the boarding stop to the
/// stop to get off, where the vehicle of [run] is at [now].
///
/// EFA sends no GPS position: the vehicle is placed by the run's (live)
/// times. Between two stops it is as far along the path as the time
/// between them has passed; the stops are put on the path at its nearest
/// points, in order. Null when that cannot be done: no path, or no
/// position for a stop that is needed.
PathSplit? splitRidePath(
  List<GeoPoint> path,
  VehicleRun run,
  RideOnRun on,
  DateTime now,
) {
  if (path.length < 2) return null;
  final along = _PathMeasure(path);
  final ahead = PathSplit(covered: const [], ahead: path);
  final covered = PathSplit(covered: path, ahead: const []);

  // How far along the path the stop with [index] is: the ends for the
  // boarding stop and the stop to get off, else its nearest point, looked
  // for after the stops before it, so a line passing a place twice is
  // not put back.
  double? distanceOf(int index) {
    if (index == on.board) return 0;
    if (index == on.alight) return along.total;
    var from = 0.0;
    for (var i = on.board + 1; i <= index; i++) {
      final point = run.stops[i].position;
      if (point == null) {
        if (i == index) return null;
        continue;
      }
      from = along.nearest(point, notBefore: from);
    }
    return from;
  }

  switch (run.positionAt(now)) {
    case RunNotStarted():
      return ahead;
    case RunEnded():
      return covered;
    case RunAtStop(:final index):
      if (index < on.board) return ahead;
      if (index > on.alight) return covered;
      final distance = distanceOf(index);
      return distance == null ? null : along.splitAt(distance);
    case RunBetween(:final from, :final to):
      if (from < on.board) return ahead;
      if (from >= on.alight) return covered;
      final (start, end) = (distanceOf(from), distanceOf(to));
      if (start == null || end == null) return null;
      return along.splitAt(
        start + (end - start) * run.fractionBetween(from, now),
      );
  }
}

/// Lengths along a path, on a flat projection: precise enough for the
/// few kilometres of a ride, and only used to compare points of it.
class _PathMeasure {
  _PathMeasure(this.path)
    : _scale = math.cos(path.first.latitude * math.pi / 180) {
    var sum = 0.0;
    _lengths.add(0);
    for (var i = 1; i < path.length; i++) {
      sum += _distance(path[i - 1], path[i]);
      _lengths.add(sum);
    }
  }

  final List<GeoPoint> path;

  /// Longitude degrees are shorter than latitude degrees away from the
  /// equator.
  final double _scale;

  /// The length of the path up to each of its points.
  final _lengths = <double>[];

  double get total => _lengths.last;

  double _distance(GeoPoint a, GeoPoint b) {
    final dx = (b.longitude - a.longitude) * _scale;
    final dy = b.latitude - a.latitude;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// How far along the path its nearest point to [point] is, at or after
  /// [notBefore].
  double nearest(GeoPoint point, {required double notBefore}) {
    var best = notBefore;
    var bestGap = double.infinity;
    for (var i = 0; i < path.length - 1; i++) {
      if (_lengths[i + 1] < notBefore) continue;
      final (a, b) = (path[i], path[i + 1]);
      final dx = (b.longitude - a.longitude) * _scale;
      final dy = b.latitude - a.latitude;
      final px = (point.longitude - a.longitude) * _scale;
      final py = point.latitude - a.latitude;
      final squared = dx * dx + dy * dy;
      var t = squared == 0 ? 0.0 : ((px * dx + py * dy) / squared);
      t = t.clamp(0.0, 1.0);
      final distance = math.max(
        _lengths[i] + t * (_lengths[i + 1] - _lengths[i]),
        notBefore,
      );
      final onPath = pointAt(distance);
      final gap = _distance(onPath, point);
      if (gap < bestGap) {
        bestGap = gap;
        best = distance;
      }
    }
    return best;
  }

  /// The point [distance] along the path.
  GeoPoint pointAt(double distance) {
    final i = _segmentAt(distance);
    final length = _lengths[i + 1] - _lengths[i];
    final t = length == 0 ? 0.0 : (distance - _lengths[i]) / length;
    final (a, b) = (path[i], path[i + 1]);
    return GeoPoint(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// The path before and after the point [distance] along it.
  PathSplit splitAt(double distance) {
    final at = distance.clamp(0.0, total);
    final point = pointAt(at);
    if (at <= 0) {
      return PathSplit(covered: const [], ahead: path, vehicle: point);
    }
    if (at >= total) {
      return PathSplit(covered: path, ahead: const [], vehicle: point);
    }
    final i = _segmentAt(at);
    return PathSplit(
      covered: [...path.take(i + 1), point],
      ahead: [point, ...path.skip(i + 1)],
      vehicle: point,
    );
  }

  /// The index of the path's segment that [distance] falls on.
  int _segmentAt(double distance) {
    for (var i = 0; i < path.length - 1; i++) {
      if (distance <= _lengths[i + 1]) return i;
    }
    return path.length - 2;
  }
}

/// How far a ride has got, for the line above the map.
sealed class RideProgress {
  const RideProgress();
}

/// The vehicle has not reached the stop where the user boards.
final class RideNotReached extends RideProgress {
  const RideNotReached();
}

/// The vehicle is on the ride's part of its run: at the boarding stop or
/// past it, not yet at the stop to get off.
final class RideUnderway extends RideProgress {
  const RideUnderway({
    required this.done,
    required this.total,
    required this.stopsPassed,
    required this.stopsTotal,
    required this.next,
  });

  /// Time since it left the boarding stop, of the [total] to the stop to
  /// get off; both from the run's (live) times.
  final Duration done;
  final Duration total;

  /// Stops after boarding that it has reached, of [stopsTotal] up to and
  /// with the stop to get off.
  final int stopsPassed;
  final int stopsTotal;

  /// The next stop it reaches.
  final RunStop next;
}

/// The vehicle has reached the stop to get off.
final class RideArrived extends RideProgress {
  const RideArrived();
}

/// How far the ride [on] of [run] has got at [now], by the run's times.
RideProgress rideProgressOf(VehicleRun run, RideOnRun on, DateTime now) {
  RideProgress underway(int passed) {
    final total = run.stops[on.alight].arrival.difference(
      run.stops[on.board].departure,
    );
    final since = now.difference(run.stops[on.board].departure);
    return RideUnderway(
      done: since.isNegative ? Duration.zero : (since > total ? total : since),
      total: total,
      stopsPassed: passed,
      stopsTotal: on.alight - on.board,
      next: run.stops[on.board + passed + 1],
    );
  }

  switch (run.positionAt(now)) {
    case RunNotStarted():
      return const RideNotReached();
    case RunEnded():
      return const RideArrived();
    case RunAtStop(:final index):
      if (index < on.board) return const RideNotReached();
      if (index >= on.alight) return const RideArrived();
      return underway(index - on.board);
    case RunBetween(:final from):
      if (from < on.board) return const RideNotReached();
      if (from >= on.alight) return const RideArrived();
      return underway(from - on.board);
  }
}
