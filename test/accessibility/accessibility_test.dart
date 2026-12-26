import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/map/base_map.dart';
import 'package:ruhr_transit/core/theme/app_theme.dart';
import 'package:ruhr_transit/features/departures/domain/departure.dart';
import 'package:ruhr_transit/features/departures/domain/departure_board.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_cubit.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_page.dart';
import 'package:ruhr_transit/features/favourite_journeys/domain/favourite_journey.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/favourites/presentation/favourites_cubit.dart';
import 'package:ruhr_transit/features/home/presentation/favourites_tab.dart';
import 'package:ruhr_transit/features/home/presentation/home_shell.dart';
import 'package:ruhr_transit/features/language/presentation/locale_cubit.dart';
import 'package:ruhr_transit/features/legal/presentation/legal_page.dart';
import 'package:ruhr_transit/features/nearby_stops/domain/location_source.dart';
import 'package:ruhr_transit/features/nearby_stops/presentation/nearby_stops_cubit.dart';
import 'package:ruhr_transit/features/nearby_stops/presentation/nearby_stops_page.dart';
import 'package:ruhr_transit/features/onboarding/presentation/onboarding_cubit.dart';
import 'package:ruhr_transit/features/onboarding/presentation/onboarding_page.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_cubit.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_page.dart';
import 'package:ruhr_transit/features/recent_stops/presentation/recent_stops_cubit.dart';
import 'package:ruhr_transit/features/reminders/domain/reminder.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_cubit.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_page.dart';
import 'package:ruhr_transit/features/settings/presentation/settings_page.dart';
import 'package:ruhr_transit/features/settings/presentation/theme_cubit.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop_repository.dart';
import 'package:ruhr_transit/features/stop_search/presentation/stop_search_cubit.dart';
import 'package:ruhr_transit/features/stop_search/presentation/stop_search_page.dart';
import 'package:ruhr_transit/features/trip_planner/data/trip_mapper.dart';
import 'package:ruhr_transit/features/trip_planner/domain/current_location_finder.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_means.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run.dart';
import 'package:ruhr_transit/features/trip_planner/domain/walk_to_stop.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_details_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/stop_actions.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_map.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_means_filter.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_page.dart';
import 'package:ruhr_transit/features/weather/domain/weather.dart';
import 'package:ruhr_transit/features/weather/domain/weather_repository.dart';
import 'package:ruhr_transit/features/weather/presentation/weather_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/fake_departure_repository.dart';
import '../helpers/fake_favourite_journeys_repository.dart';
import '../helpers/fake_favourites_repository.dart';
import '../helpers/fake_nearby_stops.dart';
import '../helpers/fake_recent_stops_repository.dart';
import '../helpers/fake_reminders.dart';
import '../helpers/fake_settings.dart';
import '../helpers/fake_stop_repository.dart';
import '../helpers/fake_trip_repository.dart';
import '../helpers/fake_vehicle_run_repository.dart';
import '../helpers/fake_weather_repository.dart';
import '../helpers/fixtures.dart';

