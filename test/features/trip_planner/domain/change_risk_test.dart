import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/features/trip_planner/domain/change_risk.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';

import '../../../helpers/fake_trip_repository.dart';

DateTime _utc(int hour, int minute) => DateTime.utc(2026, 11, 2, hour, minute);

TransitLeg _ride(
  String line,
  DateTime from,
  DateTime to, {
  List<WalkStep> transferSteps = const [],
}) => TransitLeg(
  line: line,
  direction: 'Somewhere',
  origin: TripStop(name: '$line start', plannedTime: from),
  destination: TripStop(name: '$line end', plannedTime: to),
  transferSteps: transferSteps,
);

void main() {
  group('changesOf', () {
    test('a direct trip has no changes', () {
      expect(changesOf(directS1), isEmpty);
    });

    test('counts the walk in between; no time to spare is short', () {
      final [change] = changesOf(withWalk);
      expect(change.from.line, 'U35');
      expect(change.to.line, '339');
      expect(change.gap, const Duration(minutes: 4));
      expect(change.walking, const Duration(minutes: 4));
      expect(change.spare, Duration.zero);
      expect(change.risk, ChangeRisk.short);
    });

    test('a live delay that leaves less time than the walk is at risk', () {
      final [change] = changesOf(
        withWalk,
        arrivalOf: (ride) => ride.line == 'U35' ? _utc(7, 33) : null,
      );
      expect(change.arrival, _utc(7, 33));
      expect(change.gap, const Duration(minutes: 2));
      expect(change.spare, const Duration(minutes: -2));
      expect(change.risk, ChangeRisk.atRisk);
    });

    test('a later live departure of the next ride makes up for it', () {
      final [change] = changesOf(
        withWalk,
        arrivalOf: (ride) => _utc(7, 33),
        departureOf: (ride) => _utc(7, 41),
      );
      expect(change.gap, const Duration(minutes: 8));
      expect(change.risk, ChangeRisk.ok);
    });

    test('a change inside a station walks the way on the ride before', () {
      final journey = Journey([
        _ride(
          'RE1',
          _utc(8, 0),
          _utc(8, 10),
          transferSteps: const [
            WalkStep(
              turn: WalkTurn.straight,
              distanceMeters: 100,
              duration: Duration(seconds: 90),
            ),
            WalkStep(
              turn: WalkTurn.left,
              distanceMeters: 50,
              duration: Duration(seconds: 45),
            ),
          ],
        ),
        _ride('S1', _utc(8, 12), _utc(8, 30)),
      ]);
      final [change] = changesOf(journey);
      expect(change.walking, const Duration(seconds: 135));
      expect(change.risk, ChangeRisk.atRisk);
    });

    test('one change between every two rides, in order', () {
      final journey = Journey([
        _ride('A', _utc(8, 0), _utc(8, 10)),
        _ride('B', _utc(8, 20), _utc(8, 30)),
        _ride('C', _utc(8, 31), _utc(8, 40)),
      ]);
      final changes = changesOf(journey);
      expect(
        [for (final c in changes) '${c.from.line}>${c.to.line}'],
        ['A>B', 'B>C'],
      );
      expect(
        [for (final c in changes) c.risk],
        [ChangeRisk.ok, ChangeRisk.short],
      );
    });

    test('the next ride leaving before this one arrives is at risk', () {
      final journey = Journey([
        _ride('A', _utc(8, 0), _utc(8, 10)),
        _ride('B', _utc(8, 15), _utc(8, 30)),
      ]);
      final [change] = changesOf(
        journey,
        arrivalOf: (ride) => ride.line == 'A' ? _utc(8, 17) : null,
      );
      expect(change.gap.isNegative, isTrue);
      expect(change.risk, ChangeRisk.atRisk);
    });
  });
}
