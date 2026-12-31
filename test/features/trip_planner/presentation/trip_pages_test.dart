import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/widgets/app_loader.dart';
import 'package:ruhr_transit/core/widgets/platform_chip.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/nearby_stops/domain/location_source.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_cubit.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/trip_planner/domain/current_location_finder.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_repository.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_details_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/stop_actions.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_page.dart';

import '../../../helpers/fake_favourite_journeys_repository.dart';
import '../../../helpers/fake_nearby_stops.dart';
import '../../../helpers/fake_settings.dart';
import '../../../helpers/fake_stop_repository.dart';
import '../../../helpers/fake_trip_repository.dart';
import '../../../helpers/fake_vehicle_run_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  late FakeTripRepository repository;

  setUp(() {
    repository = FakeTripRepository();
    getIt
      ..registerFactory<TripRepository>(() => repository)
      ..registerFactory<VehicleRunRepository>(FakeVehicleRunRepository.new);
  });
  tearDown(getIt.reset);

  // Above MaterialApp like in the app; the bookmark on every page reads it.
  Widget app(Widget home) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) =>
            FavouriteJourneysCubit(FakeFavouriteJourneysRepository()),
      ),
      BlocProvider(
        create: (_) =>
            ProfileCubit(FakeProfileRepository(), FakeAuthRepository()),
      ),
    ],
    // Times show in the device time zone; 24-hour format fixes the pattern.
    child: testApp(use24HourFormat: true, home: home),
  );

  String localTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }

  group('trip form', () {
    late List<String> pickerTitles;
    late List<Stop?> picks;

    Future<void> pumpForm(WidgetTester tester) async {
      pickerTitles = [];
      await tester.pumpWidget(
        app(
          BlocProvider(
            create: (_) => TripFormCubit(),
            child: TripFormView(
              pickStop: (context, {required title}) async {
                pickerTitles.add(title);
                return picks.removeAt(0);
              },
            ),
          ),
        ),
      );
    }

    FilledButton searchButton(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byType(FilledButton));

    testWidgets('adds a stop on the way and removes it again', (tester) async {
      picks = [bochumHbf, dortmundHbf, kortumstr10];
      await pumpForm(tester);
      await tester.tap(find.text('Choose start'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose destination'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Save journey'), findsOneWidget);
      final card = find.byType(Card).first;
      final height = tester.getSize(card).height;

      await tester.tap(find.byTooltip('Add a stop on the way'));
      await tester.pumpAndSettle();

      expect(pickerTitles.last, 'Choose a stop on the way');
      expect(find.text('Via'), findsOneWidget);
      expect(find.byTooltip('Add a stop on the way'), findsNothing);
      // Can be saved with the stop on the way.
      expect(find.byTooltip('Save journey'), findsOneWidget);
      final cubit = BlocProvider.of<TripFormCubit>(
        tester.element(find.byType(TripFormView)),
      );
      expect(cubit.state.query?.via, kortumstr10);
      expect(searchButton(tester).onPressed, isNotNull);

      await tester.tap(find.byTooltip('Remove the stop on the way'));
      await tester.pumpAndSettle();

      expect(find.text('Via'), findsNothing);
      expect(find.byTooltip('Add a stop on the way'), findsOneWidget);
      expect(cubit.state.query?.via, isNull);
      // Closed again, without a gap where it was.
      expect(tester.getSize(card).height, height);
    });

    testWidgets('picks both stops, swaps them and searches', (tester) async {
      picks = [bochumHbf, dortmundHbf];
      await pumpForm(tester);

      await tester.tap(find.text('Choose start'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose destination'));
      await tester.pumpAndSettle();

      expect(pickerTitles, ['Choose start', 'Choose destination']);
      expect(find.text('Bochum, Hbf'), findsOneWidget);
      expect(find.text('Dortmund, Hbf'), findsOneWidget);

      await tester.tap(find.byTooltip('Swap start and destination'));
      await tester.pump();
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();

      expect(find.byType(TripResultsPage), findsOneWidget);
      final query = repository.queries.single;
      expect(query.from, dortmundHbf);
      expect(query.to, bochumHbf);
      expect(query.time, isA<LeaveNow>());
    });

    group('current location', () {
      late FakeLocationSource location;
      late FakeStopRepository stops;

      Future<void> pumpWithHere(WidgetTester tester) async {
        location = FakeLocationSource();
        stops = FakeStopRepository();
        await tester.pumpWidget(
          app(
            BlocProvider(
              create: (_) => TripFormCubit(),
              child: TripFormView(
                pickStop: (context, {required title}) async =>
                    picks.removeAt(0),
                here: CurrentLocationFinder(location, stops),
              ),
            ),
          ),
        );
      }

      testWidgets('the button puts the address where the user is in Von', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        picks = [dortmundHbf, bochumHbf];
        await pumpWithHere(tester);

        await tester.tap(find.byTooltip('Use current location as start'));
        await tester.pump();
        await tester.pump();

        expect(location.calls, 1);
        expect(find.text('From · Current location'), findsOneWidget);
        expect(find.text('Innenstadt (Bochum), Kortumstr. 10'), findsOneWidget);
        expect(find.byIcon(Icons.my_location), findsNWidgets(2));

        // Swapped, To is the current location.
        await tester.tap(find.text('Choose destination'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Swap start and destination'));
        await tester.pump();
        expect(find.text('To · Current location'), findsOneWidget);
        expect(find.text('From'), findsOneWidget);

        // Another start replaces it.
        await tester.tap(find.text('Innenstadt (Bochum), Kortumstr. 10'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Current location'), findsNothing);
        semantics.dispose();
      });

      testWidgets('explains what is missing, with a way to fix it', (
        tester,
      ) async {
        picks = [];
        await pumpWithHere(tester);

        Future<void> tapHere() async {
          await tester.tap(find.byTooltip('Use current location as start'));
          await tester.pump();
          await tester.pump();
          // The last snack bar slides out and this one in before its
          // button can be tapped.
          await tester.pumpAndSettle();
        }

        location.result = const LocationPermissionDenied(permanently: true);
        await tapHere();
        expect(find.text('Location access is blocked for the app.'), findsOne);
        await tester.tap(find.text('Settings'));
        expect(location.appSettingsOpened, 1);

        location.result = const LocationOff();
        await tapHere();
        expect(find.text('Location services are turned off.'), findsOne);
        await tester.tap(find.text('Turn on'));
        expect(location.locationSettingsOpened, 1);

        location.result = bochumHbfLocation;
        stops.locationReply = const Err(NetworkFailure());
        await tapHere();
        expect(find.textContaining('internet', findRichText: true), findsOne);
        expect(find.text('Choose start'), findsOneWidget);
      });

      testWidgets('shows that it is looking', (tester) async {
        picks = [];
        await pumpWithHere(tester);
        location.pending = Completer();

        await tester.tap(find.byTooltip('Use current location as start'));
        await tester.pump();

        expect(find.byType(AppLoader), findsOneWidget);
        expect(find.byTooltip('Use current location as start'), findsNothing);

        location.pending!.complete(bochumHbfLocation);
        await tester.pump();
        await tester.pump();
        expect(find.byType(AppLoader), findsNothing);
      });

      testWidgets('no finder, no button', (tester) async {
        picks = [];
        await pumpForm(tester);

        expect(find.byTooltip('Use current location as start'), findsNothing);
      });
    });

    testWidgets('a cancelled pick keeps the form as it was', (tester) async {
      picks = [null];
      await pumpForm(tester);

      await tester.tap(find.text('Choose start'));
      await tester.pumpAndSettle();

      expect(find.text('Choose start'), findsOneWidget);
    });

    testWidgets('search without stops says what is missing and opens it', (
      tester,
    ) async {
      picks = [bochumHbf, dortmundHbf];
      await pumpForm(tester);

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a start and destination.'), findsOneWidget);
      expect(find.byType(TripResultsPage), findsNothing);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Choose'));
      await tester.pumpAndSettle();
      expect(pickerTitles, ['Choose start']);
      expect(find.text('Bochum, Hbf'), findsOneWidget);

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a destination first.'), findsOneWidget);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Choose'));
      await tester.pumpAndSettle();
      expect(pickerTitles, ['Choose start', 'Choose destination']);
      expect(find.text('Dortmund, Hbf'), findsOneWidget);
      expect(find.byType(TripResultsPage), findsNothing);
    });

    testWidgets('Choose opens what is still missing when it is tapped', (
      tester,
    ) async {
      picks = [bochumHbf, dortmundHbf];
      await pumpForm(tester);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a start and destination.'), findsOneWidget);

      // The start is chosen in the field while the message shows.
      await tester.tap(find.text('Choose start'));
      await tester.pumpAndSettle();
      // Opening a stop search closed the message.
      expect(find.text('Choose a start and destination.'), findsNothing);

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SnackBarAction, 'Choose'));
      await tester.pumpAndSettle();

      expect(pickerTitles, ['Choose start', 'Choose destination']);
      expect(find.text('Bochum, Hbf'), findsOneWidget);
      expect(find.text('Dortmund, Hbf'), findsOneWidget);
    });

    testWidgets('a stale Choose does nothing once both stops are set', (
      tester,
    ) async {
      picks = [bochumHbf, dortmundHbf];
      await pumpForm(tester);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      final choose = tester.widget<SnackBarAction>(
        find.widgetWithText(SnackBarAction, 'Choose'),
      );
      final cubit = BlocProvider.of<TripFormCubit>(
        tester.element(find.byType(TripFormView)),
      );
      cubit
        ..setFrom(bochumHbf)
        ..setTo(dortmundHbf);
      await tester.pump();

      choose.onPressed();
      await tester.pumpAndSettle();

      expect(pickerTitles, isEmpty);
    });

    testWidgets('search without a start asks for the start', (tester) async {
      picks = [dortmundHbf, bochumHbf];
      await pumpForm(tester);
      await tester.tap(find.text('Choose destination'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a start first.'), findsOneWidget);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Choose'));
      await tester.pumpAndSettle();
      expect(pickerTitles.last, 'Choose start');
    });

    testWidgets('the same stop twice explains why search is off', (
      tester,
    ) async {
      picks = [bochumHbf, bochumHbf];
      await pumpForm(tester);

      await tester.tap(find.text('Choose start'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose destination'));
      await tester.pumpAndSettle();

      expect(find.text('Start and destination are the same.'), findsOneWidget);
      expect(searchButton(tester).onPressed, isNull);
    });

    testWidgets('depart and arrive show date and time', (tester) async {
      picks = [];
      await pumpForm(tester);
      expect(find.byIcon(Icons.schedule), findsNothing);

      await tester.tap(find.text('Arrive'));
      await tester.pump();

      expect(find.byIcon(Icons.calendar_today), findsOneWidget);
      expect(find.byIcon(Icons.schedule), findsOneWidget);

      await tester.tap(find.text('Now'));
      await tester.pump();
      expect(find.byIcon(Icons.schedule), findsNothing);
    });
  });

  group('trip results', () {
    const query = TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow());

    Future<void> pumpResults(WidgetTester tester) async {
      await tester.pumpWidget(
        app(
          BlocProvider(
            create: (_) => TripResultsCubit(
              repository,
              query,
              // Before the sample journeys leave.
              now: () => DateTime.utc(2026, 11, 2, 7),
            )..load(),
            child: const TripResultsView(query: query),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a replacement bus is tagged and outlined', (tester) async {
      repository.replies = [
        Ok([replacementBus, directS1]),
      ];
      await pumpResults(tester);

      expect(find.text('Replacement bus'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('SEV RE 42, Replacement bus')),
        findsOneWidget,
      );
      final cards = tester.widgetList<Card>(find.byType(Card)).toList();
      final tertiary = Theme.of(
        tester.element(find.byType(TripResultsView)),
      ).colorScheme.tertiary;
      expect(
        (cards.first.shape! as RoundedRectangleBorder).side.color,
        tertiary,
      );
      expect(cards.last.shape, isNull);
    });

    testWidgets('trip details say no train runs there', (tester) async {
      await tester.pumpWidget(app(JourneyDetailsPage(journey: replacementBus)));
      await tester.pump();

      expect(
        find.text('Replacement bus: no train runs on this part.'),
        findsOneWidget,
      );
    });

    testWidgets('a stop on the way shows in the title', (tester) async {
      const via = TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        via: kortumstr10,
        time: LeaveNow(),
      );
      await tester.pumpWidget(
        app(
          BlocProvider(
            create: (_) => TripResultsCubit(
              repository,
              via,
              now: () => DateTime.utc(2026, 11, 2, 7),
            )..load(),
            child: const TripResultsView(query: via),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.bySemanticsLabel(
          RegExp('Bochum, Hbf → ${RegExp.escape(kortumstr10.fullName)} → '),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('via ${kortumstr10.fullName}'),
        findsOneWidget,
      );
      expect(find.byTooltip('Save journey'), findsOneWidget);
    });

    testWidgets('trip details with a stop on the way can be saved', (
      tester,
    ) async {
      const via = TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        via: kortumstr10,
        time: LeaveNow(),
      );
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: directS1, query: via)),
      );
      await tester.pump();

      expect(
        find.textContaining('via ${kortumstr10.fullName}'),
        findsOneWidget,
      );
      expect(find.byTooltip('Share trip'), findsOneWidget);
      expect(find.byTooltip('Save journey'), findsOneWidget);
    });

    group('leaving NRW', () {
      const outside = TripQuery(
        from: berlinHbf,
        to: passauHbf,
        time: LeaveNow(),
      );

      Future<void> pumpOutside(WidgetTester tester, TripQuery query) async {
        await tester.pumpWidget(
          app(
            BlocProvider(
              create: (_) => TripResultsCubit(
                repository,
                query,
                // Before the sample journeys leave.
                now: () => DateTime.utc(2026, 11, 2, 7),
              )..load(),
              child: TripResultsView(query: query),
            ),
          ),
        );
        await tester.pump();
      }

      testWidgets('says that it can take long', (tester) async {
        repository.pending = Completer();
        await pumpOutside(tester, outside);
        expect(find.byType(AppLoader), findsOneWidget);
        expect(find.textContaining('VRR area'), findsOneWidget);
      });

      testWidgets('says so too with only one end in NRW', (tester) async {
        repository.pending = Completer();
        await pumpOutside(
          tester,
          const TripQuery(from: bochumHbf, to: passauHbf, time: LeaveNow()),
        );
        expect(find.byType(AppLoader), findsOneWidget);
        expect(find.textContaining('VRR area'), findsOneWidget);
      });

      testWidgets('says nothing of the kind within NRW', (tester) async {
        repository.pending = Completer();
        await pumpOutside(
          tester,
          const TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow()),
        );
        expect(find.byType(AppLoader), findsOneWidget);
        expect(find.textContaining('VRR area'), findsNothing);
      });

      testWidgets('shows the loader and the hint while later trips load', (
        tester,
      ) async {
        final later = Completer<Result<List<Journey>>>();
        repository
          ..replies = [
            Ok([directS1]),
          ]
          ..onQuery = () {
            if (repository.queries.length == 2) repository.pending = later;
          };
        await pumpOutside(tester, outside);
        await tester.pump();

        await tester.tap(find.text('Later trips'));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byType(AppLoader), findsOneWidget);
        expect(find.textContaining('VRR area'), findsOneWidget);

        later.complete(Ok([laterRe11]));
        await tester.pump();
        expect(find.textContaining('RE11', findRichText: true), findsOneWidget);
      });

      testWidgets('says why when there is no answer, and offers a retry', (
        tester,
      ) async {
        repository.replies = [const Err(LeavesNrwFailure())];
        await pumpOutside(tester, outside);
        await tester.pump();
        expect(find.textContaining('leaves NRW'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
      });
    });

    testWidgets('a tap on the route changes the search', (tester) async {
      final changed = <TripQuery>[];
      await tester.pumpWidget(
        app(
          TripActions(
            planFrom: (_) {},
            walkToStop: () => throw UnimplementedError(),
            changeSearch: changed.add,
            child: BlocProvider(
              create: (_) => TripResultsCubit(
                repository,
                query,
                now: () => DateTime.utc(2026, 11, 2, 7),
              )..load(),
              child: const TripResultsView(query: query),
            ),
          ),
        ),
      );
      await tester.pump();

      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.text('Bochum, Hbf')),
        isSemantics(hasTapAction: true, onTapHint: 'change the search'),
      );
      semantics.dispose();

      await tester.tap(find.text('Bochum, Hbf'));
      await tester.pump();
      expect(changed, [query]);
    });

    testWidgets('cards show times, delays, lines and transfers', (
      tester,
    ) async {
      await pumpResults(tester);

      // The whole route, with towns.
      expect(find.text('Bochum, Hbf'), findsOneWidget);
      expect(find.text('→ Dortmund, Hbf'), findsOneWidget);
      // The timetable's time crossed out, the expected one after it.
      final planned = tester.widget<Text>(
        find.text(localTime(directS1.departure.plannedTime)),
      );
      expect(planned.style?.decoration, TextDecoration.lineThrough);
      expect(find.text(localTime(directS1.departure.time)), findsOne);
      expect(find.text(localTime(directS1.arrival.time)), findsOne);
      expect(find.text('+3'), findsNothing);
      // 07:17 to 07:39 as expected, not 07:14 to 07:37 as planned.
      expect(find.text('22 min'), findsOneWidget);
      expect(find.text('Direct'), findsOneWidget);
      expect(find.textContaining('S1', findRichText: true), findsOneWidget);
      expect(find.textContaining('U35', findRichText: true), findsOneWidget);
      expect(find.byIcon(Icons.directions_walk), findsOneWidget);
      expect(find.text('1 change'), findsOneWidget);
      // Only the trip with notices says so; S1 has none.
      expect(find.text('3 notices · Affects this trip'), findsOneWidget);
      expect(
        find.textContaining('All information without guarantee'),
        findsOne,
      );
    });

    testWidgets('a card is read as one sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpResults(tester);

      // The times to go by, then how late they are.
      final dep = localTime(directS1.departure.time);
      final arr = localTime(directS1.arrival.time);
      expect(
        find.bySemanticsLabel(
          'Departs $dep, 3 min late, arrives $arr, 2 min late, '
          '22 min, Direct, S1',
        ),
        findsOneWidget,
      );
      // Notices are part of the sentence, as on screen.
      expect(
        find.bySemanticsLabel(
          RegExp(r'1 change, U35, walk, 339, 3 notices, Affects this trip$'),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('later trips are appended', (tester) async {
      repository.replies = [
        Ok([directS1]),
        Ok([laterRe11]),
      ];
      await pumpResults(tester);

      await tester.tap(find.text('Later trips'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('S1', findRichText: true), findsOneWidget);
      expect(find.textContaining('RE11', findRichText: true), findsOneWidget);
      // RE11 has no live data; S1 has.
      expect(find.text('Timetable only'), findsOneWidget);
    });

    group('results left open', () {
      testWidgets('say when they were fetched', (tester) async {
        await pumpResults(tester);
        // The list moves to its top one frame after it shows.
        await tester.pump();

        expect(
          find.text('Updated ${localTime(DateTime.utc(2026, 11, 2, 7))}'),
          findsOneWidget,
        );
      });

      testWidgets('a failed refresh keeps the list and says why', (
        tester,
      ) async {
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          const Err(TimeoutFailure()),
        ];
        await pumpResults(tester);

        await tester.tap(find.byIcon(Icons.refresh));
        await tester.pump();
        await tester.pump();

        expect(find.textContaining('S1', findRichText: true), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.text(
            'The timetable service is not responding. Please try again.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('a trip that has left meanwhile does not open', (
        tester,
      ) async {
        var now = DateTime.utc(2026, 11, 2, 7);
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          Ok([laterRe11]),
          const Ok([]),
        ];
        await tester.pumpWidget(
          app(
            BlocProvider(
              create: (_) =>
                  TripResultsCubit(repository, query, now: () => now)..load(),
              child: const TripResultsView(query: query),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // S1 left at 07:17; the results are from 07:00.
        now = DateTime.utc(2026, 11, 2, 7, 25);
        await tester.tap(find.textContaining('S1', findRichText: true));
        await tester.pump();
        await tester.pump();

        expect(find.byType(JourneyDetailsPage), findsNothing);
        expect(
          find.text('This trip is no longer offered. The list is updated.'),
          findsOneWidget,
        );
        expect(find.textContaining('RE11', findRichText: true), findsOneWidget);
      });
    });

    group('earlier trips', () {
      final half = TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        time: DepartAt(DateTime.utc(2026, 11, 2, 7, 30)),
      );

      /// Searches from 07:30, which finds RE11 at 07:37; the automatic fill
      /// finds nothing more. [earlier] answers "earlier trips".
      Future<void> pumpFrom730(
        WidgetTester tester,
        List<Result<List<Journey>>> earlier,
      ) async {
        repository.replies = [
          Ok([laterRe11]),
          const Ok([]),
          ...earlier,
        ];
        await tester.pumpWidget(
          app(
            BlocProvider(
              create: (_) => TripResultsCubit(
                repository,
                half,
                now: () => DateTime.utc(2026, 11, 2, 7),
              )..load(),
              child: TripResultsView(query: half),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      Finder line(String name) => find.textContaining(name, findRichText: true);

      testWidgets('leaving now, a train just missed shows as departed', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        // Left at 06:50, before the clock's 07:00.
        final missed = Journey([
          TransitLeg(
            line: 'RE99',
            direction: 'Hamm',
            origin: TripStop(
              name: 'Bochum Hbf',
              plannedTime: DateTime.utc(2026, 11, 2, 6, 50),
            ),
            destination: TripStop(
              name: 'Dortmund Hbf',
              plannedTime: DateTime.utc(2026, 11, 2, 7, 2),
            ),
          ),
        ]);
        repository.replies = [
          Ok([directS1, withWalk]),
          const Ok([]),
          Ok([missed]),
        ];
        await pumpResults(tester);
        await tester.pump();

        await tester.tap(find.text('Earlier trips'));
        await tester.pump();
        await tester.pump();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();

        expect(line('RE99'), findsOneWidget);
        expect(find.text('Departed'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'^Departed, ')), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('go on top without moving the trips on screen', (
        tester,
      ) async {
        await pumpFrom730(tester, [
          Ok([directS1]),
        ]);
        final button = tester.getTopLeft(find.text('Earlier trips'));
        final before = tester.getTopLeft(line('RE11'));
        expect(button.dy, lessThan(before.dy));

        await tester.tap(find.text('Earlier trips'));
        await tester.pump();
        await tester.pump();

        expect(tester.getTopLeft(line('RE11')), before);
        // Above, to scroll to.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(line('S1')).dy,
          lessThan(tester.getTopLeft(line('RE11')).dy),
        );
        expect(find.text('Earlier trips'), findsOneWidget);
      });

      testWidgets('show a spinner while loading', (tester) async {
        await pumpFrom730(tester, []);
        final pending = repository.pending = Completer();

        await tester.tap(find.text('Earlier trips'));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        pending.complete(const Ok([]));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsNothing);
      });

      testWidgets('say when there are none, and stop asking', (tester) async {
        await pumpFrom730(tester, [const Ok([])]);

        await tester.tap(find.text('Earlier trips'));
        await tester.pump();
        await tester.pump();

        expect(find.text('No earlier trips found'), findsOneWidget);
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text('Earlier trips'),
            matching: find.byWidgetPredicate((w) => w is OutlinedButton),
          ),
        );
        expect(button.onPressed, isNull);
      });

      testWidgets('a failure says why and keeps the button', (tester) async {
        await pumpFrom730(tester, [const Err(NetworkFailure())]);

        await tester.tap(find.text('Earlier trips'));
        await tester.pump();
        await tester.pump();

        expect(find.byType(SnackBar), findsOneWidget);
        final button = tester.widget<OutlinedButton>(
          find.ancestor(
            of: find.text('Earlier trips'),
            matching: find.byWidgetPredicate((w) => w is OutlinedButton),
          ),
        );
        expect(button.onPressed, isNotNull);
      });
    });

    testWidgets('a card without live data says so, also to TalkBack', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      repository.replies = [
        Ok([laterRe11]),
      ];
      await pumpResults(tester);

      expect(find.text('Timetable only'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'RE11, Timetable only$')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('no trips says so', (tester) async {
      repository.replies = [const Ok([])];
      await pumpResults(tester);

      expect(find.text('No trips found between these stops.'), findsOne);
    });

    testWidgets('a failure shows the error and retries', (tester) async {
      repository.replies = [
        const Err(NetworkFailure()),
        Ok([directS1]),
      ];
      await pumpResults(tester);
      expect(find.textContaining('No internet connection'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(find.textContaining('S1', findRichText: true), findsOneWidget);
    });

    testWidgets('a card opens the journey details', (tester) async {
      await pumpResults(tester);

      await tester.tap(find.textContaining('U35', findRichText: true));
      await tester.pumpAndSettle();

      expect(find.byType(JourneyDetailsPage), findsOneWidget);
    });
  });

  /// Room for the whole details page: a warning opens the notices, which
  /// would push the rides out of the default 800x600 test screen.
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  group('journey details: where the vehicle is', () {
    Future<void> pumpAt(
      WidgetTester tester,
      DateTime now, {
      FakeVehicleRunRepository? runs,
    }) async {
      tallScreen(tester);
      final repository = runs ?? FakeVehicleRunRepository();
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            journey: withWalk,
            runs: () => repository,
            now: () => now,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    DateTime at(int hour, int minute) =>
        DateTime.utc(2026, 11, 2, hour, minute);

    testWidgets('on its way to the user: between two stops before boarding', (
      tester,
    ) async {
      await pumpAt(tester, at(7, 20));

      expect(
        find.text('Now between Bochum Lennershof and Bochum Ruhr-Universität'),
        findsOneWidget,
      );
      // On its last stretch to the boarding stop.
      expect(find.text('Vehicle is here'), findsOneWidget);
      // Collapsed even with the vehicle there, so the ride stays on top.
      expect(find.text('2 stops before'), findsOneWidget);
      expect(find.text('Bochum Hustadt'), findsNothing);
      await tester.tap(find.text('2 stops before'));
      await tester.pumpAndSettle();
      expect(find.text('Bochum Hustadt'), findsOneWidget);
      expect(find.text('Vehicle is here'), findsOneWidget);
      expect(find.text('Board'), findsOneWidget);
      expect(find.text('Get off'), findsOneWidget);
      // The stop after getting off stays collapsed.
      expect(find.text('1 stop after'), findsOneWidget);
      expect(find.text('Bochum Rathaus (Süd)'), findsNothing);
      // Replaces the plain list of stops in between.
      expect(find.text('2 stops in between'), findsNothing);
    });

    testWidgets('where the user gets off, the arrival shows', (tester) async {
      await pumpAt(tester, at(7, 20));

      // Bochum Hbf: arrives 07:31, leaves for the next stop at 07:32.
      expect(find.text(localTime(at(7, 31))), findsOneWidget);
      expect(find.text(localTime(at(7, 32))), findsNothing);
      // Boarding still shows the departure (also in the summary).
      expect(find.text(localTime(at(7, 21))), findsWidgets);
    });

    testWidgets('standing at a stop', (tester) async {
      await pumpAt(tester, at(7, 22));

      expect(find.text('Now at Bochum Gesundheitscampus'), findsOneWidget);
      expect(find.text('Vehicle is here'), findsNothing);
      expect(find.text('Bochum Hustadt'), findsNothing);
    });

    testWidgets('before the run has started', (tester) async {
      await pumpAt(tester, at(7, 10));

      expect(find.text('Departs Bochum Hustadt in 7 min'), findsOneWidget);
    });

    testWidgets('after the end', (tester) async {
      await pumpAt(tester, at(7, 40));

      expect(find.text('Trip ended'), findsOneWidget);
      expect(find.text('1 stop after'), findsOneWidget);
    });

    testWidgets('on the last stretch to the user, the marker is right above '
        'the boarding stop', (tester) async {
      // Between Lennershof (07:19) and Ruhr-Universität (07:21).
      await pumpAt(tester, at(7, 20));

      final marker = tester.getTopLeft(find.text('Vehicle is here')).dy;
      final board = tester.getTopLeft(find.text('Board')).dy;
      final before = tester.getTopLeft(find.text('2 stops before')).dy;
      expect(marker, greaterThan(before));
      expect(marker, lessThan(board));
    });

    testWidgets('says so when the position pauses without a connection', (
      tester,
    ) async {
      final runs = FakeVehicleRunRepository();
      tallScreen(tester);
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            journey: withWalk,
            runs: () => runs,
            now: () => DateTime.utc(2026, 11, 2, 7, 20),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('No connection'), findsNothing);

      runs.reply = const Err(NetworkFailure());
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();

      expect(find.textContaining('No connection: position from'), findsWidgets);
      expect(find.byIcon(Icons.cloud_off_outlined), findsWidgets);
    });

    testWidgets(
      'offline from the start, the ride says why it has no position',
      (tester) async {
        tallScreen(tester);
        await tester.pumpWidget(
          app(
            JourneyDetailsPage(
              journey: withWalk,
              runs: () => FakeVehicleRunRepository(const Err(NetworkFailure())),
              now: () => DateTime.utc(2026, 11, 2, 7, 20),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(
          find.text('No connection: position not available right now'),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ListView),
            matching: find.text('Bochum Ruhr-Universität'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('says when the position is only the timetable', (tester) async {
      await pumpAt(
        tester,
        at(7, 22),
        runs: FakeVehicleRunRepository(Ok(VehicleRun(u35Run.stops))),
      );

      expect(find.text('By timetable, no live data'), findsOneWidget);
    });

    testWidgets('without the run, the ride shows as before', (tester) async {
      await pumpAt(
        tester,
        at(7, 22),
        runs: FakeVehicleRunRepository(const Err(NetworkFailure())),
      );

      expect(find.text('2 stops in between'), findsOneWidget);
      expect(find.textContaining('Now '), findsNothing);
    });

    testWidgets('a run that does not stop where the user boards is not '
        'shown', (tester) async {
      await pumpAt(
        tester,
        at(7, 22),
        runs: FakeVehicleRunRepository(
          Ok(VehicleRun(u35Run.stops.sublist(3), isRealtime: true)),
        ),
      );

      expect(find.text('2 stops in between'), findsOneWidget);
      // Both rides of the journey get this answer.
      expect(
        find.text('Live position not available for this trip'),
        findsNWidgets(2),
      );
    });

    testWidgets('a run VRR cannot give says so instead of nothing', (
      tester,
    ) async {
      await pumpAt(
        tester,
        at(7, 22),
        runs: FakeVehicleRunRepository(const Err(ServerFailure())),
      );

      expect(find.text('2 stops in between'), findsOneWidget);
      // Both rides of the journey get this answer.
      expect(
        find.text('Live position not available for this trip'),
        findsNWidgets(2),
      );
    });

    // The U35 leaves 07:21 and arrives 07:31.
    group('outside the live window', () {
      testWidgets('long before departure: says when, asks nothing', (
        tester,
      ) async {
        final runs = FakeVehicleRunRepository();
        await pumpAt(tester, at(5, 0), runs: runs);

        expect(
          find.text('Live position available shortly before departure'),
          findsOneWidget,
        );
        expect(find.text('2 stops in between'), findsOneWidget);
        expect(runs.keys, isEmpty);
      });

      testWidgets('long after arrival: has ended, asks nothing', (
        tester,
      ) async {
        final runs = FakeVehicleRunRepository();
        // The next day, as with results kept from yesterday.
        await pumpAt(tester, DateTime.utc(2026, 11, 3, 7, 22), runs: runs);

        expect(find.text('This trip has ended'), findsOneWidget);
        expect(runs.keys, isEmpty);
      });

      testWidgets('becomes live while the page stays open', (tester) async {
        tallScreen(tester);
        final runs = FakeVehicleRunRepository();
        var now = at(6, 50);
        await tester.pumpWidget(
          app(
            JourneyDetailsPage(
              journey: withWalk,
              runs: () => runs,
              now: () => now,
            ),
          ),
        );
        await tester.pump();
        expect(
          find.text('Live position available shortly before departure'),
          findsOneWidget,
        );

        now = at(6, 52);
        await tester.pump(const Duration(seconds: 30));
        await tester.pump();

        expect(runs.keys, isNotEmpty);
        expect(
          find.text('Live position available shortly before departure'),
          findsNothing,
        );
      });
    });

    testWidgets('asks for the run of the ride', (tester) async {
      final runs = FakeVehicleRunRepository();
      await pumpAt(tester, at(7, 22), runs: runs);

      final ride = withWalk.legs.first as TransitLeg;
      expect(runs.keys.single, same(ride.runKey));
    });
  });

  group('journey details: stops in between and notices', () {
    testWidgets('a ride shows its stops in between on request', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: withWalk, runs: null)),
      );
      expect(find.text('Bochum Markstr.'), findsNothing);

      await tester.ensureVisible(find.text('2 stops in between'));
      await tester.tap(find.text('2 stops in between'));
      await tester.pumpAndSettle();

      expect(find.text('Bochum Gesundheitscampus'), findsOneWidget);
      expect(find.text('Platform 2'), findsOneWidget);
    });

    testWidgets('a ride without stops in between shows nothing extra', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: directS1, runs: null)),
      );

      expect(find.textContaining('in between'), findsNothing);
      expect(find.textContaining('notice'), findsNothing);
    });

    testWidgets('notices are collapsed, then sorted and labelled', (
      tester,
    ) async {
      tallScreen(tester);
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: withWalk, runs: null)),
      );

      // Collapsed even with a warning; the heading's icon shows it.
      expect(find.text(rideNotice.title), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.byIcon(Icons.warning_amber),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('3 notices'));
      await tester.pumpAndSettle();

      final ride = tester.getTopLeft(find.text(rideNotice.title)).dy;
      final lift = tester.getTopLeft(find.text(liftNotice.title)).dy;
      final line = tester.getTopLeft(find.text(lineNotice.title)).dy;
      expect(ride, lessThan(lift));
      expect(lift, lessThan(line));
      expect(find.text('Affects this trip'), findsOneWidget);
      expect(find.text('Long-term change'), findsOneWidget);
      final tile = tester.widget<ListTile>(
        find.ancestor(
          of: find.text(rideNotice.title),
          matching: find.byType(ListTile),
        ),
      );
      expect(tile.tileColor, isNotNull);
      expect(find.text(liftNotice.text), findsOneWidget);
      expect(find.textContaining('in German only'), findsOneWidget);

      await tester.tap(find.text(lineNotice.title));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.textContaining('Dauer: 08.06.26'), findsOneWidget);
    });
  });

  group('journey details', () {
    group('a change at risk', () {
      Future<void> showAt(
        WidgetTester tester,
        VehicleRun run, {
        TripQuery? query,
      }) async {
        tallScreen(tester);
        await tester.pumpWidget(
          app(
            JourneyDetailsPage(
              journey: withWalk,
              query: query,
              runs: () => FakeVehicleRunRepository(Ok(run)),
              now: () => DateTime.utc(2026, 11, 2, 7, 26),
            ),
          ),
        );
        await tester.pump();
      }

      testWidgets('is warned of at the top when the live delay leaves less '
          'time than the walk', (tester) async {
        await showAt(tester, u35RunLate);
        expect(
          find.text('Connection at Bochum Hbf/Boulevard at risk'),
          findsOneWidget,
        );
        expect(
          find.text(
            '4 min to walk, only 2 min to change. It may still wait. '
            'To be safe, look for another connection.',
          ),
          findsOneWidget,
        );
        // The change row says so too, with the reason.
        expect(find.text('Connection at risk'), findsOneWidget);
        expect(
          find.text('4 min to walk, only 2 min to change.'),
          findsOneWidget,
        );
        expect(find.textContaining('Short connection'), findsNothing);
      });

      testWidgets('searches on from where the late ride arrives, leaving '
          'when it gets there', (tester) async {
        await showAt(
          tester,
          u35RunLate,
          query: const TripQuery(
            from: bochumHbf,
            to: dortmundHbf,
            time: LeaveNow(),
          ),
        );
        await tester.tap(find.text('Other connections from Bochum Hbf'));
        await tester.pumpAndSettle();

        expect(find.byType(TripResultsPage), findsOneWidget);
        final query = repository.queries.single;
        expect(query.from.id, 'de:05911:5194');
        expect(query.from.name, 'Bochum Hbf');
        expect(query.to, dortmundHbf);
        final time = query.time as DepartAt;
        expect(time.time, DateTime.utc(2026, 11, 2, 7, 33).toLocal());
      });

      testWidgets('offers no search without the trip searched for', (
        tester,
      ) async {
        await showAt(tester, u35RunLate);
        expect(find.textContaining('Other connections'), findsNothing);
      });

      testWidgets('is not warned of while the times still work', (
        tester,
      ) async {
        await showAt(tester, u35Run);
        expect(find.textContaining('at risk'), findsNothing);
        expect(find.text('4 min to change · Short connection'), findsOneWidget);
      });

      testWidgets('the warning is read by TalkBack as one item', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await showAt(tester, u35RunLate);
        expect(
          find.bySemanticsLabel(
            RegExp(r'^Connection at Bochum Hbf/Boulevard at risk\s+4 min'),
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    });

    testWidgets('shows rides, the walk and a short connection', (tester) async {
      tallScreen(tester);
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: withWalk, runs: null)),
      );

      expect(find.text('towards Herne Schloß Strünkede'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Bochum Ruhr-Universität'),
        ),
        findsOneWidget,
      );
      expect(find.text('Platform 3 (U)'), findsOneWidget);
      expect(find.text('Walk 4 min (183 m)'), findsOneWidget);
      // 4 minutes between the rides, all of them walking.
      expect(find.text('4 min to change · Short connection'), findsOneWidget);
      // The change row's own warning icon; the notices have theirs too.
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('4 min to change · Short connection'),
            matching: find.byType(ListTile),
          ),
          matching: find.byIcon(Icons.warning_amber),
        ),
        findsOneWidget,
      );
      expect(find.text('Umleitung wegen Baustelle'), findsOneWidget);
    });

    testWidgets('a walk shows its directions on request', (tester) async {
      final semantics = tester.ensureSemantics();
      tallScreen(tester);
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: withWalk, runs: null)),
      );

      expect(find.text('Südring'), findsNothing);
      expect(
        tester.getSemantics(find.text('Show directions')),
        isSemantics(
          isButton: true,
          hasTapAction: true,
          hasExpandedState: true,
          isExpanded: false,
          label: 'Show directions',
        ),
      );

      await tester.tap(find.text('Show directions'));
      await tester.pump();

      expect(find.text('Hide directions'), findsOneWidget);
      expect(find.text('Lift from level -2 to 0'), findsOneWidget);
      expect(find.text('Ausstieg U-Bahn U35 rechts'), findsOneWidget);
      expect(find.text('Get off'), findsOneWidget);
      // A way without a name.
      expect(find.text('Footpath'), findsOneWidget);
      expect(find.text('Straight on · 60 m'), findsOneWidget);
      expect(find.text('Turn right · 123 m'), findsOneWidget);
      expect(find.byIcon(Icons.turn_right), findsOneWidget);
      expect(
        find.bySemanticsLabel('Turn right, Südring, 123 metres'),
        findsOneWidget,
      );

      await tester.tap(find.text('Hide directions'));
      await tester.pump();
      expect(find.text('Südring'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a change inside a station has its way on the ride', (
      tester,
    ) async {
      tallScreen(tester);
      final ride = withWalk.legs.first as TransitLeg;
      final bus = withWalk.legs.last as TransitLeg;
      final journey = Journey([
        TransitLeg(
          line: ride.line,
          mode: ride.mode,
          direction: ride.direction,
          origin: ride.origin,
          destination: ride.destination,
          isRealtime: true,
          transferSteps: const [
            WalkStep(
              turn: WalkTurn.slightRight,
              name: 'Rolltreppe abwärts zur Ebene 0',
              distanceMeters: 9,
              duration: Duration(seconds: 18),
            ),
          ],
          transferPaths: const [
            StationPath(
              kind: StationPathKind.escalator,
              levelFrom: 1,
              levelTo: 0,
            ),
          ],
        ),
        bus,
      ]);
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: journey, runs: null)),
      );

      await tester.tap(find.text('Show directions'));
      await tester.pump();

      expect(find.text('Escalator from level 1 to 0'), findsOneWidget);
      expect(find.text('Rolltreppe abwärts zur Ebene 0'), findsOneWidget);
      expect(find.text('Bear right · 9 m'), findsOneWidget);
    });

    testWidgets('without live data the times are the timetable\'s', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: laterRe11, runs: null)),
      );

      expect(
        find.textContaining('No live data: all times are from the timetable'),
        findsOneWidget,
      );
      expect(find.text('Show directions'), findsNothing);
    });

    testWidgets('a direct trip has no change', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(JourneyDetailsPage(journey: directS1, runs: null)),
      );

      expect(find.textContaining('to change'), findsNothing);
      // EFA sends a bare "8"; the chip names it.
      expect(find.text('Platform 8'), findsOneWidget);
      expect(find.byType(PlatformChip), findsOneWidget);
      expect(find.textContaining('Direct'), findsOneWidget);
      semantics.dispose();
    });
  });
}