/// Every screen, in light and dark, at 100, 130 and 200 % font size, on a
/// phone-sized screen: no layout overflow (an overflow fails the test by
/// itself), and Android's tap target, label and contrast guidelines.
void main() {
  // The disk cache needs a plugin that does not run in tests.
  setUpAll(
    () => BaseMap.tileProvider = () => NetworkTileProvider(
      cachingProvider: const DisabledMapCachingProvider(),
    ),
  );

  // The home screen's planner makes its weather chip through get_it.
  setUp(
    () => getIt
      ..registerSingleton<LocationSource>(
        FakeLocationSource()..permissionGranted = true,
      )
      ..registerFactory<WeatherRepository>(FakeWeatherRepository.new)
      ..registerFactory<StopRepository>(FakeStopRepository.new),
  );
  tearDown(getIt.reset);

  /// [page] with reminders, at a time before the sample journey leaves.
  Widget reminders(
    Widget page, {
    List<Reminder> saved = const [],
    DateTime? at,
  }) => BlocProvider(
    create: (_) => RemindersCubit(
      FakeReminderRepository(saved),
      FakeReminderAlarms(),
      FakeReminderNotifier(),
      now: () => at ?? DateTime.utc(2026, 11, 2, 6),
    ),
    child: page,
  );

  Reminder reminderForS1() => Reminder.forJourney(
    directS1,
    id: 1,
    lead: const Duration(minutes: 10),
    languageCode: 'de',
    use24HourFormat: true,
  )!;

  Widget tripWithWay() => TripActions(
    planFrom: (_) {},
    walkToStop: () => WalkToStop(
      CurrentLocationFinder(FakeLocationSource(), FakeStopRepository()),
      FakeTripRepository()
        ..walkReply = Ok(
          mapTripResponse(readEfaFixtureJson('trip_walk_only')).first,
        ),
    ),
    child: JourneyDetailsPage(
      journey: mapTripResponse(
        readEfaFixtureJson('trip_bochum_dortmund'),
      ).first,
      runs: null,
    ),
  );

  /// The recorded trip on the map halfway through its first ride, with
  /// the card saying how far it has got.
  Widget rideUnderway() {
    final journey = mapTripResponse(readEfaFixtureJson('trip_with_walk')).first;
    final ride = journey.legs.first as TransitLeg;
    final start = ride.origin.plannedTime;
    final run = VehicleRun([
      RunStop(
        id: ride.originId!.id,
        name: ride.origin.name,
        departurePlanned: start,
        position: ride.path.first,
      ),
      RunStop(
        id: ride.destinationId!.id,
        name: ride.destination.name,
        arrivalPlanned: start.add(const Duration(minutes: 10)),
        position: ride.path.last,
      ),
    ], isRealtime: true);
    return TripMap(
      journey: journey,
      runs: () => FakeVehicleRunRepository(Ok(run)),
      now: () => start.add(const Duration(minutes: 5)),
    );
  }

  /// A recorded trip with every point, so trip details have a map tab.
  Widget tripWithMap() => JourneyDetailsPage(
    journey: mapTripResponse(readEfaFixtureJson('trip_with_walk')).first,
    runs: null,
  );

  Widget nearby() => BlocProvider(
    create: (_) => NearbyStopsCubit(
      FakeLocationSource()..permissionGranted = true,
      FakeNearbyStopsRepository(),
    )..load(),
    child: const NearbyStopsView(),
  );

  Widget planner(WeatherCubit weather) => BlocProvider(
    create: (_) => TripFormCubit(),
    child: BlocProvider(
      create: (_) => weather..load(),
      child: const TripFormView(showWeather: true),
    ),
  );

  Widget onboarding() => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => LocaleCubit(FakeLanguageRepository())),
      BlocProvider(
        create: (_) =>
            OnboardingCubit(FakeOnboardingRepository(), completed: false),
      ),
    ],
    child: const OnboardingPage(),
  );

  Widget favouritesTab(FavouritesSegment segment) => FavouritesTab(
    segment: ValueNotifier(segment),
    onOpenJourney: (_) {},
    stops: BlocProvider(
      create: (_) => StopSearchCubit(FakeStopRepository()),
      child: const StopSearchBody(),
    ),
  );

  Widget settings(Widget page) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => LocaleCubit(FakeLanguageRepository())),
      BlocProvider(create: (_) => ThemeCubit(FakeThemeRepository())),
      BlocProvider(
        create: (_) =>
            ProfileCubit(FakeProfileRepository('Kim'), FakeAuthRepository()),
      ),
    ],
    child: page,
  );

  final screens = <String, Widget Function()>{
    // The text on the sky, for every kind of weather.
    for (final sky in WeatherSky.values)
      'trip form, ${sky.name}': () => planner(
        WeatherCubit(
          FakeWeatherRepository(Ok(cloudyWithRain.withSky(sky))),
          FakeLocationSource()..permissionGranted = true,
        ),
      ),
    'welcome': onboarding,
    'language choice': onboarding,
    'start screen without favourites': () => BlocProvider(
      create: (_) => StopSearchCubit(FakeStopRepository()),
      child: const StopSearchView(),
    ),
    'stop picker with favourites and history': () => BlocProvider(
      create: (_) => StopSearchCubit(FakeStopRepository()),
      child: StopSearchView(title: 'Start wählen', onPicked: (_) {}),
    ),
    'start screen with favourites': () => BlocProvider(
      create: (_) => StopSearchCubit(FakeStopRepository()),
      child: const StopSearchView(),
    ),
    'departure board with Plan trip from here': () => TripActions(
      planFrom: (_) {},
      walkToStop: () => throw StateError('Not tapped here'),
      child: BlocProvider(
        create: (_) => DeparturesCubit(
          FakeDepartureRepository()
            ..autoReply = Ok([delayedRe16, cancelledRe11, movedU35]),
          bochumHbf.id,
          now: () => boardTime,
        )..load(),
        child: const DeparturesView(stop: bochumHbf),
      ),
    ),
    'trip details, way to the first stop offered': tripWithWay,
    'trip details, way to the first stop added': tripWithWay,
    'nearby stops with their next departures': () => BlocProvider(
      create: (_) => NearbyStopsCubit(
        FakeLocationSource()..permissionGranted = true,
        FakeNearbyStopsRepository(),
      )..load(),
      child: NearbyStopsView(
        departures: () => FakeDepartureRepository()
          ..autoReply = Ok([
            Departure(
              line: '365',
              destination: 'Bochum Hbf',
              plannedTime: DateTime.now().toUtc().add(
                const Duration(minutes: 9),
              ),
            ),
          ]),
      ),
    ),
    'departure board, reminder options': () => reminders(
      BlocProvider(
        create: (_) => DeparturesCubit(
          FakeDepartureRepository()..autoReply = Ok([delayedRe16]),
          bochumHbf.id,
          now: () => boardTime,
        )..load(),
        child: const DeparturesView(stop: bochumHbf),
      ),
      at: delayedRe16.plannedTime.subtract(const Duration(minutes: 40)),
    ),
    'nearby stops, stars and filter chips': nearby,
    'nearby stops, on the map': nearby,
    'nearby stops, a pin chosen on the map': () => TripActions(
      planFrom: (_) {},
      walkToStop: () => throw StateError('Not tapped here'),
      child: nearby(),
    ),
    'trip on the map, a ride under way': () => Scaffold(body: rideUnderway()),
    'trip on the map': () => Scaffold(
      body: TripMap(
        journey: mapTripResponse(readEfaFixtureJson('trip_with_walk')).first,
      ),
    ),
    'trip on the map, what the map covers': () => Scaffold(
      body: TripMap(
        journey: mapTripResponse(readEfaFixtureJson('trip_with_walk')).first,
      ),
    ),
    'trip details, details and map tabs': tripWithMap,
    'trip details, map tab chosen': tripWithMap,
    'trip details, reminder offered': () =>
        reminders(JourneyDetailsPage(journey: directS1, runs: null)),
    'trip details, choosing a reminder': () =>
        reminders(JourneyDetailsPage(journey: directS1, runs: null)),
    'trip details, reminder set': () => reminders(
      JourneyDetailsPage(journey: directS1, runs: null),
      saved: [reminderForS1()],
    ),
    'reminders, none': () => reminders(const RemindersPage()),
    'reminders, one set': () =>
        reminders(const RemindersPage(), saved: [reminderForS1()]),
    'departure board': () => BlocProvider(
      create: (_) => DeparturesCubit(
        FakeDepartureRepository()
          ..autoReply = Ok([delayedRe16, cancelledRe11, movedU35]),
        bochumHbf.id,
        now: () => boardTime,
      )..load(),
      child: const DeparturesView(stop: bochumHbf),
    ),
    'outdated departure board': () => BlocProvider(
      create: (_) => DeparturesCubit(
        FakeDepartureRepository()
          ..autoReply = const Err(NetworkFailure())
          ..savedBoard = DepartureBoard([
            delayedRe16,
            movedU35,
          ], fetchedAt: boardTime),
        bochumHbf.id,
        now: () => boardTime,
      )..load(),
      child: const DeparturesView(stop: bochumHbf),
    ),
    'nearby stops, approximate': () => BlocProvider(
      create: (_) => NearbyStopsCubit(
        FakeLocationSource()
          ..result = const Located(
            latitude: 51.4,
            longitude: 7.2,
            isApproximate: true,
          ),
        FakeNearbyStopsRepository(),
      )..load(),
      child: const NearbyStopsView(),
    ),
    'nearby stops, permission denied for good': () => BlocProvider(
      create: (_) => NearbyStopsCubit(
        FakeLocationSource()
          ..result = const LocationPermissionDenied(permanently: true),
        FakeNearbyStopsRepository(),
      )..load(),
      child: const NearbyStopsView(),
    ),
    'trip form': () => BlocProvider(
      create: (_) => TripFormCubit()
        ..setFrom(bochumHbf)
        ..setTo(dortmundHbf)
        ..arriveBy(DateTime(2026, 11, 2, 18, 30)),
      child: const TripFormView(),
    ),
    'trip form, some means of transport off': () => BlocProvider(
      create: (_) {
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        return ExcludedMeansCubit(SharedPreferencesAsync())
          ..toggle(TripMeans.ice)
          ..toggle(TripMeans.bus);
      },
      child: BlocProvider(
        create: (_) => TripFormCubit(),
        child: const TripFormView(),
      ),
    ),
    'trip form with the weather': () => planner(
      WeatherCubit(
        FakeWeatherRepository(),
        FakeLocationSource()..permissionGranted = true,
      ),
    ),
    'trip form, weather needs location': () =>
        planner(WeatherCubit(FakeWeatherRepository(), FakeLocationSource())),
    'trip results, waiting, leaving NRW': () {
      const query = TripQuery(from: berlinHbf, to: passauHbf, time: LeaveNow());
      return BlocProvider(
        create: (_) =>
            TripResultsCubit(FakeTripRepository()..pending = Completer(), query)
              ..load(),
        child: const TripResultsView(query: query),
      );
    },
    'trip results, no answer, leaving NRW': () {
      const query = TripQuery(from: berlinHbf, to: passauHbf, time: LeaveNow());
      return BlocProvider(
        create: (_) => TripResultsCubit(
          FakeTripRepository()..replies = [const Err(LeavesNrwFailure())],
          query,
        )..load(),
        child: const TripResultsView(query: query),
      );
    },
    'trip results': () => BlocProvider(
      create: (_) => TripResultsCubit(
        FakeTripRepository(),
        const TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow()),
        now: () => DateTime.utc(2026, 11, 2, 7),
      )..load(),
      child: const TripResultsView(
        query: TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow()),
      ),
    ),
    // Earlier trips with one that has left: marked and in grey, which must
    // keep the contrast. Leaving now, so the clock decides what has left.
    'trip results, a departed earlier trip': () {
      const query = TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        time: LeaveNow(),
      );
      final missed = Journey([
        TransitLeg(
          line: 'RE1',
          direction: 'Hamm (Westf.) Hbf',
          origin: TripStop(
            name: 'Bochum Hbf',
            plannedTime: DateTime.utc(2026, 11, 2, 6, 50),
            estimatedTime: DateTime.utc(2026, 11, 2, 6, 54),
          ),
          destination: TripStop(
            name: 'Dortmund Hbf',
            plannedTime: DateTime.utc(2026, 11, 2, 7, 2),
          ),
          isRealtime: true,
        ),
      ]);
      final cubit = TripResultsCubit(
        FakeTripRepository()
          ..replies = [
            Ok([directS1, withWalk]),
            const Ok([]),
            Ok([missed]),
          ],
        query,
        now: () => DateTime.utc(2026, 11, 2, 7),
      );
      return BlocProvider(
        create: (_) => cubit..load().then((_) => cubit.loadEarlier()),
        child: const TripResultsView(query: query),
      );
    },
    // The U35 between Lennershof and Ruhr-Universität, where the user
    // boards: the stops before are open, with the vehicle marker.
    'journey details': () => JourneyDetailsPage(
      journey: withWalk,
      query: const TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        time: LeaveNow(),
      ),
      runs: FakeVehicleRunRepository.new,
      now: () => DateTime.utc(2026, 11, 2, 7, 20),
    ),
    // The U35 runs late: the change to the bus is at risk, with the
    // search on from Bochum Hbf.
    'journey details, a change at risk': () => JourneyDetailsPage(
      journey: withWalk,
      query: const TripQuery(
        from: bochumHbf,
        to: dortmundHbf,
        time: LeaveNow(),
      ),
      runs: () => FakeVehicleRunRepository(Ok(u35RunLate)),
      now: () => DateTime.utc(2026, 11, 2, 7, 26),
    ),
    'journey details, run unavailable': () =>
        JourneyDetailsPage(journey: withWalk, runs: null),
    'journey details, everything open': () => JourneyDetailsPage(
      journey: withWalk,
      runs: FakeVehicleRunRepository.new,
      now: () => DateTime.utc(2026, 11, 2, 7, 20),
    ),
    'notice text': () => JourneyDetailsPage(journey: withWalk, runs: null),
    'nearby stops, before asking': () => BlocProvider(
      create: (_) =>
          NearbyStopsCubit(FakeLocationSource(), FakeNearbyStopsRepository())
            ..start(),
      child: const NearbyStopsView(),
    ),
    'favourites, no saved journeys': () =>
        favouritesTab(FavouritesSegment.journeys),
    'favourites, saved journeys': () =>
        favouritesTab(FavouritesSegment.journeys),
    'favourites, stops': () => favouritesTab(FavouritesSegment.stops),
    'settings': () =>
        settings(const SettingsPage(packageInfo: fakePackageInfo)),
    'profile': () => settings(const ProfilePage()),
    'privacy policy': () => const LegalPage(LegalDocument.privacy),
    'terms and conditions': () => const LegalPage(LegalDocument.terms),
    'home with navigation bar': () => BlocProvider(
      create: (_) => LocaleCubit(FakeLanguageRepository()),
      child: const HomeShell(),
    ),
  };

  /// Steps to reach a screen that has no page of its own.
  /// Scrolls [finder] into the middle of the list, clear of the bars that
  /// grow with large text, and taps it.
  Future<void> tapInList(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final reach = <String, Future<void> Function(WidgetTester)>{
    'trip details, map tab chosen': (tester) async {
      // The second tab, in every language.
      await tester.tap(find.byType(Tab).last);
      await tester.pumpAndSettle();
    },
    'trip details, way to the first stop added': (tester) =>
        tapInList(tester, find.textContaining('Weg zu')),
    'departure board, reminder options': (tester) async {
      await tester.tap(
        find.textContaining(delayedRe16.line, findRichText: true),
      );
      await tester.pumpAndSettle();
    },
    'trip on the map, what the map covers': (tester) async {
      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();
    },
    'nearby stops, on the map': (tester) async {
      await tester.tap(find.text('Karte'));
      await tester.pump();
      await tester.pump();
    },
    'nearby stops, a pin chosen on the map': (tester) async {
      await tester.tap(find.text('Karte'));
      await tester.pump();
      await tester.pump();
      // A pin clear of the map's credit line, which a taller title bar at
      // large text can move over the first one.
      final credit = tester.getRect(find.textContaining('GeoBasis-DE'));
      final pin = find
          .byIcon(Icons.location_on)
          .evaluate()
          .firstWhere(
            (pin) =>
                tester.getCenter(find.byWidget(pin.widget)).dy < credit.top,
          );
      await tester.tap(find.byWidget(pin.widget));
      await tester.pump();
    },
    'trip details, choosing a reminder': (tester) =>
        tapInList(tester, find.text('Ans Losgehen erinnern')),
    'language choice': (tester) async {
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    },
    // At 2x the row is further down than the list has built yet.
    'journey details, run unavailable': (tester) =>
        tapInList(tester, find.textContaining('Zwischenhalte')),
    'journey details, everything open': (tester) async {
      await tapInList(tester, find.textContaining('Hinweise'));
      await tapInList(tester, find.textContaining('Halt danach'));
    },
    'notice text': (tester) async {
      await tapInList(tester, find.textContaining('Hinweise'));
      await tapInList(tester, find.text(lineNotice.title));
    },
  };

  // 411 dp wide, and 360 dp (a common narrow phone, e.g. 1080 px at
  // 480 dpi) for the screens with the widest rows.
  bool narrowToo(String name) =>
      name.startsWith('departure board') ||
      name.startsWith('trip results') ||
      name.startsWith('journey details') ||
      name.startsWith('trip details');

  /// One screen at one size, brightness and text scale, in [locale]: no
  /// overflow (an overflow fails the test), and the tap target, label and
  /// contrast guidelines.
  void checkScreen(
    String name,
    Widget Function() build, {
    required double pixelRatio,
    required Brightness brightness,
    required double textScale,
    String locale = 'de',
  }) {
    final width = (1080 / pixelRatio).round();
    testWidgets(
      '$name${locale == 'de' ? '' : ' in $locale'}, ${brightness.name}, '
      'text ×$textScale, $width dp',
      (tester) async {
        tester.view
          ..physicalSize = const Size(1080, 2400)
          ..devicePixelRatio = pixelRatio;
        addTearDown(tester.view.reset);
        final semantics = tester.ensureSemantics();
        final favourites = FakeFavouritesRepository(
          name.contains('with favourites') ? [bochumHbf, dortmundHbf] : [],
        );
        // The picker test shows Dortmund as a favourite only.
        if (name.contains('history')) favourites.saved = [dortmundHbf];

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    FavouritesCubit(favourites, initial: favourites.saved),
              ),
              BlocProvider(
                create: (_) => RecentStopsCubit(
                  FakeRecentStopsRepository(),
                  initial: name.contains('history')
                      ? [
                          bochumHbf,
                          const Stop(
                            id: 'de:05913:131',
                            name: 'Hbf',
                            fullName: 'Dortmund, Hbf',
                            locality: 'Dortmund',
                            latitude: 51.5,
                            longitude: 7.4,
                          ),
                        ]
                      : const [],
                ),
              ),
              BlocProvider(
                create: (_) => FavouriteJourneysCubit(
                  FakeFavouriteJourneysRepository([
                    if (name.contains('saved journeys') &&
                        !name.contains('no saved')) ...[
                      FavouriteJourney(
                        from: bochumHbf,
                        to: dortmundHbf,
                        savedAt: DateTime.utc(2026, 11, 2),
                        label: 'Work, RE1 at 7:40',
                      ),
                      FavouriteJourney(
                        from: dortmundHbf,
                        to: bochumHbf,
                        savedAt: DateTime.utc(2026, 11, 2),
                      ),
                    ],
                  ]),
                ),
              ),
              // The planner greets with the profile's name.
              BlocProvider(
                create: (_) => ProfileCubit(
                  FakeProfileRepository('Shawn'),
                  FakeAuthRepository(),
                ),
              ),
            ],
            child: MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  // A still picture, as the sky's movement never settles.
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: build(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await reach[name]?.call(tester);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      },
    );
  }

  for (final MapEntry(key: name, value: build) in screens.entries) {
    for (final pixelRatio in [2.625, if (narrowToo(name)) 3.0]) {
      for (final brightness in Brightness.values) {
        for (final textScale in [1.0, 1.3, 2.0]) {
          checkScreen(
            name,
            build,
            pixelRatio: pixelRatio,
            brightness: brightness,
            textScale: textScale,
          );
        }
      }
    }
  }

  // Spanish, Turkish and Ukrainian run longer than German, Arabic runs right to
  // left: every screen at its tightest, 360 dp and text ×2. Screens reached
  // by tapping German labels are covered in German above.
  for (final locale in ['ar', 'es', 'tr', 'uk']) {
    for (final MapEntry(key: name, value: build) in screens.entries) {
      if (reach.containsKey(name)) continue;
      checkScreen(
        name,
        build,
        pixelRatio: 3,
        brightness: Brightness.light,
        textScale: 2,
        locale: locale,
      );
    }
  }
}
