import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/connectivity/offline_banner.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/error/failure_message.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/app_loader.dart';
import 'package:ruhr_transit/core/widgets/cards.dart';
import 'package:ruhr_transit/core/widgets/centered_message.dart';
import 'package:ruhr_transit/core/widgets/clock_time.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';
import 'package:ruhr_transit/core/widgets/line_badge.dart';
import 'package:ruhr_transit/core/widgets/now_builder.dart';
import 'package:ruhr_transit/core/widgets/optional_provider.dart';
import 'package:ruhr_transit/core/widgets/place_name.dart';
import 'package:ruhr_transit/core/widgets/platform_chip.dart';
import 'package:ruhr_transit/core/widgets/show_message.dart';
import 'package:ruhr_transit/core/widgets/translate.dart';
import 'package:ruhr_transit/core/widgets/transport_mode_icon.dart';
import 'package:ruhr_transit/core/widgets/two_line_title.dart';
import 'package:ruhr_transit/features/departures/domain/departure.dart';
import 'package:ruhr_transit/features/departures/domain/departure_repository.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_cubit.dart';
import 'package:ruhr_transit/features/departures/presentation/departures_state.dart';
import 'package:ruhr_transit/features/departures/presentation/show_cancelled_cubit.dart';
import 'package:ruhr_transit/features/favourites/presentation/favourite_stop_button.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminder_tile.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminders_cubit.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/stop_actions.dart';
import 'package:ruhr_transit/features/widget_sync/domain/widget_sync.dart';

/// Composition root of the departure board: creates the cubit and starts
/// loading, then hands over to [DeparturesView], which tests can pump with
/// their own cubit.
class DeparturesPage extends StatelessWidget {
  const DeparturesPage({required this.stop, super.key});

  final Stop stop;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => DeparturesCubit(
        getIt<DepartureRepository>(),
        stop.id,
        widgetSync: getIt<WidgetSync>(),
      )..load(),
      child: DeparturesView(stop: stop),
    );
  }
}

class DeparturesView extends StatelessWidget {
  const DeparturesView({required this.stop, super.key});

  final Stop stop;

  Future<void> _showOnWidget(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<DeparturesCubit>();
    final canAdd = await cubit.showOnWidget(stop);
    messenger.showMessage(
      l10n.widgetShown(stop.fullName),
      action: canAdd
          ? SnackBarAction(label: l10n.widgetAdd, onPressed: cubit.addWidget)
          : null,
    );
  }

  /// Retries what failed when the phone is back online.
  @override
  Widget build(BuildContext context) => OnReconnect(
    onReconnect: () {
      final cubit = context.read<DeparturesCubit>();
      switch (cubit.state) {
        case DeparturesFailed():
        case DeparturesLoaded(refreshFailure: _?):
          unawaited(cubit.refresh());
        case _:
      }
    },
    child: _ReloadWhenBack(child: Builder(builder: _build)),
  );

