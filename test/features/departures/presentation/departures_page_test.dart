import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/domain/transport_mode.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/line_badge.dart';
import 'package:ruhr_transit/core/widgets/platform_chip.dart';
import 'package:ruhr_transit/features/departures/domain/departure.dart';
import 'package:ruhr_transit/features/departures/domain/departure_board.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_cubit.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_page.dart';
import 'package:ruhr_transit/features/favourites/presentation/favourites_cubit.dart';

import '../../../helpers/board_title.dart';
import '../../../helpers/fake_departure_repository.dart';
import '../../../helpers/fake_favourites_repository.dart';
import '../../../helpers/fake_stop_repository.dart';
import '../../../helpers/fake_widget_sync.dart';

void main() {
  late FakeDepartureRepository repository;
  late FakeFavouritesRepository favourites;
  late FakeWidgetSync widgetSync;
  late DateTime now;

  setUp(() {
    now = boardTime;
    repository = FakeDepartureRepository();
    favourites = FakeFavouritesRepository();
    widgetSync = FakeWidgetSync();
  });

  /// [visible] stands for the board's tab or page being shown; false is a
  /// hidden tab or a page covered by another.
  Future<void> pumpPage(
    WidgetTester tester, {
    double textScale = 1,
    ValueNotifier<bool>? visible,
  }) async {
    final board = BlocProvider(
      create: (_) => DeparturesCubit(
        repository,
        bochumHbf.id,
        now: () => now,
        widgetSync: widgetSync,
      )..load(),
      child: const DeparturesView(stop: bochumHbf),
    );
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => FavouritesCubit(favourites, initial: favourites.saved),
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Times are shown in the device time zone, which differs between
          // machines; 24-hour format at least fixes the pattern.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              alwaysUse24HourFormat: true,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: visible == null
              ? board
              : ValueListenableBuilder(
                  valueListenable: visible,
                  builder: (_, shown, child) =>
                      TickerMode(enabled: shown, child: child!),
                  child: board,
                ),
        ),
      ),
    );
    await tester.pump();
  }

  String localTime(DateTime utc) {
    final local = utc.toLocal();
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }

  group('rows on narrow and wide screens', () {
    Future<Rect> destinationAt(WidgetTester tester, double width) async {
      tester.view
        ..physicalSize = Size(width * 3, 2400)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      repository.autoReply = Ok([delayedRe16]);
      await pumpPage(tester);
      await tester.pump();
      return tester.getRect(find.text(delayedRe16.destination));
    }

    testWidgets('on a 360 dp phone the destination goes below the line', (
      tester,
    ) async {
      final destination = await destinationAt(tester, 360);
      final badge = tester.getRect(find.byType(LineBadge).first);
      expect(destination.top, greaterThanOrEqualTo(badge.bottom));
      // Whole words, not cut mid-word: it gets the row's full width.
      expect(destination.width, greaterThan(200));
    });

    testWidgets('on a wide screen line, destination and time share a row', (
      tester,
    ) async {
      final destination = await destinationAt(tester, 600);
      final badge = tester.getRect(find.byType(LineBadge).first);
      expect(destination.left, greaterThan(badge.right));
    });
  });

  testWidgets('shows the stop name and the board with attribution', (
    tester,
  ) async {
    repository.autoReply = Ok([delayedRe16, cancelledRe11, movedU35]);
    await pumpPage(tester);

    expect(repository.stopIds, [bochumHbf.id]);
    expect(findBoardTitle('Bochum, Hbf'), findsOneWidget);
    expect(find.textContaining('RE16', findRichText: true), findsOneWidget);
    expect(find.text('Essen Hauptbahnhof'), findsOneWidget);
    expect(find.text(localTime(delayedRe16.plannedTime)), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);
    expect(find.text('Vorfahrt eines anderen Zuges'), findsOneWidget);
    expect(find.textContaining('All information without guarantee'), findsOne);
    expect(find.text('Updated ${localTime(boardTime)}'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsNothing);
  });

  testWidgets('the title is the stop over its town, also at large text', (
    tester,
  ) async {
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester, textScale: 2);

    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text(bochumHbf.name),
    );
    expect(title, findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Bochum')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('marks cancelled departures and platform changes', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    repository.autoReply = Ok([cancelledRe11, movedU35]);
    await pumpPage(tester);

    expect(find.text('Cancelled'), findsOneWidget);
    final cancelledTime = tester.widget<Text>(
      find.text(localTime(cancelledRe11.plannedTime)),
    );
    expect(cancelledTime.style?.decoration, TextDecoration.lineThrough);
    expect(
      find.bySemanticsLabel(
        RegExp(r'Platform change: Platform 3 \(U\) instead of 4 \(U\)'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  // Seen at Bochum Hbf for 05:03: the RE1 to Hamm cancelled and a
  // replacement train without a platform.
  testWidgets('marks a changed run, also for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    final replacement = Departure(
      line: 'RE1',
      mode: TransportMode.train,
      destination: 'Hamm (Westf.) Hbf',
      plannedTime: DateTime.utc(2026, 10, 25, 17, 30),
      isChangedRun: true,
    );
    repository.autoReply = Ok([delayedRe16, replacement]);
    await pumpPage(tester);

    expect(find.text('Changed run'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^Train RE1, Hamm .*, Changed run$')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('reads each departure as one sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    repository.autoReply = Ok([delayedRe16, cancelledRe11]);
    await pumpPage(tester);

    final re16 = localTime(delayedRe16.plannedTime);
    final re11 = localTime(cancelledRe11.plannedTime);
    expect(
      find.bySemanticsLabel(
        'Train RE16, Essen Hauptbahnhof, $re16, 12 min late, Platform 3, '
        'Vorfahrt eines anderen Zuges',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Train RE11, Kassel Bahnhof Wilhelmshöhe, $re11, Cancelled, '
        'Platform 5',
      ),
      findsOneWidget,
    );

    // The same order when the row is stacked at large text.
    await pumpPage(tester, textScale: 2);
    expect(
      find.bySemanticsLabel(RegExp('^Train RE16, Essen Hauptbahnhof, ')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  // Seen on the phone: a board kept in the Favourites tab still showed
  // "Updated 20:36" and its departures at 21:29.
  group('a board left open', () {
    testWidgets('drops a departure once it has left, without loading', (
      tester,
    ) async {
      repository.autoReply = Ok([delayedRe16, movedU35]);
      await pumpPage(tester);
      await tester.pump();
      expect(find.text(delayedRe16.destination), findsOneWidget);

      // RE16 leaves at 17:25 by estimate.
      now = DateTime.utc(2026, 10, 25, 17, 27);
      await tester.pump(const Duration(seconds: 30));

      expect(find.text(delayedRe16.destination), findsNothing);
      expect(find.text(movedU35.destination), findsOneWidget);
      expect(repository.stopIds, hasLength(1));
    });

    testWidgets('loads again when shown again after two minutes', (
      tester,
    ) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      repository.autoReply = Ok([delayedRe16]);
      await pumpPage(tester, visible: visible);
      await tester.pump();

      // Another tab after a minute: still fresh, nothing to load.
      visible.value = false;
      await tester.pump();
      now = boardTime.add(const Duration(minutes: 1));
      visible.value = true;
      await tester.pump();
      expect(repository.stopIds, hasLength(1));

      visible.value = false;
      await tester.pump();
      now = boardTime.add(const Duration(minutes: 5));
      repository.autoReply = Ok([movedU35]);
      visible.value = true;
      await tester.pump();
      await tester.pump();

      expect(repository.stopIds, hasLength(2));
      expect(find.text(movedU35.destination), findsOneWidget);
    });

    testWidgets('loads again when the app comes back after a while', (
      tester,
    ) async {
      repository.autoReply = Ok([delayedRe16]);
      await pumpPage(tester);
      await tester.pump();

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      now = boardTime.add(const Duration(minutes: 10));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();

      expect(repository.stopIds, hasLength(2));
    });
  });

  testWidgets('shows the empty board', (tester) async {
    repository.autoReply = const Ok([]);
    await pumpPage(tester);

    expect(find.text('No departures from this stop right now.'), findsOne);
  });

  testWidgets('shows the error and retries', (tester) async {
    repository.autoReply = const Err(NetworkFailure());
    await pumpPage(tester);
    expect(find.textContaining('No internet connection'), findsOneWidget);

    repository.autoReply = Ok([delayedRe16]);
    await tester.tap(find.text('Try again'));
    await tester.pump();

    expect(repository.stopIds, hasLength(2));
    expect(find.textContaining('RE16', findRichText: true), findsOneWidget);
  });

  testWidgets('pull to refresh updates the board', (tester) async {
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester);

    repository.autoReply = Ok([delayedRe16, movedU35]);
    await tester.fling(
      find.textContaining('RE16', findRichText: true),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(repository.stopIds, hasLength(2));
    expect(find.textContaining('U35', findRichText: true), findsOneWidget);
  });

  testWidgets('a failed refresh keeps the board and shows a snack bar', (
    tester,
  ) async {
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester);

    repository.autoReply = const Err(TimeoutFailure());
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(find.textContaining('RE16', findRichText: true), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining('not responding'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the star adds and removes the stop from favourites', (
    tester,
  ) async {
    repository.autoReply = const Ok([]);
    await pumpPage(tester);
    expect(find.byIcon(Icons.star), findsNothing);

    await tester.tap(find.byTooltip('Add to favourites'));
    await tester.pump();

    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(favourites.saved, [bochumHbf]);

    await tester.tap(find.byTooltip('Remove from favourites'));
    await tester.pump();

    expect(find.byIcon(Icons.star_border), findsOneWidget);
    expect(favourites.saved, isEmpty);
  });

  testWidgets('without a connection shows the saved board as outdated', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final savedAt = DateTime.utc(2026, 10, 25, 16, 50);
    repository
      ..autoReply = const Err(NetworkFailure())
      ..savedBoard = DepartureBoard([movedU35], fetchedAt: savedAt);
    await pumpPage(tester);

    expect(find.textContaining('U35', findRichText: true), findsOneWidget);
    expect(
      find.text('Not updated: departures as of ${localTime(savedAt)}'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    // TalkBack announces the change, which is otherwise colour and icon.
    expect(
      tester.getSemantics(find.textContaining('Not updated')),
      isSemantics(isLiveRegion: true),
    );
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining('No internet connection'),
      ),
      findsOneWidget,
    );

    // Back online: the board is live again.
    repository.autoReply = Ok([delayedRe16]);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();

    expect(find.textContaining('RE16', findRichText: true), findsOneWidget);
    expect(find.text('Updated ${localTime(boardTime)}'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsNothing);
    semantics.dispose();
  });

  testWidgets('the menu shows the stop and its board on the widget', (
    tester,
  ) async {
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester);

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show on home-screen widget'));
    await tester.pumpAndSettle();

    final (stop, board) = widgetSync.shown.single;
    expect(stop, bochumHbf);
    expect(board?.departures, [delayedRe16]);
    expect(board?.fetchedAt, boardTime);
    expect(
      find.text('“Bochum, Hbf” is shown on the home-screen widget'),
      findsOneWidget,
    );
    // No widget can be pinned here, so no action is offered.
    expect(find.text('Add widget'), findsNothing);
  });

  testWidgets('without a widget (iOS) the menu is not there', (tester) async {
    widgetSync.isAvailable = false;
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester);

    expect(find.byType(PopupMenuButton<void>), findsNothing);
  });

  testWidgets('offers to add the widget if the launcher can', (tester) async {
    widgetSync.canAdd = true;
    repository.autoReply = const Err(NetworkFailure());
    await pumpPage(tester);

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show on home-screen widget'));
    await tester.pumpAndSettle();

    // Without a board, the widget gets the stop only.
    expect(widgetSync.shown.single.$2, isNull);
    await tester.tap(find.text('Add widget'));
    expect(widgetSync.addCount, 1);
  });

  testWidgets('at large text the destination moves below line and time', (
    tester,
  ) async {
    repository.autoReply = Ok([delayedRe16]);
    await pumpPage(tester);
    final badge = find.byType(LineBadge);
    final destination = find.text('Essen Hauptbahnhof');
    // Side by side at normal size ...
    expect(
      tester.getTopLeft(destination).dx,
      greaterThan(tester.getTopRight(badge).dx),
    );

    await pumpPage(tester, textScale: 2);

    // ... below at 200 %, where three columns break words apart.
    expect(
      tester.getTopLeft(destination).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(badge).dy),
    );
  });

  testWidgets('below each other, the times line up whatever the badge', (
    tester,
  ) async {
    final bus349 = Departure(
      line: '349',
      mode: TransportMode.bus,
      destination: 'Blankensteiner Str.',
      plannedTime: DateTime.utc(2026, 10, 25, 17, 15),
      platform: '03',
      plannedPlatform: '03',
    );
    repository.autoReply = Ok([delayedRe16, bus349]);
    // Tall, so both cards are on screen.
    tester.view.physicalSize = const Size(480, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 130 %: below each other already. The test font is wide, so "Bus 349"
    // is narrower than half the row and "Train RE16" is not.
    await pumpPage(tester, textScale: 1.3);

    final chips = find.byType(PlatformChip);
    expect(chips, findsNWidgets(2));
    final badges = find.byType(LineBadge);
    // Badges of different widths ...
    expect(
      tester.getSize(badges.at(0)).width,
      isNot(tester.getSize(badges.at(1)).width),
    );
    // ... and still both times and platforms end at the card's edge.
    expect(
      tester.getTopRight(chips.at(0)).dx,
      tester.getTopRight(chips.at(1)).dx,
    );
  });
}
