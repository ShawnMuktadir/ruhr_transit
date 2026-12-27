import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_state.dart';

import '../../../helpers/fake_stop_repository.dart';
import '../../../helpers/fake_trip_repository.dart';

void main() {
  group('TripFormCubit', () {
    final now = DateTime(2026, 11, 2, 8);
    late TripFormCubit cubit;

    setUp(() => cubit = TripFormCubit(now: () => now));
    tearDown(() => cubit.close());

    test('can search only with two different stops', () {
      expect(cubit.state.query, isNull);

      cubit.setFrom(bochumHbf);
      expect(cubit.state.query, isNull);

      cubit.setTo(bochumHbf);
      expect(cubit.state.isSameStop, isTrue);
      expect(cubit.state.query, isNull);

      cubit.setTo(dortmundHbf);
      expect(cubit.state.isSameStop, isFalse);
      expect(cubit.state.query?.from, bochumHbf);
      expect(cubit.state.query?.to, dortmundHbf);
      expect(cubit.state.query?.time, isA<LeaveNow>());
    });

    test('swap exchanges start and destination', () {
      cubit
        ..setFrom(bochumHbf)
        ..setTo(dortmundHbf)
        ..swap();

      expect(cubit.state.from, dortmundHbf);
      expect(cubit.state.to, bochumHbf);
    });

    test('a stop on the way: kept on swap, never an end, removable', () {
      cubit
        ..setFrom(bochumHbf)
        ..setTo(dortmundHbf)
        ..setVia(kortumstr10);
      expect(cubit.state.query?.via, kortumstr10);

      cubit.swap();
      expect(cubit.state.from, dortmundHbf);
      expect(cubit.state.via, kortumstr10);

      cubit.setVia(dortmundHbf);
      expect(cubit.state.isViaAnEnd, isTrue);
      expect(cubit.state.query, isNull);

      cubit.clearVia();
      expect(cubit.state.via, isNull);
      expect(cubit.state.query?.via, isNull);
      expect(cubit.state.query?.to, bochumHbf);
    });

    test('edit keeps the stop on the way', () {
      cubit.edit(
        const TripQuery(
          from: bochumHbf,
          to: dortmundHbf,
          via: kortumstr10,
          time: LeaveNow(),
        ),
      );
      expect(cubit.state.via, kortumstr10);
      expect(cubit.state.query?.via, kortumstr10);
      expect(cubit.state.query?.withTime(const LeaveNow()).via, kortumstr10);
    });

    test('edit puts a whole search back, keeping "current location"', () {
      cubit.setFromHere(bochumHbf);
      final query = TripQuery(
        from: dortmundHbf,
        to: bochumHbf,
        time: ArriveBy(DateTime(2026, 11, 2, 9)),
      );
      cubit.edit(query);

      expect(cubit.state.from, dortmundHbf);
      expect(cubit.state.to, bochumHbf);
      expect(cubit.state.time, isA<ArriveBy>());
      expect(cubit.state.here, bochumHbf);
    });

    test('depart and arrive start from now and keep a chosen time', () {
      cubit.departAt();
      expect(
        cubit.state.time,
        isA<DepartAt>().having((t) => t.time, 'time', now),
      );

      final evening = DateTime(2026, 11, 2, 18, 30);
      cubit
        ..departAt(evening)
        ..arriveBy();
      expect(
        cubit.state.time,
        isA<ArriveBy>().having((t) => t.time, 'time', evening),
      );

      cubit.leaveNow();
      expect(cubit.state.time, isA<LeaveNow>());
    });

    test('changing the time keeps the stops', () {
      cubit
        ..setFrom(bochumHbf)
        ..setTo(dortmundHbf)
        ..arriveBy();

      expect(cubit.state.query?.time, isA<ArriveBy>());
    });
  });

  group('TripResultsCubit', () {
    /// A one-leg journey leaving [minute] minutes after 07:30.
    Journey ride(int minute) => Journey([
      TransitLeg(
        line: 'RE$minute',
        direction: 'Dortmund',
        origin: TripStop(
          name: 'Bochum Hbf',
          plannedTime: DateTime.utc(
            2026,
            11,
            2,
            7,
            30,
          ).add(Duration(minutes: minute)),
        ),
        destination: TripStop(
          name: 'Dortmund Hbf',
          plannedTime: DateTime.utc(
            2026,
            11,
            2,
            7,
            45,
          ).add(Duration(minutes: minute)),
        ),
      ),
    ]);

    const query = TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow());
    late FakeTripRepository repository;
    late TripResultsCubit cubit;

    // Before every sample journey leaves.
    var now = DateTime.utc(2026, 11, 2, 7);

    setUp(() {
      now = DateTime.utc(2026, 11, 2, 7);
      repository = FakeTripRepository();
      cubit = TripResultsCubit(repository, query, now: () => now);
    });
    tearDown(() => cubit.close());

    test('loads the journeys for the query', () async {
      await cubit.load();

      expect(repository.queries.first, query);
      expect(
        cubit.state,
        isA<TripResultsLoaded>().having((s) => s.journeys, 'journeys', [
          directS1,
          withWalk,
        ]),
      );
    });

    test('leaving now drops journeys that already left', () async {
      // directS1 leaves 07:17 as expected, withWalk 07:21.
      now = DateTime.utc(2026, 11, 2, 7, 19);

      await cubit.load();

      expect(
        cubit.state,
        isA<TripResultsLoaded>().having((s) => s.journeys, 'journeys', [
          withWalk,
        ]),
      );
    });

    test('a journey leaving a minute ago is still shown', () async {
      now = DateTime.utc(2026, 11, 2, 7, 18);

      await cubit.load();

      expect((cubit.state as TripResultsLoaded).journeys, hasLength(2));
    });

    test('a chosen departure time keeps the journeys after it', () async {
      // Looking back on purpose: both leave after 07:00, though now is
      // later.
      now = DateTime.utc(2026, 11, 2, 9);
      cubit = TripResultsCubit(
        repository,
        query.withTime(DepartAt(DateTime.utc(2026, 11, 2, 7))),
        now: () => now,
      );

      await cubit.load();

      expect((cubit.state as TripResultsLoaded).journeys, hasLength(2));
    });

    test('a chosen departure time drops journeys leaving before it', () async {
      // Seen live: asked for 8:50 tomorrow, EFA also sent a Flixtrain that
      // had left at 15:01 today. directS1 leaves 07:17, withWalk 07:21.
      cubit = TripResultsCubit(
        repository,
        query.withTime(DepartAt(DateTime.utc(2026, 11, 2, 7, 19))),
        now: () => now,
      );

      await cubit.load();

      expect(
        cubit.state,
        isA<TripResultsLoaded>().having((s) => s.journeys, 'journeys', [
          withWalk,
        ]),
      );
    });

    test('arriving by a later time drops journeys that already left', () async {
      now = DateTime.utc(2026, 11, 2, 7, 19);
      cubit = TripResultsCubit(
        repository,
        query.withTime(ArriveBy(DateTime.utc(2026, 11, 2, 8))),
        now: () => now,
      );

      await cubit.load();

      expect(
        cubit.state,
        isA<TripResultsLoaded>().having((s) => s.journeys, 'journeys', [
          withWalk,
        ]),
      );
    });

    test('arriving by a past time keeps every journey', () async {
      now = DateTime.utc(2026, 11, 2, 9);
      cubit = TripResultsCubit(
        repository,
        query.withTime(ArriveBy(DateTime.utc(2026, 11, 2, 8))),
        now: () => now,
      );

      await cubit.load();

      expect((cubit.state as TripResultsLoaded).journeys, hasLength(2));
    });

    test('nothing found: searching an hour later or earlier', () async {
      // Seen live: Sunday 08:00 found nothing, the first bus left 09:54.
      final at8 = DateTime(2026, 11, 22, 8);
      cubit = TripResultsCubit(
        repository,
        query.withTime(DepartAt(at8)),
        now: () => now,
      );
      // The first request after it; more may follow to fill the list.
      var asked = repository.queries.length;
      await cubit.searchShifted();
      expect(
        (repository.queries[asked].time as DepartAt).time,
        DateTime(2026, 11, 22, 9),
      );

      cubit = TripResultsCubit(
        repository,
        query.withTime(ArriveBy(at8)),
        now: () => now,
      );
      asked = repository.queries.length;
      await cubit.searchShifted();
      expect(
        (repository.queries[asked].time as ArriveBy).time,
        DateTime(2026, 11, 22, 7),
      );

      // Leaving now becomes an hour from now.
      await cubit.close();
      cubit = TripResultsCubit(repository, query, now: () => now);
      asked = repository.queries.length;
      await cubit.searchShifted();
      expect(
        (repository.queries[asked].time as DepartAt).time,
        now.toLocal().add(const Duration(hours: 1)),
      );
      expect(cubit.query.time, isA<DepartAt>());
    });

    test('no journeys is loaded, not an error', () async {
      repository.replies = [const Ok([])];

      await cubit.load();

      expect(
        cubit.state,
        isA<TripResultsLoaded>().having((s) => s.journeys, 'journeys', isEmpty),
      );
    });

    test('a failure shows the error; retry loads again', () async {
      repository.replies = [
        const Err(NetworkFailure()),
        Ok([directS1]),
      ];

      await cubit.load();
      expect(cubit.state, isA<TripResultsFailed>());

      await cubit.load();
      expect(cubit.state, isA<TripResultsLoaded>());
    });

    test(
      'fills up with later trips, a minute after the last departure',
      () async {
        repository.replies = [
          Ok([directS1, withWalk]),
          // EFA may send a journey again; it is shown once.
          Ok([withWalk, laterRe11]),
        ];
        await cubit.load();

        final laterQuery = repository.queries[1];
        expect(laterQuery.from, bochumHbf);
        expect(
          laterQuery.time,
          isA<DepartAt>().having(
            (t) => t.time,
            'time',
            withWalk.departure.time.toLocal().add(const Duration(minutes: 1)),
          ),
        );
        expect(
          cubit.state,
          isA<TripResultsLoaded>()
              .having((s) => s.journeys, 'journeys', [
                directS1,
                withWalk,
                laterRe11,
              ])
              .having((s) => s.isLoadingLater, 'isLoadingLater', isFalse),
        );
        // The third answer brought nothing new, so it stopped there.
        expect(repository.queries, hasLength(3));
      },
    );

    test('shows the first trips while filling up', () async {
      repository.replies = [
        Ok([directS1]),
      ];
      // The second request, the automatic fill, waits until completed.
      final fill = Completer<Result<List<Journey>>>();
      var calls = 0;
      repository.onQuery = () {
        if (++calls == 2) repository.pending = fill;
      };

      final load = cubit.load();
      await pumpEventQueue();
      expect(
        cubit.state,
        isA<TripResultsLoaded>()
            .having((s) => s.journeys, 'journeys', [directS1])
            .having((s) => s.isLoadingLater, 'isLoadingLater', isTrue),
      );

      repository
        ..onQuery = null
        ..pending = null;
      fill.complete(Ok([withWalk]));
      await load;
      expect((cubit.state as TripResultsLoaded).journeys, [directS1, withWalk]);
    });

    test('stops at five trips', () async {
      repository.replies = [
        Ok([ride(10), ride(20), ride(30)]),
        Ok([ride(40), ride(50), ride(60)]),
      ];
      await cubit.load();

      expect((cubit.state as TripResultsLoaded).journeys, hasLength(6));
      expect(repository.queries, hasLength(2));
    });

    test('asks at most three more times', () async {
      var minute = 10;
      repository.replies = [
        Ok([ride(minute)]),
      ];
      repository.onQuery = () {
        minute += 10;
        repository.replies = [
          Ok([ride(minute)]),
        ];
      };
      await cubit.load();

      expect(repository.queries, hasLength(4));
      expect((cubit.state as TripResultsLoaded).journeys, hasLength(4));
    });

    group('leaving NRW', () {
      late TripResultsCubit outside;

      setUp(() {
        repository.replies = [
          Ok([directS1]),
          Ok([withWalk]),
        ];
        outside = TripResultsCubit(
          repository,
          const TripQuery(from: berlinHbf, to: passauHbf, time: LeaveNow()),
          now: () => now,
        );
      });
      tearDown(() => outside.close());

      test('asks only once, as each request can take minutes', () async {
        await outside.load();
        expect(repository.queries, hasLength(1));
        expect((outside.state as TripResultsLoaded).journeys, [directS1]);
      });

      test('later trips can still be asked for', () async {
        await outside.load();
        await outside.loadLater();
        expect(repository.queries, hasLength(2));
        expect((outside.state as TripResultsLoaded).journeys, hasLength(2));
      });
    });

    test('a failure while filling up keeps the list quietly', () async {
      repository.replies = [
        Ok([directS1]),
        const Err(TimeoutFailure()),
      ];
      await cubit.load();

      expect(
        cubit.state,
        isA<TripResultsLoaded>()
            .having((s) => s.journeys, 'journeys', [directS1])
            .having((s) => s.laterFailure, 'laterFailure', isNull),
      );
    });

    test('later trips drop the ones that have left', () async {
      // withWalk leaves 07:21; directS1 left at 07:17.
      now = DateTime.utc(2026, 11, 2, 7, 19);
      await cubit.load();

      expect((cubit.state as TripResultsLoaded).journeys, [withWalk]);
    });

    // Seen live 2026-11-29: ICE 548 at 16:27 twice, "timetable only" and
    // live with +6; the timetable copy claimed a train at 16:27.
    group('a train EFA sends twice', () {
      Journey ice({required bool live}) => Journey([
        TransitLeg(
          line: 'ICE 548',
          direction: 'Köln Hbf',
          origin: TripStop(
            name: 'Bochum Hbf',
            plannedTime: DateTime.utc(2026, 11, 2, 7, 40),
            estimatedTime: live ? DateTime.utc(2026, 11, 2, 7, 46) : null,
          ),
          destination: TripStop(
            name: 'Essen Hbf',
            plannedTime: DateTime.utc(2026, 11, 2, 7, 51),
            estimatedTime: live ? DateTime.utc(2026, 11, 2, 7, 57) : null,
          ),
          isRealtime: live,
        ),
      ]);

      test('shows it once, live, from one answer', () async {
        final timetable = ice(live: false);
        final live = ice(live: true);
        repository.replies = [
          Ok([directS1, timetable, live, laterRe11]),
        ];

        await cubit.load();

        expect((cubit.state as TripResultsLoaded).journeys, [
          directS1,
          live,
          laterRe11,
        ]);
      });

      test('a live copy from later trips replaces the timetable one', () async {
        final timetable = ice(live: false);
        final live = ice(live: true);
        repository.replies = [
          Ok([directS1, timetable]),
          Ok([live, laterRe11]),
          const Ok([]),
        ];

        await cubit.load();

        expect((cubit.state as TripResultsLoaded).journeys, [
          directS1,
          live,
          laterRe11,
        ]);
      });
    });

    test('failed later trips keep the list and report the failure', () async {
      repository.replies = [
        Ok([directS1]),
        // The automatic fill finds nothing new and stops.
        Ok([directS1]),
        const Err(TimeoutFailure()),
      ];
      await cubit.load();

      await cubit.loadLater();

      expect(
        cubit.state,
        isA<TripResultsLoaded>()
            .having((s) => s.journeys, 'journeys', [directS1])
            .having(
              (s) => s.laterFailure,
              'laterFailure',
              isA<TimeoutFailure>(),
            ),
      );
    });

    test('later trips run once at a time', () async {
      await cubit.load();
      final pending = repository.pending = Completer();

      final first = cubit.loadLater();
      final second = cubit.loadLater();
      pending.complete(Ok([laterRe11]));
      await Future.wait([first, second]);

      // The search, one automatic fill (nothing new), one later trips.
      expect(repository.queries, hasLength(3));
    });

    test('a cancelled request leaves the state to the newer one', () async {
      final pending = repository.pending = Completer();
      final load = cubit.load();

      pending.complete(const Err(CancelledFailure()));
      await load;

      expect(cubit.state, isA<TripResultsLoading>());
    });

    group('earlier trips', () {
      // 08:00 is ride(30); the clock is well before it.
      final eight = TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        time: DepartAt(DateTime.utc(2026, 11, 2, 8)),
      );
      late TripResultsCubit departAt;

      setUp(() {
        now = DateTime.utc(2026, 11, 2, 6);
        departAt = TripResultsCubit(repository, eight, now: () => now);
      });
      tearDown(() => departAt.close());

      TripResultsLoaded loaded() => departAt.state as TripResultsLoaded;

      /// ride(minute) is line RE<minute>; each call makes a new journey.
      List<String> lines() => [
        for (final journey in loaded().journeys)
          (journey.legs.single as TransitLeg).line,
      ];

      /// Loads ride(30) and ride(40); the automatic fill finds nothing.
      Future<void> search(List<Result<List<Journey>>> earlier) async {
        repository.replies = [
          Ok([ride(30), ride(40)]),
          const Ok([]),
          ...earlier,
        ];
        await departAt.load();
      }

      test('leaving now, they are the ones just missed', () async {
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          Ok([ride(-20)]),
        ];
        await cubit.load();

        expect(await cubit.loadEarlier(), 1);

        // RE-20 left at 07:10; the clock says 07:00 + 15 minutes.
        now = DateTime.utc(2026, 11, 2, 7, 15);
        final journeys = (cubit.state as TripResultsLoaded).journeys;
        expect(cubit.hasLeft(journeys.first), isTrue);
        expect(cubit.hasLeft(withWalk), isFalse);
      });

      test('arrive a minute before the first one and go on top', () async {
        await search([
          Ok([ride(10), ride(0), ride(30)]),
        ]);

        expect(await departAt.loadEarlier(), 2);

        // ride(30) arrives 08:15.
        expect(
          repository.queries.last.time,
          isA<ArriveBy>().having(
            (t) => t.time.toUtc(),
            'time',
            DateTime.utc(2026, 11, 2, 8, 14),
          ),
        );
        expect(lines(), ['RE0', 'RE10', 'RE30', 'RE40']);
        expect(loaded().earlierCount, 2);
        expect(loaded().noEarlier, isFalse);
      });

      test('can be asked for again, further back each time', () async {
        await search([
          Ok([ride(20)]),
          Ok([ride(5)]),
        ]);

        await departAt.loadEarlier();
        await departAt.loadEarlier();

        // ride(20) arrives 08:05.
        expect(
          repository.queries.last.time,
          isA<ArriveBy>().having(
            (t) => t.time.toUtc(),
            'time',
            DateTime.utc(2026, 11, 2, 8, 4),
          ),
        );
        expect(lines(), ['RE5', 'RE20', 'RE30', 'RE40']);
        expect(loaded().earlierCount, 2);
      });

      test('keep those that have left, which are marked', () async {
        await search([
          Ok([ride(0)]),
        ]);
        // ride(0) left at 07:30.
        now = DateTime.utc(2026, 11, 2, 7, 35);

        expect(await departAt.loadEarlier(), 1);

        expect(lines(), ['RE0', 'RE30', 'RE40']);
        expect(departAt.hasLeft(loaded().journeys.first), isTrue);
      });

      test('say when VRR has nothing more before them', () async {
        await search([
          Ok([ride(30)]),
        ]);

        expect(await departAt.loadEarlier(), 0);

        expect(lines(), ['RE30', 'RE40']);
        expect(loaded().noEarlier, isTrue);
      });

      test('leave out a faster one leaving after the first one', () async {
        await search([
          Ok([ride(10), ride(35)]),
        ]);

        await departAt.loadEarlier();

        expect(lines(), ['RE10', 'RE30', 'RE40']);
      });

      test('a failure keeps the list and can be retried', () async {
        await search([
          const Err(NetworkFailure()),
          Ok([ride(10)]),
        ]);

        await departAt.loadEarlier();
        expect(loaded().earlierFailure, isA<NetworkFailure>());
        expect(loaded().isLoadingEarlier, isFalse);
        expect(lines(), ['RE30', 'RE40']);

        await departAt.loadEarlier();
        expect(lines(), ['RE10', 'RE30', 'RE40']);
        expect(loaded().earlierFailure, isNull);
      });

      test('wait while later trips load, and the other way round', () async {
        await search([]);
        final asked = repository.queries.length;
        final pending = repository.pending = Completer();

        final later = departAt.loadLater();
        expect(await departAt.loadEarlier(), 0);
        pending.complete(const Ok([]));
        await later;

        expect(repository.queries, hasLength(asked + 1));
      });
    });

    group('results left open', () {
      // Seen on the phone 2026-11-30: coming back after 10 minutes on a
      // bad connection replaced the list with a full-page error.
      test('a failed search on return keeps the list and says why', () async {
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          const Err(NetworkFailure()),
        ];
        await cubit.load();
        final fetchedAt = (cubit.state as TripResultsLoaded).fetchedAt;

        now = now.add(const Duration(minutes: 10));
        await cubit.revisited();

        final state = cubit.state as TripResultsLoaded;
        expect(state.journeys, [directS1, withWalk]);
        expect(state.fetchedAt, fetchedAt);
        expect(state.refreshFailure, isA<NetworkFailure>());
      });

      test('a trip opens as it was when the new search fails', () async {
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          const Err(TimeoutFailure()),
        ];
        await cubit.load();
        now = now.add(const Duration(minutes: 6));

        expect(await cubit.current(withWalk), same(withWalk));
      });

      test('are searched again on return once outdated', () async {
        await cubit.load();
        final asked = repository.queries.length;

        now = now.add(const Duration(minutes: 4));
        await cubit.revisited();
        expect(repository.queries, hasLength(asked));

        // The next morning.
        now = now.add(const Duration(hours: 10));
        await cubit.revisited();
        expect(repository.queries.length, greaterThan(asked));
        expect((cubit.state as TripResultsLoaded).fetchedAt, now);
      });

      test('a trip opens as it is while the results are fresh', () async {
        await cubit.load();
        final asked = repository.queries.length;

        expect(await cubit.current(withWalk), same(withWalk));
        expect(repository.queries, hasLength(asked));
      });

      test('a trip from outdated results opens from a new search', () async {
        final live = Journey([
          for (final leg in withWalk.legs)
            if (leg case final TransitLeg ride)
              TransitLeg(
                line: ride.line,
                direction: ride.direction,
                origin: TripStop(
                  name: ride.origin.name,
                  plannedTime: ride.origin.plannedTime,
                  estimatedTime: ride.origin.plannedTime.add(
                    const Duration(minutes: 4),
                  ),
                ),
                destination: ride.destination,
              )
            else
              leg,
        ]);
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          Ok([directS1, live]),
          const Ok([]),
        ];
        await cubit.load();
        now = now.add(const Duration(minutes: 6));

        expect(await cubit.current(withWalk), same(live));
      });

      test('a trip the new search no longer has gives nothing', () async {
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          Ok([laterRe11]),
          const Ok([]),
        ];
        await cubit.load();
        // directS1 has left by now.
        now = DateTime.utc(2026, 11, 2, 7, 25);

        expect(await cubit.current(directS1), isNull);
      });
    });

    test('later trips the user asked for say when there are none', () async {
      repository.replies = [
        Ok([directS1]),
        // The automatic fill finds nothing new: no note for that.
        Ok([directS1]),
      ];
      await cubit.load();
      expect((cubit.state as TripResultsLoaded).noLater, isFalse);

      await cubit.loadLater();

      expect((cubit.state as TripResultsLoaded).noLater, isTrue);
    });

    test('results after the page closed are ignored', () async {
      final pending = repository.pending = Completer<Result<List<Journey>>>();
      final load = cubit.load();
      await cubit.close();

      pending.complete(Ok([directS1]));
      await load;

      expect(cubit.state, isA<TripResultsLoading>());
    });
  });
}
