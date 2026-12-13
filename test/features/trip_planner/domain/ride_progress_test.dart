import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/domain/geo_point.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/ride_progress.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';

void main() {
  DateTime at(int minute, [int second = 0]) =>
      DateTime.utc(2026, 12, 12, 10, minute, second);

  // An L: north from A to the corner M, then east to B. Each side is
  // drawn with a point in the middle, as paths come with many points.
  const a = GeoPoint(51.40, 7.20);
  const m = GeoPoint(51.42, 7.20);
  const b = GeoPoint(51.42, 7.24);
  const path = [a, GeoPoint(51.41, 7.20), m, GeoPoint(51.42, 7.22), b];

  RunStop stop(
    String id,
    GeoPoint? position, {
    DateTime? arrives,
    DateTime? leaves,
  }) => RunStop(
    id: id,
    name: id,
    position: position,
    arrivalPlanned: arrives,
    departurePlanned: leaves,
  );

  // Z (before the user boards), A (boards), M, B (gets off).
  final run = VehicleRun([
    stop('Z', const GeoPoint(51.38, 7.20), leaves: at(-10)),
    stop('A', a, arrives: at(0), leaves: at(0)),
    stop('M', m, arrives: at(10), leaves: at(10)),
    stop('B', b, arrives: at(20)),
  ]);
  const on = (board: 1, alight: 3);

  void expectNear(GeoPoint? actual, GeoPoint expected) {
    expect(actual, isNotNull);
    expect(actual!.latitude, closeTo(expected.latitude, 1e-6));
    expect(actual.longitude, closeTo(expected.longitude, 1e-6));
  }

  group('splitRidePath', () {
    test('before the vehicle reaches the boarding stop, all of the ride is '
        'ahead and the vehicle is not on it', () {
      final split = splitRidePath(path, run, on, at(-5))!;
      expect(split.covered, isEmpty);
      expect(split.ahead, path);
      expect(split.vehicle, isNull);
    });

    test('between two stops, the vehicle is as far along the path as the '
        'time has passed', () {
      // Stands at A during 10:00, so leaves at 10:01; at M at 10:10:
      // halfway at 10:05:30.
      final split = splitRidePath(path, run, on, at(5, 30))!;
      expectNear(split.vehicle, const GeoPoint(51.41, 7.20));
      expect(split.covered.first, a);
      expect(split.covered.last, split.vehicle);
      expect(split.ahead.first, split.vehicle);
      expect(split.ahead.last, b);
    });

    test('the second part of the ride follows the path around the corner, '
        'not a straight line', () {
      // Leaves M at 10:11 (stands there during the minute), at B at 10:20.
      final split = splitRidePath(path, run, on, at(15, 30))!;
      expectNear(split.vehicle, const GeoPoint(51.42, 7.22));
      expect(split.covered, contains(m));
      expect(split.ahead, isNot(contains(m)));
    });

    test('standing at a stop, the vehicle is at the stop on the path', () {
      final split = splitRidePath(path, run, on, at(10, 30))!;
      expectNear(split.vehicle, m);
    });

    test('after the stop to get off, all of the ride is covered', () {
      final split = splitRidePath(path, run, on, at(25))!;
      expect(split.covered, path);
      expect(split.ahead, isEmpty);
    });

    test('a stop the vehicle is placed by is put on the nearest point of '
        'the path, even off it', () {
      final offPath = VehicleRun([
        stop('A', a, leaves: at(0)),
        // A little east of the corner, as stop points often are.
        stop(
          'M',
          const GeoPoint(51.42, 7.201),
          arrives: at(10),
          leaves: at(10),
        ),
        stop('B', b, arrives: at(20)),
      ]);
      final split = splitRidePath(path, offPath, (
        board: 0,
        alight: 2,
      ), at(10, 30))!;
      expectNear(split.vehicle, const GeoPoint(51.42, 7.201));
    });

    test('a line that passes a place twice is not put back', () {
      // Out north and back south on the same street; the stop C on the
      // way back lies where the way out passed.
      const out = [
        GeoPoint(51.40, 7.20),
        GeoPoint(51.41, 7.20),
        GeoPoint(51.42, 7.20),
        GeoPoint(51.42, 7.2001),
        GeoPoint(51.41, 7.2001),
        GeoPoint(51.40, 7.2001),
      ];
      final back = VehicleRun([
        stop('A', out.first, leaves: at(0)),
        stop('N', out[2], arrives: at(10), leaves: at(10)),
        stop('C', out[4], arrives: at(20), leaves: at(20)),
        stop('E', out.last, arrives: at(30)),
      ]);
      final split = splitRidePath(out, back, (
        board: 0,
        alight: 3,
      ), at(20, 30))!;
      // At C on the way back: the way out and the top are covered.
      expectNear(split.vehicle, out[4]);
      expect(split.covered, containsAll([out[1], out[2], out[3]]));
    });

    test('without the position of a stop it needs, it gives up', () {
      final noPosition = VehicleRun([
        stop('A', a, leaves: at(0)),
        stop('M', null, arrives: at(10), leaves: at(10)),
        stop('B', b, arrives: at(20)),
      ]);
      expect(
        splitRidePath(path, noPosition, (board: 0, alight: 2), at(5)),
        isNull,
      );
    });

    test('without a path, it gives up', () {
      expect(splitRidePath(const [a], run, on, at(5)), isNull);
    });
  });

  group('rideOnRun', () {
    TransitLeg ride(String from, String to) => TransitLeg(
      line: 'RE1',
      direction: 'Aachen',
      origin: TripStop(name: from, plannedTime: at(0)),
      destination: TripStop(name: to, plannedTime: at(20)),
      originId: StopRef(from),
      destinationId: StopRef(to),
    );

    test('finds where the user boards and gets off', () {
      expect(rideOnRun(ride('A', 'B'), run), (board: 1, alight: 3));
    });

    test('a ride the run does not contain as expected is not found', () {
      expect(rideOnRun(ride('B', 'A'), run), isNull);
      expect(rideOnRun(ride('A', 'X'), run), isNull);
    });
  });

  group('rideProgressOf', () {
    test('on the way to the boarding stop', () {
      expect(rideProgressOf(run, on, at(-5)), isA<RideNotReached>());
    });

    test('standing at the boarding stop: nothing passed yet, next is M', () {
      final progress = rideProgressOf(run, on, at(0, 30)) as RideUnderway;
      expect(progress.stopsPassed, 0);
      expect(progress.stopsTotal, 2);
      expect(progress.next.name, 'M');
      // 10:00 to 10:20, as the timetable shows them.
      expect(progress.total, const Duration(minutes: 20));
    });

    test('between M and B: one of two stops passed, next is B', () {
      final progress = rideProgressOf(run, on, at(15)) as RideUnderway;
      expect(progress.stopsPassed, 1);
      expect(progress.next.name, 'B');
      expect(progress.done, const Duration(minutes: 15));
    });

    test('at the stop to get off and after it, the ride has arrived', () {
      expect(rideProgressOf(run, on, at(20)), isA<RideArrived>());
      expect(rideProgressOf(run, on, at(30)), isA<RideArrived>());
    });
  });
}
