import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/domain/transport_mode.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/reminders/data/reminder_repository_impl.dart';
import 'package:ruhr_transit/features/reminders/data/scheduled_reminder_alarms.dart';
import 'package:ruhr_transit/features/reminders/domain/reminder.dart';
import 'package:ruhr_transit/features/reminders/domain/reminder_worker.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_cubit.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_page.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_details_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/fake_favourite_journeys_repository.dart';
import '../../helpers/fake_reminders.dart';
import '../../helpers/fake_vehicle_run_repository.dart';

DateTime _utc(int hour, int minute) => DateTime.utc(2026, 11, 4, hour, minute);

/// The RE 1 from Dortmund at 08:00 over Bochum (08:10) and Wattenscheid
/// (08:16) to Essen, arriving 08:21.
TransitLeg _ride({List<TripStop>? between}) => TransitLeg(
  line: 'RE1',
  mode: TransportMode.train,
  direction: 'Aachen Hbf',
  origin: TripStop(name: 'Dortmund Hbf', plannedTime: _utc(8, 0)),
  destination: TripStop(
    name: 'Essen Hbf',
    plannedTime: _utc(8, 21),
    platform: '2',
  ),
  intermediateStops:
      between ??
      [
        TripStop(name: 'Bochum Hbf', plannedTime: _utc(8, 10)),
        TripStop(name: 'Bochum-Wattenscheid', plannedTime: _utc(8, 16)),
      ],
  runKey: RunKey(
    lineId: 'ddb:90RE1: :H:j26',
    tripCode: '10123',
    stopId: 'de:05913:24:1:1',
    plannedDeparture: _utc(8, 0),
  ),
  destinationId: const StopRef('de:05113:9289:2:2', parentId: 'de:05113:9289'),
);

Reminder _alert({String languageCode = 'de', TransitLeg? ride}) =>
    Reminder.forGetOff(
      ride ?? _ride(),
      id: 9,
      languageCode: languageCode,
      use24HourFormat: true,
    );

/// The run with Essen's arrival, late when [essen] is given.
VehicleRun _run({DateTime? essen}) => VehicleRun([
  RunStop(
    id: 'de:05913:24:1:1',
    name: 'Dortmund Hbf',
    departurePlanned: _utc(8, 0),
  ),
  RunStop(
    id: 'de:05113:9289:2:2',
    parentId: 'de:05113:9289',
    name: 'Essen Hbf',
    arrivalPlanned: _utc(8, 21),
    arrivalEstimated: essen,
  ),
], isRealtime: essen != null);

