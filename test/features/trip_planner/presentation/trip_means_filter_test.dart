import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/profile/presentation/profile_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_means.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_form_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_means_filter.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../../helpers/fake_favourite_journeys_repository.dart';
import '../../../helpers/fake_settings.dart';
import '../../../helpers/fake_stop_repository.dart';
import '../../../helpers/fake_trip_repository.dart';
import '../../../helpers/test_app.dart';

const _query = TripQuery(from: bochumHbf, to: dortmundHbf, time: LeaveNow());

void main() {
  late ExcludedMeansCubit means;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    means = ExcludedMeansCubit(SharedPreferencesAsync());
  });
  tearDown(() => means.close());

  Widget app(Widget home) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: means),
      BlocProvider(
        create: (_) =>
            FavouriteJourneysCubit(FakeFavouriteJourneysRepository()),
      ),
      BlocProvider(
        create: (_) =>
            ProfileCubit(FakeProfileRepository(), FakeAuthRepository()),
      ),
    ],
    child: testApp(home: home),
  );

  group('ExcludedMeansCubit', () {
    test('turns means off and on, and saves them', () async {
      await means.toggle(TripMeans.ice);
      await means.toggle(TripMeans.bus);
      await means.toggle(TripMeans.bus);
      expect(means.state, {TripMeans.ice});

      final later = ExcludedMeansCubit(SharedPreferencesAsync());
      addTearDown(later.close);
      await Future<void>.delayed(Duration.zero);
      expect(later.state, {TripMeans.ice});
    });

    test('reset turns every means on again, and saves it', () async {
      await means.toggle(TripMeans.ice);
      await means.toggle(TripMeans.bus);
      await means.reset();
      expect(means.state, isEmpty);

      final later = ExcludedMeansCubit(SharedPreferencesAsync());
      addTearDown(later.close);
      await Future<void>.delayed(Duration.zero);
      expect(later.state, isEmpty);
    });

    test('trains only, and every means again', () async {
      await means.trainsOnly(on: true);
      expect(means.isTrainsOnly, isTrue);
      expect(means.state, {
        TripMeans.subway,
        TripMeans.tram,
        TripMeans.bus,
        TripMeans.onDemand,
        TripMeans.ferry,
        TripMeans.other,
      });

      await means.trainsOnly(on: false);
      expect(means.isTrainsOnly, isFalse);
      expect(means.state, isEmpty);
    });

    test('the last means that is on stays on', () async {
      for (final m in TripMeans.values) {
        await means.toggle(m);
      }
      expect(means.state, hasLength(TripMeans.values.length - 1));
      expect(means.state, isNot(contains(TripMeans.other)));
    });
  });

  testWidgets('the trip form has a tile per means of transport', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 4000)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        BlocProvider(
          create: (_) => TripFormCubit(),
          child: TripFormView(
            pickStop: (context, {required title}) async => null,
          ),
        ),
      ),
    );

    expect(find.byType(TripMeansTile), findsNWidgets(TripMeans.values.length));
    for (final label in [
      'Regional train',
      'S-Bahn',
      'U-Bahn',
      'Tram',
      'Bus',
      'On-demand bus',
      'ICE',
      'IC/EC',
      'Flixtrain',
      'Ferry',
      'Others',
    ]) {
      expect(find.widgetWithText(TripMeansTile, label), findsOneWidget);
    }
    // Others says what it covers, on the tile and to TalkBack.
    final others = find.widgetWithText(TripMeansTile, 'Others');
    expect(
      find.descendant(of: others, matching: find.text('Schwebebahn, TaxiBus')),
      findsOneWidget,
    );
    expect(find.semantics.byLabel('Others, Schwebebahn, TaxiBus'), findsOne);

    await tester.tap(find.widgetWithText(TripMeansTile, 'ICE'));
    await tester.pump();
    expect(means.state, {TripMeans.ice});
    expect(
      tester
          .widget<TripMeansTile>(find.widgetWithText(TripMeansTile, 'ICE'))
          .selected,
      isFalse,
    );
  });

  testWidgets('the heading counts what is on, and Reset turns all back on', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 4000)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        BlocProvider(
          create: (_) => TripFormCubit(),
          child: TripFormView(
            pickStop: (context, {required title}) async => null,
          ),
        ),
      ),
    );
    final all = TripMeans.values.length;

    expect(find.text('All selected'), findsOneWidget);
    expect(find.text('Reset').hitTestable(), findsNothing);

    await tester.tap(find.widgetWithText(TripMeansTile, 'ICE'));
    await tester.tap(find.widgetWithText(TripMeansTile, 'Bus'));
    await tester.pump();
    expect(find.text('${all - 2} of $all selected'), findsOneWidget);
    expect(find.byTooltip('Turn all means of transport back on'), findsOne);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(means.state, isEmpty);
    expect(find.text('All selected'), findsOneWidget);
    expect(find.text('Reset').hitTestable(), findsNothing);
    expect(
      tester
          .widgetList<TripMeansTile>(find.byType(TripMeansTile))
          .every((tile) => tile.selected),
      isTrue,
    );
  });

  group('the heading badge', () {
    Widget header({bool still = false}) => app(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const Scaffold(body: TripMeansHeader()),
      ),
    );

    IconData badge(WidgetTester tester) => tester
        .widget<Icon>(
          find
              .descendant(
                of: find.byType(AnimatedSwitcher),
                matching: find.byType(Icon),
              )
              .last,
        )
        .icon!;

    testWidgets('shows the means that are on, one after another', (
      tester,
    ) async {
      await means.toggle(TripMeans.suburbanTrain);
      await tester.pumpWidget(header());
      expect(badge(tester), tripMeansIcon(TripMeans.regionalTrain));

      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();
      // S-Bahn is off, so it goes on with the U-Bahn.
      expect(badge(tester), tripMeansIcon(TripMeans.subway));

      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pumpAndSettle();
      expect(badge(tester), tripMeansIcon(TripMeans.tram));
    });

    testWidgets('stays still when animations are off', (tester) async {
      await tester.pumpWidget(header(still: true));
      expect(badge(tester), Icons.commute);

      await tester.pump(const Duration(seconds: 10));
      expect(badge(tester), Icons.commute);
    });
  });

  group('the form layout', () {
    Future<void> pumpForm(
      WidgetTester tester, {
      required double width,
      double textScale = 1,
      double height = 2000,
    }) async {
      tester.view
        ..physicalSize = Size(width * 3, height * 3)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: BlocProvider(
                create: (_) => TripFormCubit(),
                child: TripFormView(
                  pickStop: (context, {required title}) async => null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    /// How many tiles share the first row.
    int firstRow(WidgetTester tester) {
      final tops = [
        for (final element in find.byType(TripMeansTile).evaluate())
          tester.getTopLeft(find.byWidget(element.widget)).dy,
      ];
      return tops.where((top) => top == tops.first).length;
    }

    testWidgets('three tiles a row, of the same width', (tester) async {
      // The test font is wider than a phone's, so a wide screen stands in
      // for a phone here.
      await pumpForm(tester, width: 800);

      expect(firstRow(tester), 3);
      final widths = {
        for (final element in find.byType(TripMeansTile).evaluate())
          tester.getSize(find.byWidget(element.widget)).width,
      };
      expect(widths, hasLength(1));
    });

    testWidgets('fewer a row when a word would not fit, never cut', (
      tester,
    ) async {
      await pumpForm(tester, width: 360, textScale: 2);

      expect(firstRow(tester), lessThan(3));
      expect(tester.takeException(), isNull);
    });

    double opacityOf(WidgetTester tester, String tooltip) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;

    double hintOpacity(WidgetTester tester) =>
        opacityOf(tester, 'Show all means of transport');

    testWidgets('an arrow shows the tiles go on below, and scrolls to them', (
      tester,
    ) async {
      await pumpForm(tester, width: 411, height: 700);
      await tester.pump();
      expect(hintOpacity(tester), 1);

      await tester.tap(find.byTooltip('Show all means of transport'));
      await tester.pumpAndSettle();
      expect(hintOpacity(tester), 0);
      expect(find.byType(TripMeansTile).hitTestable(), findsWidgets);
      expect(find.text('Others').hitTestable(), findsOneWidget);
    });

    testWidgets('at the end, a button brings the page back to the top', (
      tester,
    ) async {
      await pumpForm(tester, width: 411, height: 700);
      await tester.pump();
      expect(opacityOf(tester, 'Back to top'), 0);
      expect(find.byTooltip('Back to top').hitTestable(), findsNothing);

      await tester.tap(find.byTooltip('Show all means of transport'));
      await tester.pumpAndSettle();
      expect(opacityOf(tester, 'Back to top'), 1);
      // It leaves the last tiles free.
      expect(find.text('Others').hitTestable(), findsOneWidget);

      await tester.tap(find.byTooltip('Back to top'));
      await tester.pumpAndSettle();
      expect(opacityOf(tester, 'Back to top'), 0);
      expect(hintOpacity(tester), 1);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        0,
      );
    });

    testWidgets('no arrow when everything fits', (tester) async {
      await pumpForm(tester, width: 411);
      await tester.pump();
      expect(hintOpacity(tester), 0);
      expect(opacityOf(tester, 'Back to top'), 0);
    });

    testWidgets('Search comes before the means of transport', (tester) async {
      await pumpForm(tester, width: 411);

      expect(
        tester.getTopLeft(find.text('Search')).dy,
        lessThan(tester.getTopLeft(find.text('Means of transport')).dy),
      );
    });
  });

  group('trip results', () {
    late FakeTripRepository repository;

    setUp(() {
      repository = FakeTripRepository();
      getIt.registerFactory<TripRepository>(() => repository);
    });
    tearDown(getIt.reset);

    testWidgets('search without what is off, and say so', (tester) async {
      await means.toggle(TripMeans.ice);
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();

      expect(repository.queries.first.excluded, {TripMeans.ice});
      expect(find.text('Without ICE'), findsOneWidget);
    });

    testWidgets('no trips with a filter says so and offers all means', (
      tester,
    ) async {
      // Seen on the phone: Bochum → Passau with only Flixtrain and Others.
      for (final m in TripMeans.values) {
        if (m != TripMeans.flixtrain && m != TripMeans.other) {
          await means.toggle(m);
        }
      }
      repository.replies = [
        const Ok([]),
        Ok([directS1]),
      ];
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();

      expect(
        find.textContaining('No trips using only Flixtrain, Others.'),
        findsOneWidget,
      );
      expect(find.text('Change filter'), findsOneWidget);

      await tester.tap(find.text('Search with all means of transport'));
      await tester.pumpAndSettle();

      expect(means.state, isEmpty);
      expect(repository.queries.last.excluded, isEmpty);
      // Searched again without the filter, so neither hint nor note.
      expect(find.text('Search with all means of transport'), findsNothing);
      expect(find.textContaining('Without'), findsNothing);
    });

    testWidgets('with most means on, names the ones that are off', (
      tester,
    ) async {
      await means.toggle(TripMeans.ice);
      repository.replies = [const Ok([])];
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();

      expect(find.textContaining('No trips without ICE.'), findsOneWidget);

      await tester.tap(find.text('Change filter'));
      await tester.pumpAndSettle();
      expect(
        find.byType(TripMeansTile),
        findsNWidgets(TripMeans.values.length),
      );
    });

    testWidgets('no trips without a filter offers to search later', (
      tester,
    ) async {
      repository.replies = [const Ok([])];
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();

      expect(find.text('No trips found between these stops.'), findsOneWidget);
      expect(find.text('Search with all means of transport'), findsNothing);

      await tester.tap(find.text('Search an hour later'));
      await tester.pump();
      expect(repository.queries, hasLength(2));
      expect(repository.queries.last.time, isA<DepartAt>());
    });

    testWidgets('trains only with one tap, and back', (tester) async {
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();

      await tester.tap(find.widgetWithText(FilterChip, 'Trains only'));
      await tester.pumpAndSettle();

      expect(repository.queries.last.excluded, TripMeans.notTrains);
      expect(
        tester.widget<FilterChip>(find.byType(FilterChip)).selected,
        isTrue,
      );
      // The chip says it; no long list of what is off.
      expect(find.textContaining('Without'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Trains only'));
      await tester.pumpAndSettle();

      expect(repository.queries.last.excluded, isEmpty);
      expect(
        tester.widget<FilterChip>(find.byType(FilterChip)).selected,
        isFalse,
      );
    });

    testWidgets('a change in the filter sheet searches again', (tester) async {
      await tester.pumpWidget(app(const TripResultsPage(query: _query)));
      await tester.pump();
      expect(find.textContaining('Without'), findsNothing);

      await tester.tap(find.byTooltip('Choose means of transport'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TripMeansTile, 'Bus'));
      await tester.pumpAndSettle();

      expect(repository.queries.last.excluded, {TripMeans.bus});
      expect(find.text('Without Bus'), findsOneWidget);
    });
  });
}
