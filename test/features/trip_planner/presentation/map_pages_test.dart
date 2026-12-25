import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/domain/geo_point.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/map/base_map.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/favourites/presentation/favourites_cubit.dart';
import 'package:ruhr_transit/features/nearby_stops/domain/location_source.dart';
import 'package:ruhr_transit/features/nearby_stops/presentation/nearby_map.dart';
import 'package:ruhr_transit/features/nearby_stops/presentation/nearby_stops_cubit.dart';
import 'package:ruhr_transit/features/nearby_stops/presentation/nearby_stops_page.dart';
import 'package:ruhr_transit/features/trip_planner/data/trip_mapper.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_details_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_map.dart';

import '../../../helpers/fake_favourite_journeys_repository.dart';
import '../../../helpers/fake_favourites_repository.dart';
import '../../../helpers/fake_nearby_stops.dart';
import '../../../helpers/fake_trip_repository.dart';
import '../../../helpers/fake_vehicle_run_repository.dart';
import '../../../helpers/fixtures.dart';

void main() {
  // The disk cache needs a plugin that does not run in tests.
  setUpAll(
    () => BaseMap.tileProvider = () => NetworkTileProvider(
      cachingProvider: const DisabledMapCachingProvider(),
    ),
  );

  Widget app(Widget home) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) =>
            FavouriteJourneysCubit(FakeFavouriteJourneysRepository()),
      ),
      BlocProvider(create: (_) => FavouritesCubit(FakeFavouritesRepository())),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );

  /// U35, a walk, bus 368: recorded with every point.
  final recorded = mapTripResponse(readEfaFixtureJson('trip_with_walk')).first;

  group('trip map', () {
    testWidgets('draws rides solid, walks dotted, marks start, change and '
        'destination, and says what it shows', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(app(Scaffold(body: TripMap(journey: recorded))));
      await tester.pump();

      final lines = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(lines.polylines, hasLength(3));
      expect(lines.polylines[0].pattern, const StrokePattern.solid());
      expect(lines.polylines[1].pattern, isNot(const StrokePattern.solid()));
      expect(lines.polylines[0].points, hasLength(146));

      expect(find.byTooltip('Start'), findsOneWidget);
      expect(find.byTooltip('Change'), findsOneWidget);
      expect(find.byTooltip('Destination'), findsOneWidget);
      expect(find.textContaining('GeoBasis-DE / BKG'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^Map of the trip from .+, 2 rides$')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('"show my location" puts the user on the map', (tester) async {
      final location = FakeLocationSource();
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TripMap(journey: recorded, location: location),
          ),
        ),
      );
      await tester.pump();
      expect(find.byTooltip('Your location'), findsNothing);

      await tester.tap(find.byTooltip('Show my location'));
      await tester.pump();
      await tester.pump();

      expect(location.calls, 1);
      expect(find.byTooltip('Your location'), findsOneWidget);
    });

    testWidgets('"show my location" says when location is off, with a way '
        'to turn it on', (tester) async {
      final location = FakeLocationSource()..result = const LocationOff();
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TripMap(journey: recorded, location: location),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Show my location'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Location services are turned off.'), findsOneWidget);
      // The snack bar slides in first.
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Turn on'));
      await tester.pump();
      expect(location.locationSettingsOpened, 1);
      expect(find.byTooltip('Your location'), findsNothing);
    });

    testWidgets('TalkBack reaches the map buttons, outside the map summary', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TripMap(journey: recorded, location: FakeLocationSource()),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.getSemantics(find.byTooltip('About this map')),
        isSemantics(
          tooltip: 'About this map',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byTooltip('Show my location')),
        isSemantics(
          tooltip: 'Show my location',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('no location button without a way to read the location', (
      tester,
    ) async {
      await tester.pumpWidget(app(Scaffold(body: TripMap(journey: recorded))));
      await tester.pump();
      expect(find.byTooltip('Show my location'), findsNothing);
      expect(find.byTooltip('About this map'), findsOneWidget);
    });

    testWidgets('shows the vehicle where its run puts it', (tester) async {
      final ride = recorded.legs.first as TransitLeg;
      final start = ride.origin.plannedTime;
      final run = VehicleRun([
        RunStop(
          id: 'a',
          name: 'A',
          departurePlanned: start,
          position: const GeoPoint(51.44, 7.25),
        ),
        RunStop(
          id: 'b',
          name: 'B',
          arrivalPlanned: start.add(const Duration(minutes: 10)),
          position: const GeoPoint(51.48, 7.22),
        ),
      ]);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TripMap(
              journey: recorded,
              runs: () => FakeVehicleRunRepository(Ok(run)),
              now: () => start.add(const Duration(minutes: 5)),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byTooltip('U35: position estimated from the times'),
        findsOneWidget,
      );
    });

    testWidgets('a live ride is drawn grey as far as its vehicle has come, '
        'with the vehicle on the path', (tester) async {
      final ride = recorded.legs.first as TransitLeg;
      final start = ride.origin.plannedTime;
      // The ride's own stops, so the run contains it.
      final run = VehicleRun([
        RunStop(
          id: ride.originId!.id,
          name: 'A',
          departurePlanned: start,
          position: ride.path.first,
        ),
        RunStop(
          id: ride.destinationId!.id,
          name: 'B',
          arrivalPlanned: start.add(const Duration(minutes: 10)),
          position: ride.path.last,
        ),
      ]);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: TripMap(
              journey: recorded,
              runs: () => FakeVehicleRunRepository(Ok(run)),
              now: () => start.add(const Duration(minutes: 5)),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final outline = Theme.of(
        tester.element(find.byType(FlutterMap)),
      ).colorScheme.outline;
      // The U35's layer; the bus after the walk is live too, but the
      // run does not contain it, so it is drawn whole.
      final live = tester
          .widgetList<PolylineLayer>(find.byType(PolylineLayer))
          .map((layer) => layer.polylines)
          .singleWhere((lines) => lines.length == 2);
      final (covered, ahead) = (live[0], live[1]);
      expect(covered.color, outline);
      expect(ahead.color, isNot(outline));
      // Both halves of the 146 points, meeting at the vehicle.
      expect(covered.points.length + ahead.points.length, greaterThan(146));
      expect(covered.points.last, ahead.points.first);
      final markers = tester
          .widgetList<MarkerLayer>(find.byType(MarkerLayer))
          .expand((layer) => layer.markers)
          .map((marker) => marker.point);
      expect(markers, contains(ahead.points.first));
    });

    group('the card above the map', () {
      final ride = recorded.legs.first as TransitLeg;
      final start = ride.origin.plannedTime;
      final run = VehicleRun([
        RunStop(
          id: ride.originId!.id,
          name: 'Bochum Rathaus',
          departurePlanned: start,
          position: ride.path.first,
        ),
        RunStop(
          id: ride.destinationId!.id,
          name: 'Bochum Hbf',
          arrivalPlanned: start.add(const Duration(minutes: 10)),
          position: ride.path.last,
        ),
      ]);

      Future<void> showAt(WidgetTester tester, Duration since) async {
        await tester.pumpWidget(
          app(
            Scaffold(
              body: TripMap(
                journey: recorded,
                runs: () => FakeVehicleRunRepository(Ok(run)),
                now: () => start.add(since),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      testWidgets('says how far the ride has got, and that it is an '
          'estimate', (tester) async {
        await showAt(tester, const Duration(minutes: 5));
        expect(find.text('U35: 5 of 10 min'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'^0 of 1 stop · Next: Bochum Hbf, ')),
          findsOneWidget,
        );
        // The run is not live data here.
        expect(find.text('By timetable, no live data'), findsOneWidget);
      });

      testWidgets('before the vehicle reaches the stop to board', (
        tester,
      ) async {
        await showAt(tester, const Duration(minutes: -5));
        expect(
          find.text('U35: on the way to ${ride.origin.name}'),
          findsOneWidget,
        );
      });

      testWidgets('is read by TalkBack as one', (tester) async {
        final semantics = tester.ensureSemantics();
        await showAt(tester, const Duration(minutes: 5));
        expect(
          find.bySemanticsLabel(RegExp(r'^U35: 5 of 10 min\s+0 of 1 stop')),
          findsOneWidget,
        );
        semantics.dispose();
      });
    });

    testWidgets('trip details have a map tab only when there is something '
        'to draw', (tester) async {
      await tester.pumpWidget(
        app(JourneyDetailsPage(location: null, journey: recorded, runs: null)),
      );
      expect(find.widgetWithText(Tab, 'Details'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Map'), findsOneWidget);
      // The details come first; the map is built, but not shown.
      expect(find.byType(TripMap), findsNothing);
      expect(find.byType(TripMap, skipOffstage: false), findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Map'));
      await tester.pumpAndSettle();
      expect(find.byType(TripMap), findsOneWidget);
      expect(find.byType(ListView), findsNothing);

      await tester.tap(find.widgetWithText(Tab, 'Details'));
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsOneWidget);

      // The sample journeys have no points: no tabs, only the details.
      await tester.pumpWidget(
        app(JourneyDetailsPage(location: null, journey: directS1, runs: null)),
      );
      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(TripMap, skipOffstage: false), findsNothing);
    });

    testWidgets('a walk opens the map tab from its map button', (tester) async {
      await tester.pumpWidget(
        app(JourneyDetailsPage(location: null, journey: recorded, runs: null)),
      );
      expect(find.byType(TripMap), findsNothing);

      final button = find.byTooltip('Show walk on map').first;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(TripMap), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the map shares the runs of the details and shows vehicles '
        'only while its tab is shown', (tester) async {
      final ride = recorded.legs.first as TransitLeg;
      final start = ride.origin.plannedTime;
      var asked = 0;
      final run = VehicleRun([
        RunStop(
          id: 'a',
          name: 'A',
          departurePlanned: start,
          position: const GeoPoint(51.44, 7.25),
        ),
        RunStop(
          id: 'b',
          name: 'B',
          arrivalPlanned: start.add(const Duration(minutes: 10)),
          position: const GeoPoint(51.48, 7.22),
        ),
      ]);
      await tester.pumpWidget(
        app(
          JourneyDetailsPage(
            location: null,
            journey: recorded,
            runs: () {
              asked++;
              return FakeVehicleRunRepository(Ok(run));
            },
            now: () => start.add(const Duration(minutes: 5)),
          ),
        ),
      );
      await tester.pump();
      final byDetails = asked;
      expect(
        find.byTooltip(
          'U35: position estimated from the times',
          skipOffstage: false,
        ),
        findsNothing,
      );

      await tester.tap(find.widgetWithText(Tab, 'Map'));
      await tester.pump();
      await tester.pump();
      // One request per live ride, shared by both tabs.
      expect(byDetails, greaterThan(0));
      expect(asked, byDetails);
      expect(
        find.byTooltip('U35: position estimated from the times'),
        findsOneWidget,
      );
    });
  });

  group('nearby map', () {
    testWidgets('switches from the list to pins, a pin opens its stop', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          BlocProvider(
            create: (_) => NearbyStopsCubit(
              FakeLocationSource()..permissionGranted = true,
              FakeNearbyStopsRepository(),
            )..load(),
            child: const NearbyStopsView(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(NearbyMap), findsNothing);

      await tester.tap(find.text('Map'));
      await tester.pump();
      await tester.pump();
      // The map lays out once before placing its markers.

      expect(find.byType(NearbyMap), findsOneWidget);
      expect(find.byTooltip('Your location'), findsOneWidget);
      expect(find.byIcon(Icons.location_on), findsNWidgets(nearbyStops.length));
      expect(find.byType(CircleLayer), findsOneWidget);

      await tester.tap(find.byIcon(Icons.location_on).first);
      await tester.pump();
      expect(find.textContaining('40 m away'), findsOneWidget);

      await tester.tap(find.text('List'));
      await tester.pump();
      expect(find.byType(NearbyMap), findsNothing);
    });

    testWidgets('has the map buttons, and TalkBack reaches them', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          BlocProvider(
            create: (_) => NearbyStopsCubit(
              FakeLocationSource()..permissionGranted = true,
              FakeNearbyStopsRepository(),
            )..load(),
            child: const NearbyStopsView(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Map'));
      await tester.pump();
      await tester.pump();

      expect(
        tester.getSemantics(find.byTooltip('About this map')),
        isSemantics(
          tooltip: 'About this map',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byTooltip('Show my location')),
        isSemantics(
          tooltip: 'Show my location',
          isButton: true,
          hasTapAction: true,
        ),
      );
      // Back to the user after panning away: nothing to ask, no error.
      await tester.tap(find.byTooltip('Show my location'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });
}