void main() {
  group('Reminder.forGetOff', () {
    test('comes when the vehicle leaves the stop before', () {
      final alert = _alert();
      expect(alert.kind, ReminderKind.getOff);
      expect(alert.stopName, 'Essen Hbf');
      expect(alert.lead, const Duration(minutes: 5));
      expect(alert.notifyAt, _utc(8, 16));
      expect(alert.originStopId, 'de:05113:9289:2:2');
    });

    test('2 minutes before arriving when no stop lies between', () {
      final alert = _alert(ride: _ride(between: const []));
      expect(alert.notifyAt, _utc(8, 19));
    });

    test('never more than 10 minutes ahead', () {
      final alert = _alert(
        ride: _ride(
          between: [TripStop(name: 'Bochum Hbf', plannedTime: _utc(8, 1))],
        ),
      );
      expect(alert.lead, Reminder.getOffMaxLead);
    });

    test('is told apart from the reminder to leave', () {
      expect(Reminder.keyOfGetOff(_ride()), startsWith('off|RE1|Essen Hbf|'));
    });
  });

  group('ReminderWorker, to get off', () {
    late FakeReminderRepository reminders;
    late FakeReminderAlarms alarms;
    late FakeReminderNotifier notifier;
    late FakeVehicleRunRepository runs;
    late DateTime now;

    setUp(() {
      reminders = FakeReminderRepository([_alert()]);
      alarms = FakeReminderAlarms();
      notifier = FakeReminderNotifier();
      runs = FakeVehicleRunRepository();
      now = _utc(8, 16);
    });

    ReminderWorker worker() => ReminderWorker(
      reminders: reminders,
      alarms: alarms,
      notifier: notifier,
      runs: runs,
      now: () => now,
    );

    test('on time: says to get off at the next stop', () async {
      runs.reply = Ok(_run());
      await worker().fire(9);

      final shown = notifier.shown.single;
      expect(shown.title, 'Nächster Halt: Essen Hbf, aussteigen');
      expect(shown.body, contains('RE1 kommt um'));
      expect(shown.body, contains('Gleis 2'));
      expect(reminders.saved, isEmpty);
    });

    test('late: waits for the late arrival, then says how late', () async {
      runs.reply = Ok(_run(essen: _utc(8, 27)));
      await worker().fire(9);

      expect(notifier.shown, isEmpty);
      expect(alarms.scheduled[9]?.$1, _utc(8, 22));

      now = _utc(8, 22);
      await worker().fire(9);
      expect(notifier.shown.single.body, contains('6 Min. später'));
    });

    test('offline, it still comes at the known time', () async {
      runs.reply = const Err(NetworkFailure());
      await worker().fire(9);
      expect(notifier.shown, hasLength(1));
    });

    test(
      'a ring line: watches the stop after boarding, not the start',
      () async {
        // The 390 leaves Hbf at 08:00, takes the user on at A (08:05) and
        // comes back to Hbf at 08:21, 3 min late.
        final ride = TransitLeg(
          line: '390',
          mode: TransportMode.bus,
          direction: 'Hbf',
          origin: TripStop(name: 'A', plannedTime: _utc(8, 5)),
          destination: TripStop(name: 'Hbf', plannedTime: _utc(8, 21)),
          intermediateStops: [TripStop(name: 'B', plannedTime: _utc(8, 15))],
          runKey: RunKey(
            lineId: 'vrr:390',
            tripCode: '7',
            stopId: 'A1',
            plannedDeparture: _utc(8, 5),
          ),
          destinationId: const StopRef('HBF1', parentId: 'HBF'),
        );
        reminders = FakeReminderRepository([
          Reminder.forGetOff(
            ride,
            id: 9,
            languageCode: 'en',
            use24HourFormat: true,
          ),
        ]);
        runs.reply = Ok(
          VehicleRun([
            RunStop(
              id: 'HBF1',
              parentId: 'HBF',
              name: 'Hbf',
              departurePlanned: _utc(8, 0),
            ),
            RunStop(
              id: 'A1',
              name: 'A',
              arrivalPlanned: _utc(8, 5),
              departurePlanned: _utc(8, 5),
            ),
            RunStop(
              id: 'B1',
              name: 'B',
              arrivalPlanned: _utc(8, 15),
              departurePlanned: _utc(8, 15),
            ),
            RunStop(
              id: 'HBF1',
              parentId: 'HBF',
              name: 'Hbf',
              arrivalPlanned: _utc(8, 21),
              arrivalEstimated: _utc(8, 24),
            ),
          ], isRealtime: true),
        );
        now = _utc(8, 15);
        await worker().fire(9);

        // Not dropped as past, but moved to the late arrival.
        expect(notifier.shown, isEmpty);
        expect(alarms.scheduled[9]?.$1, _utc(8, 18));
      },
    );
  });

  test('on iOS the notification itself is scheduled, written to get off', () {
    final reminders = FakeReminderRepository([_alert(languageCode: 'en')]);
    final notifier = FakeReminderNotifier();
    final alarms = ScheduledReminderAlarms(
      reminders,
      notifier,
      now: () => _utc(8, 0),
    );
    return alarms.schedule(9, _utc(8, 16), exact: true).then((_) {
      expect(notifier.shown.single.title, 'Next stop: Essen Hbf, get off');
      expect(notifier.shownAt.single, _utc(8, 16));
    });
  });

  group('ReminderRepositoryImpl', () {
    setUp(
      () => SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty(),
    );

    test('keeps an alert to get off as one', () async {
      final repository = ReminderRepositoryImpl(SharedPreferencesAsync());
      await repository.save([_alert()]);
      final read = (await repository.load()).single;
      expect(read.kind, ReminderKind.getOff);
      expect(read.notifyAt, _utc(8, 16));
      expect(read.originStopId, 'de:05113:9289:2:2');
    });

    test('reminders saved before alerts to get off are to leave', () async {
      final repository = ReminderRepositoryImpl(SharedPreferencesAsync());
      await repository.save([_alert()]);
      final stored = await SharedPreferencesAsync().getString(
        ReminderRepositoryImpl.storageKey,
      );
      final entry = (jsonDecode(stored!) as List).single as Map..remove('kind');
      await SharedPreferencesAsync().setString(
        ReminderRepositoryImpl.storageKey,
        jsonEncode([entry]),
      );
      expect((await repository.load()).single.kind, ReminderKind.leave);
    });
  });

  group('screens', () {
    late FakeReminderRepository reminders;
    late FakeReminderNotifier notifier;

    setUp(() {
      reminders = FakeReminderRepository();
      notifier = FakeReminderNotifier();
    });

    Widget app(Widget home, {DateTime? at}) => MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              FavouriteJourneysCubit(FakeFavouriteJourneysRepository()),
        ),
        BlocProvider(
          create: (_) => RemindersCubit(
            reminders,
            FakeReminderAlarms(),
            notifier,
            now: () => at ?? _utc(7, 0),
          ),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

    testWidgets('a ride in trip details sets and removes the alert', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            journey: Journey([_ride()]),
            runs: null,
            location: null,
          ),
        ),
      );
      await tester.pump();

      await tester.ensureVisible(find.text('Alert me before Essen Hbf'));
      await tester.tap(find.text('Alert me before Essen Hbf'));
      await tester.pumpAndSettle();

      expect(find.text('Alert before Essen Hbf is on'), findsOneWidget);
      expect(find.textContaining('the stop before'), findsOneWidget);
      expect(reminders.saved.single.kind, ReminderKind.getOff);

      await tester.tap(find.byTooltip('Turn off the alert'));
      await tester.pumpAndSettle();
      expect(find.text('Alert me before Essen Hbf'), findsOneWidget);
      expect(reminders.saved, isEmpty);
    });

    testWidgets('without on-time alarms it warns it may come after the stop', (
      tester,
    ) async {
      notifier = FakeReminderNotifier()..exact = false;
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            journey: Journey([_ride()]),
            runs: null,
            location: null,
          ),
        ),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Alert me before Essen Hbf'));
      await tester.tap(find.text('Alert me before Essen Hbf'));
      await tester.pumpAndSettle();
      expect(find.textContaining('maybe after your stop'), findsOneWidget);
      expect(find.text('On time'), findsOneWidget);
    });

    testWidgets('no alert once it is too late', (tester) async {
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            journey: Journey([_ride()]),
            runs: null,
            location: null,
          ),
          at: _utc(8, 17),
        ),
      );
      await tester.pump();
      expect(find.text('Alert me before Essen Hbf'), findsNothing);
    });

    testWidgets('the reminders list shows it as one to get off', (
      tester,
    ) async {
      reminders = FakeReminderRepository([_alert(languageCode: 'en')]);
      await tester.pumpWidget(app(const RemindersPage()));
      await tester.pumpAndSettle();
      expect(find.text('RE1: get off at Essen Hbf'), findsOneWidget);
      expect(find.byIcon(Icons.directions_walk), findsOneWidget);
    });
  });
}