  Widget _build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<DeparturesCubit>();
    // Null in tests of the page alone: cancelled departures then show.
    final showCancelled = context.maybeWatch<ShowCancelledCubit>();
    return Scaffold(
      // The stop's name in full, its town below: an app bar cuts a long
      // "Bochum, Hbf/Boulevard" off after a few letters.
      appBar: TwoLineTitle.appBar(
        context,
        title: stop.name.isolatedIn(context),
        subtitle: stop.locality?.isolatedIn(context),
        semanticsLabel: stop.fullName,
        actions: [
          FavouriteStopButton(stop),
          // Pull-to-refresh is not discoverable or usable for everyone.
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.refresh,
            onPressed: cubit.refresh,
          ),
          if (cubit.hasWidget || showCancelled != null)
            PopupMenuButton<void>(
              itemBuilder: (context) => [
                if (showCancelled != null)
                  CheckedPopupMenuItem(
                    checked: showCancelled.state,
                    onTap: () => showCancelled.set(!showCancelled.state),
                    child: Text(l10n.departuresShowCancelled),
                  ),
                if (cubit.hasWidget)
                  PopupMenuItem(
                    onTap: () => _showOnWidget(context),
                    child: Text(l10n.widgetShow),
                  ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PlanFromStopButton(stop),
            ),
          ),
          Expanded(
            child: BlocConsumer<DeparturesCubit, DeparturesState>(
              listenWhen: (_, state) =>
                  state is DeparturesLoaded && state.refreshFailure != null,
              listener: (context, state) {
                final failure = (state as DeparturesLoaded).refreshFailure!;
                ScaffoldMessenger.of(
                  context,
                ).showMessage(failureMessage(l10n, failure));
              },
              builder: (context, state) => switch (state) {
                DeparturesLoading() => const AppLoader(),
                DeparturesFailed(:final failure) => CenteredMessage.retry(
                  failureMessage(l10n, failure),
                  onRetry: cubit.load,
                ),
                // Checks every 30 s which departures have left; loads nothing.
                DeparturesLoaded() => NowBuilder(
                  every: const Duration(seconds: 30),
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _UpdatedAt(state),
                      ..._shown(
                        context,
                        cubit.stillToCome(state),
                        showCancelled: showCancelled?.state ?? true,
                        board: (shown) => Expanded(
                          child: _Board(
                            shown,
                            stop: stop,
                            onRefresh: cubit.refresh,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: const DataAttribution(),
    );
  }
}

/// Loads the board again when the user comes back to it after a while: to
/// the app, to its tab, or from a page opened on top of it. Hidden tabs and
/// covered pages have their tickers off, which tells when it shows again.
class _ReloadWhenBack extends StatefulWidget {
  const _ReloadWhenBack({required this.child});

  final Widget child;

  @override
  State<_ReloadWhenBack> createState() => _ReloadWhenBackState();
}

class _ReloadWhenBackState extends State<_ReloadWhenBack> {
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_visible) _back();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) _back();
    _visible = visible;
  }

  void _back() => unawaited(context.read<DeparturesCubit>().revisited());

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// [board] with the departures to show, and how many cancelled ones are
/// hidden, so a hidden one is never mistaken for one that is not there.
List<Widget> _shown(
  BuildContext context,
  List<Departure> departures, {
  required bool showCancelled,
  required Widget Function(List<Departure> shown) board,
}) {
  if (showCancelled) return [board(departures)];
  final shown = [
    for (final departure in departures)
      if (!departure.isCancelled) departure,
  ];
  final hidden = departures.length - shown.length;
  final theme = Theme.of(context);
  return [
    if (hidden > 0)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: Text(
          AppLocalizations.of(context).departuresCancelledHidden(hidden),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    board(shown),
  ];
}

/// When the board was fetched. Stays visible while scrolling, so an
/// outdated board can never be mistaken for a live one.
class _UpdatedAt extends StatelessWidget {
  const _UpdatedAt(this.state);

  final DeparturesLoaded state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final time = formatClockTime(context, state.fetchedAt);
    final color = state.isOutdated
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    // A live region: TalkBack announces when the board turns outdated,
    // which otherwise only shows as colour and an icon.
    return Semantics(
      liveRegion: state.isOutdated,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            if (state.isOutdated) ...[
              Icon(Icons.cloud_off, size: 16, color: color),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                state.isOutdated
                    ? l10n.departuresOutdated(time)
                    : l10n.departuresUpdatedAt(time),
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board(this.departures, {required this.stop, required this.onRefresh});

  final Stop stop;

  final List<Departure> departures;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stacked = departures.isNotEmpty && _stacked(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: departures.isEmpty
          // Scrollable itself, so pull-to-refresh works on an empty board.
          ? CenteredMessage(l10n.departuresEmpty)
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: departures.length,
              itemBuilder: (context, index) => ListCard(
                child: _DepartureTile(
                  departures[index],
                  stop,
                  stacked: stacked,
                ),
              ),
            ),
    );
  }

  /// Whether line, destination and time are too tight side by side: the
  /// destination then wraps mid-word ("Schürbank-str."), so it goes below
  /// line and time instead. One answer for the whole board, so all rows
  /// look alike. Depends on the screen width (360 dp phones are common),
  /// the text size and the widest badge ("Train ICE 203").
  bool _stacked(BuildContext context) {
    final text = MediaQuery.textScalerOf(context);
    if (text.scale(10) >= 13) return true;
    final screen = MediaQuery.sizeOf(context).width;
    final badge = departures
        .map((d) => LineBadge.widthOf(context, d.line, d.mode))
        .fold<double>(0, math.max);
    final time = TextPainter(
      text: TextSpan(
        text: '88:88 +88',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      textDirection: Directionality.of(context),
      textScaler: text,
    )..layout();
    final timeWidth = math.min(screen * 0.3, time.width);
    time.dispose();
    // Card margins and padding, and the gaps between the three columns.
    final destination =
        screen - listCardMargin.horizontal - 32 - badge - timeWidth - 32;
    return destination < text.scale(120);
  }
}

class _DepartureTile extends StatelessWidget {
  const _DepartureTile(this.departure, this.stop, {required this.stacked});

  final Departure departure;
  final Stop stop;

  /// Destination below line and time, as the three are too tight in a row.
  final bool stacked;

  /// Sets or removes a reminder; null when there is nothing to offer: no
  /// reminders here (tests of a single page), cancelled, or too late.
  VoidCallback? _onTap(
    BuildContext context,
    RemindersCubit? cubit,
    bool isSet,
  ) {
    if (cubit == null || departure.isCancelled) return null;
    final leads = cubit.leadsBefore(departure.time);
    if (leads.isEmpty && !isSet) return null;
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final use24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    return () => unawaited(
      chooseReminder(
        context,
        cubit: cubit,
        leads: leads,
        label: (lead) => l10n.reminderBeforeDeparture(lead.inMinutes),
        set: (lead) => cubit.addForDeparture(
          departure,
          stop,
          lead: lead,
          languageCode: languageCode,
          use24HourFormat: use24HourFormat,
        ),
        remove: switch (cubit.reminderForDeparture(departure, stop)) {
          final reminder? => () => unawaited(cubit.remove(reminder)),
          null => null,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final reminders = context.maybeWatch<RemindersCubit>();
    final isSet = reminders?.reminderForDeparture(departure, stop) != null;
    final onTap = _onTap(context, reminders, isSet);
    final notes = [
      if (departure.isCancelled)
        l10n.departureCancelled
      else if (departure.isChangedRun)
        l10n.changedRun,
      // German, so isolated in the Arabic layout.
      for (final note in departure.notes) note.isolatedIn(context),
    ];
    final theme = Theme.of(context);
    final destination = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Three lines: a German name can be one long word
        // ("Knappschafts-Krankenhaus").
        Text(
          departure.destination.isolatedIn(context),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(
            decoration: departure.isCancelled
                ? TextDecoration.lineThrough
                : null,
          ),
        ),
        if (notes.isNotEmpty)
          Text(
            notes.join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: departure.isCancelled
                  ? colors.error
                  : colors.onSurfaceVariant,
            ),
          ),
        // VRR's reasons are German; "Cancelled" is the app's own.
        if (departure.notes.isNotEmpty)
          TranslateButton(departure.notes.join('\n')),
      ],
    );
    // A plain layout rather than a ListTile: ListTile fixes the height of
    // its trailing widget, which cuts off time and platform at large font
    // sizes. For TalkBack it is one item with a fixed order, whichever
    // layout is shown.
    return Semantics(
      container: true,
      button: onTap != null,
      label: [
        _departureSummary(context, departure),
        if (isSet) l10n.reminderOnDepartureSet,
      ].join(', '),
      onTap: onTap,
      onTapHint: onTap == null ? null : l10n.reminderOnDeparture,
      // The row reads as one sentence, which hides its translate button.
      customSemanticsActions: Translate.semanticsAction(
        context,
        departure.notes.join('\n'),
      ),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Flexible: "Autobús 354" or "Трамвай 310" at
                          // large text is wider than half a phone; the
                          // badge then wraps instead of pushing the time
                          // off screen.
                          Flexible(
                            child: LineBadge(
                              departure.line,
                              mode: departure.mode,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _TimeAndPlatform(
                              departure,
                              reminderSet: isSet,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      destination,
                    ],
                  )
                : Row(
                    children: [
                      LineBadge(departure.line, mode: departure.mode),
                      const SizedBox(width: 16),
                      Expanded(child: destination),
                      const SizedBox(width: 16),
                      // Bounded, so the delay can move under the time instead
                      // of pushing the row off screen.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.3,
                        ),
                        child: _TimeAndPlatform(departure, reminderSet: isSet),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// "Train 848, Essen Hauptbahnhof, 17:25, 22 min late, Platform 3, notes":
/// what matters at a stop first, in the same order in both layouts.
String _departureSummary(BuildContext context, Departure departure) {
  final l10n = AppLocalizations.of(context);
  final delay = departure.delay?.inMinutes ?? 0;
  return [
    switch (departure.mode) {
      final mode? => '${transportModeLabel(l10n, mode)} ${departure.line}',
      null => departure.line,
    },
    departure.destination,
    formatClockTime(context, departure.plannedTime),
    if (departure.isCancelled)
      l10n.departureCancelled
    else if (delay > 0)
      l10n.departureLate(delay)
    else if (delay < 0)
      l10n.departureEarly(-delay),
    if (departure.isChangedRun && !departure.isCancelled) l10n.changedRun,
    ?platformSpokenLabel(
      l10n,
      departure.platform,
      plannedPlatform: departure.plannedPlatform,
      mode: departure.mode,
    ),
    ...departure.notes,
  ].join(', ');
}

/// Planned time with the delay next to it (`17:13 +12`), and the platform
/// below. Absolute times stay correct however long the board is open.
/// A bell before the time marks a set reminder; it sits in the row, so it
/// never covers the time.
class _TimeAndPlatform extends StatelessWidget {
  const _TimeAndPlatform(this.departure, {this.reminderSet = false});

  final Departure departure;
  final bool reminderSet;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final delayMinutes = departure.delay?.inMinutes ?? 0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (reminderSet)
              Icon(
                Icons.notifications_active,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            Text(
              formatClockTime(context, departure.plannedTime),
              style: theme.textTheme.titleMedium?.copyWith(
                decoration: departure.isCancelled
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            if (!departure.isCancelled && delayMinutes != 0) ...[
              Text(
                delayMinutes > 0 ? '+$delayMinutes' : '$delayMinutes',
                semanticsLabel: delayMinutes > 0
                    ? l10n.departureLate(delayMinutes)
                    : l10n.departureEarly(-delayMinutes),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: delayMinutes > 0 ? theme.colorScheme.error : null,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        if (departure.platform != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: PlatformChip(
              platform: departure.platform,
              plannedPlatform: departure.plannedPlatform,
              mode: departure.mode,
            ),
          ),
      ],
    );
  }
}
