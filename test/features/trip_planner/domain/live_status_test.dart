import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/live_status.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';

/// A ride from [departs] to [arrives] (UTC), optionally late by [delay].
TransitLeg _ride(
  DateTime departs,
  DateTime arrives, {
  Duration delay = Duration.zero,
  bool withRun = true,
}) => TransitLeg(
  line: 'RE1',
  direction: 'Hamm (Westf.) Hbf',
  origin: TripStop(
    name: 'Bochum Hbf',
    plannedTime: departs,
    estimatedTime: delay == Duration.zero ? null : departs.add(delay),
  ),
  destination: TripStop(
    name: 'Kamen',
    plannedTime: arrives,
    estimatedTime: delay == Duration.zero ? null : arrives.add(delay),
  ),
  runKey: withRun
      ? RunKey(
          lineId: 'ddb:90RE1: :R:j26',
          tripCode: '944',
          stopId: 'de:05911:5194',
          plannedDeparture: departs,
        )
      : null,
);

void main() {
  group('liveStatusOf', () {
    // 05:03 to 05:29 German time (CET) on 1 December.
    final departs = DateTime.utc(2026, 12, 1, 4, 3);
    final arrives = DateTime.utc(2026, 12, 1, 4, 29);
    final ride = _ride(departs, arrives);

    LiveStatus at(DateTime now, [TransitLeg? leg]) =>
        liveStatusOf(leg ?? ride, now);

    test('upcoming until 30 minutes before departure', () {
      expect(
        at(departs.subtract(const Duration(hours: 5))),
        LiveStatus.upcoming,
      );
      expect(
        at(departs.subtract(const Duration(minutes: 31))),
        LiveStatus.upcoming,
      );
      expect(at(departs.subtract(liveFrom)), LiveStatus.live);
    });

    test('live during the ride', () {
      expect(at(departs), LiveStatus.live);
      expect(at(departs.add(const Duration(minutes: 13))), LiveStatus.live);
      expect(at(arrives), LiveStatus.live);
    });

    test('ended 10 minutes after arrival', () {
      expect(at(arrives.add(liveUntil)), LiveStatus.live);
      expect(at(arrives.add(const Duration(minutes: 11))), LiveStatus.ended);
    });

    test('a delayed ride stays live until it really arrives', () {
      final late = _ride(departs, arrives, delay: const Duration(minutes: 20));

      // 15 minutes after the planned arrival, 5 before the real one.
      expect(
        at(arrives.add(const Duration(minutes: 15)), late),
        LiveStatus.live,
      );
      // 31 minutes before the planned departure is 51 before the real one.
      expect(
        at(departs.subtract(const Duration(minutes: 31)), late),
        LiveStatus.upcoming,
      );
    });

    test('the same ride yesterday has ended, not started', () {
      // The trip searched one day ago, looked at now at the same clock time.
      final yesterday = _ride(
        departs.subtract(const Duration(days: 1)),
        arrives.subtract(const Duration(days: 1)),
      );

      expect(at(departs, yesterday), LiveStatus.ended);
    });

    test('a ride across midnight is live on both sides of it', () {
      // 23:50 to 00:20 German time.
      final night = _ride(
        DateTime.utc(2026, 11, 30, 22, 50),
        DateTime.utc(2026, 11, 30, 23, 20),
      );

      expect(at(DateTime.utc(2026, 11, 30, 22, 55), night), LiveStatus.live);
      // 00:05 on the next calendar day.
      expect(at(DateTime.utc(2026, 11, 30, 23, 5), night), LiveStatus.live);
      expect(at(DateTime.utc(2026, 11, 30, 23, 31), night), LiveStatus.ended);
    });

    test('a ride across the change to summer time is judged by the clock', () {
      // 29 March 2026: 01:50 CET to 03:20 CEST, 30 minutes in real time.
      final dst = _ride(
        DateTime.utc(2026, 3, 29, 0, 50),
        DateTime.utc(2026, 3, 29, 1, 20),
      );

      expect(at(DateTime.utc(2026, 3, 29, 1, 10), dst), LiveStatus.live);
      expect(at(DateTime.utc(2026, 3, 29, 1, 31), dst), LiveStatus.ended);
    });

    test('a ride across the change to winter time is judged by the clock', () {
      // 25 October 2026: 02:40 CEST to 02:10 CET, 30 minutes in real time,
      // though the clock shows an arrival before the departure.
      final dst = _ride(
        DateTime.utc(2026, 10, 25, 0, 40),
        DateTime.utc(2026, 10, 25, 1, 10),
      );

      expect(at(DateTime.utc(2026, 10, 25, 0, 55), dst), LiveStatus.live);
      expect(at(DateTime.utc(2026, 10, 25, 1, 21), dst), LiveStatus.ended);
    });

    test('without a way to ask VRR for the run it is unavailable', () {
      expect(
        at(departs, _ride(departs, arrives, withRun: false)),
        LiveStatus.unavailable,
      );
    });
  });

  group('isOutdated', () {
    final fetched = DateTime.utc(2026, 11, 30, 21);

    test('fresh for 5 minutes', () {
      expect(isOutdated(fetched, fetched), isFalse);
      expect(
        isOutdated(
          fetched,
          fetched.add(const Duration(minutes: 4, seconds: 59)),
        ),
        isFalse,
      );
      expect(isOutdated(fetched, fetched.add(resultsMaxAge)), isTrue);
    });

    test('a search from yesterday is outdated', () {
      expect(isOutdated(fetched, fetched.add(const Duration(days: 1))), isTrue);
    });

    test('a clock set back since is outdated, as the age is unknown', () {
      expect(
        isOutdated(fetched, fetched.subtract(const Duration(minutes: 1))),
        isTrue,
      );
    });
  });
}
