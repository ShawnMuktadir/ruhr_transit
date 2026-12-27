import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/connectivity/offline_banner.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/app_loader.dart';
import 'package:ruhr_transit/core/widgets/centered_message.dart';
import 'package:ruhr_transit/core/widgets/clock_time.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';
import 'package:ruhr_transit/core/widgets/now_builder.dart';
import 'package:ruhr_transit/core/widgets/open_page.dart';
import 'package:ruhr_transit/core/widgets/optional_provider.dart';
import 'package:ruhr_transit/core/widgets/show_message.dart';
import 'package:ruhr_transit/core/widgets/when_shown_again.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journey_button.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_means.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_repository.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_details_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_share.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/route_title.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/stop_actions.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_means_filter.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_cubit.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_state.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_widgets.dart';

/// Composition root of the results; [TripResultsView] is what tests pump.
class TripResultsPage extends StatelessWidget {
  const TripResultsPage({required this.query, super.key});

  final TripQuery query;

  @override
  Widget build(BuildContext context) {
    // The saved means of transport apply to every search, also from saved
    // journeys and reminders.
    final excluded = context.maybeRead<ExcludedMeansCubit>()?.state ?? {};
    return BlocProvider(
      create: (_) => TripResultsCubit(
        getIt<TripRepository>(),
        query.withExcluded(excluded),
      )..load(),
      child: TripResultsView(query: query),
    );
  }
}

class TripResultsView extends StatelessWidget {
  const TripResultsView({required this.query, super.key});

  final TripQuery query;

  /// Retries what failed when the phone is back online, and searches again
  /// when the means of transport change.
  @override
  Widget build(BuildContext context) {
    final page = OnReconnect(
      onReconnect: () {
        final cubit = context.read<TripResultsCubit>();
        if (cubit.state is TripResultsFailed) unawaited(cubit.load());
      },
      // Results left open, e.g. overnight, are searched again on return
      // instead of showing old journeys and delays as current.
      child: WhenShownAgain(
        onShownAgain: () =>
            unawaited(context.read<TripResultsCubit>().revisited()),
        child: Builder(builder: _build),
      ),
    );
    final means = context.maybeRead<ExcludedMeansCubit>();
    if (means == null) return page;
    return BlocListener<ExcludedMeansCubit, Set<TripMeans>>(
      bloc: means,
      listener: (context, excluded) =>
          unawaited(context.read<TripResultsCubit>().changeExcluded(excluded)),
      child: page,
    );
  }

  Widget _build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<TripResultsCubit>();
    final wait = query.leavesNrw ? l10n.tripLeavesNrwWait : null;
    final changeSearch = TripActions.maybeOf(context)?.changeSearch;
    return Scaffold(
      appBar: RouteTitle.appBar(
        context,
        from: query.from.fullName,
        to: query.to.fullName,
        via: query.via?.fullName,
        // Back to the planner with this search, to change it.
        onTitleTap: changeSearch == null ? null : () => changeSearch(query),
        titleTapHint: changeSearch == null ? null : l10n.titleTapChangeSearch,
        actions: [
          if (context.maybeRead<ExcludedMeansCubit>() != null)
            IconButton(
              icon: const Icon(Icons.filter_alt_outlined),
              tooltip: l10n.tripMeansFilter,
              onPressed: () => TripMeansSheet.show(context),
            ),
          // Saved journeys have no stop on the way yet.
          if (query.via == null)
            FavouriteJourneyButton(from: query.from, to: query.to),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.refresh,
            onPressed: cubit.refresh,
          ),
        ],
      ),
      body: BlocConsumer<TripResultsCubit, TripResultsState>(
        listenWhen: (_, state) =>
            state is TripResultsLoaded &&
            (state.laterFailure ??
                    state.earlierFailure ??
                    state.refreshFailure) !=
                null,
        listener: (context, state) {
          final loaded = state as TripResultsLoaded;
          final failure =
              (loaded.laterFailure ??
              loaded.earlierFailure ??
              loaded.refreshFailure)!;
          ScaffoldMessenger.of(context).showFailure(failure);
        },
        builder: (context, state) => _WithMeansNote(
          cubit.query.excluded,
          child: switch (state) {
            TripResultsLoading() => AppLoader(message: wait),
            TripResultsFailed(:final failure) => CenteredMessage.failure(
              failure,
              onRetry: cubit.load,
            ),
            TripResultsLoaded(:final journeys) when journeys.isEmpty =>
              switch (context.maybeRead<ExcludedMeansCubit>()) {
                // The filter, not the route, may be why: say so, with
                // the way out.
                final means? when cubit.query.excluded.isNotEmpty =>
                  _FilteredEmpty(cubit.query.excluded, means),
                _ => CenteredMessage(
                  l10n.tripResultsEmpty,
                  action: OutlinedButton.icon(
                    icon: Icon(
                      cubit.query.time is ArriveBy
                          ? Icons.history
                          : Icons.update,
                    ),
                    label: Text(
                      cubit.query.time is ArriveBy
                          ? l10n.tripSearchEarlier
                          : l10n.tripSearchLater,
                    ),
                    onPressed: cubit.searchShifted,
                  ),
                ),
              },
            final TripResultsLoaded loaded => _JourneyList(
              loaded,
              query: query,
              wait: wait,
            ),
          },
        ),
      ),
      bottomNavigationBar: const DataAttribution(),
    );
  }
}

/// The journeys, with "earlier trips" above and "later trips" below.
///
/// Earlier journeys go above the first one of the search without moving
/// what is on screen: the list is built around that first journey
/// ([CustomScrollView.center]), and what lies before it grows upwards.
class _JourneyList extends StatefulWidget {
  const _JourneyList(this.state, {required this.query, this.wait});

  final TripResultsLoaded state;
  final TripQuery query;

  /// What to say while a slow search runs, see [TripQuery.leavesNrw].
  final String? wait;

  @override
  State<_JourneyList> createState() => _JourneyListState();
}

class _JourneyListState extends State<_JourneyList> {
  static const _center = ValueKey('first-searched');
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // The view starts at the center, so the part above it, with the
    // "earlier trips" button, would be scrolled out of sight.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_controller.hasClients) {
        _controller.jumpTo(_controller.position.minScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadEarlier() async {
    final l10n = AppLocalizations.of(context);
    final view = View.of(context);
    final direction = Directionality.of(context);
    final added = await context.read<TripResultsCubit>().loadEarlier();
    // Seen at once on screen, as the top card moves into view; TalkBack
    // users would not notice it.
    if (added > 0) {
      unawaited(
        SemanticsService.sendAnnouncement(
          view,
          l10n.tripEarlierAdded(added),
          direction,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<TripResultsCubit>();
    final state = widget.state;
    final earlier = state.journeys.sublist(0, state.earlierCount);
    final searched = state.journeys.sublist(state.earlierCount);
    final busy = state.isLoadingEarlier || state.isLoadingLater;
    final theme = Theme.of(context);
    // Rebuilt every 30 seconds, so a journey that leaves while the list is
    // open is marked as departed.
    return NowBuilder(
      every: const Duration(seconds: 30),
      now: cubit.now,
      builder: (context, _) => RefreshIndicator(
        onRefresh: cubit.refresh,
        // Pulling down from the top of the earlier trips, not the center.
        notificationPredicate: (notification) => notification.depth == 0,
        child: CustomScrollView(
          controller: _controller,
          center: _center,
          // Pull to refresh needs the list to scroll even when it is short.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Built from the center upwards: the first child is the lowest.
            SliverList.list(
              children: [
                for (final journey in earlier.reversed)
                  _JourneyCard(
                    journey,
                    query: widget.query,
                    departed: cubit.hasLeft(journey),
                  ),
                _MoreControl(
                  label: l10n.tripEarlier,
                  icon: Icons.expand_less,
                  isLoading: state.isLoadingEarlier,
                  // VRR had nothing more before the first one shown.
                  onPressed: busy || state.noEarlier ? null : _loadEarlier,
                  note: state.noEarlier ? l10n.tripNoEarlier : null,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    l10n.departuresUpdatedAt(
                      formatClockTime(context, state.fetchedAt),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            SliverList.list(
              key: _center,
              children: [
                for (final journey in searched)
                  _JourneyCard(
                    journey,
                    query: widget.query,
                    departed: cubit.hasLeft(journey),
                  ),
                if (state.isLoadingLater)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: AppLoader(message: widget.wait),
                  )
                else
                  _MoreControl(
                    label: l10n.tripLater,
                    icon: Icons.expand_more,
                    onPressed: busy ? null : cubit.loadLater,
                    note: state.noLater ? l10n.tripNoLater : null,
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Earlier trips" or "Later trips": a button, with a spinner while it
/// loads and a short [note] when the last try found nothing.
class _MoreControl extends StatelessWidget {
  const _MoreControl({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.isLoading = false,
    this.note,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          OutlinedButton.icon(
            icon: isLoading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(icon),
            label: Text(label),
            onPressed: isLoading ? null : onPressed,
          ),
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                note,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard(
    this.journey, {
    required this.query,
    this.departed = false,
  });

  final Journey journey;
  final TripQuery query;

  /// Has left already (shown among earlier trips): marked, and in grey so
  /// it does not read as one to take. Grey keeps each colour's brightness,
  /// so the contrast stays as it was.
  final bool departed;

  static const _greyscale = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  /// Opens the journey's details, from a new search when the results are
  /// outdated, so its times and delays are current.
  Future<void> _open(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final current = await context.read<TripResultsCubit>().current(journey);
    if (current == null) {
      messenger.showMessage(l10n.tripNoLongerOffered);
      return;
    }
    unawaited(
      navigator.openPage(JourneyDetailsPage(journey: current, query: query)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final transfers = journey.transfers;
    final notices = journey.notices.length;
    final warning = journey.hasWarning;
    final noticeColor = warning
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    // One node for TalkBack: the summary sentence plus the tap and long-press
    // actions, instead of every time, badge and chevron on its own.
    return MergeSemantics(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        clipBehavior: Clip.antiAlias,
        shape: replacementOutline(context, journey),
        child: InkWell(
          onTap: () => unawaited(_open(context)),
          onLongPress: () =>
              JourneyShareSheet.show(context, journey, query: query),
          child: Semantics(
            label: [
              if (departed) l10n.tripDeparted,
              journeySummary(context, journey),
            ].join(', '),
            onLongPressHint: l10n.tripShareHint,
            excludeSemantics: true,
            child: ColorFiltered(
              colorFilter: departed
                  ? _greyscale
                  // Changes nothing, but keeps the widget tree the same, so
                  // the card keeps its state when it turns grey.
                  : const ColorFilter.mode(Color(0x00000000), BlendMode.dst),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (departed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.history,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                l10n.tripDeparted,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    JourneyDate(journey),
                    Row(
                      children: [
                        Expanded(child: JourneyTimes(journey)),
                        const SizedBox(width: 8),
                        Text(
                          formatTripDuration(l10n, journey.duration),
                          style: theme.textTheme.titleSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    JourneyLines(journey),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          transfers == 0
                              ? l10n.tripDirect
                              : l10n.tripTransfers(transfers),
                          style: theme.textTheme.bodySmall,
                        ),
                        PlatformChangeNote(journey),
                        if (journey.hasReplacement) const ReplacementBusTag(),
                        if (journey.hasChangedRun)
                          Text(
                            l10n.changedRun,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        if (journey.isTimetableOnly)
                          Text(
                            l10n.tripTimetableOnly,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        // Red with a warning icon only when a notice affects
                        // the ride; most are about lifts and stops.
                        if (notices > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                warning
                                    ? Icons.warning_amber
                                    : Icons.info_outline,
                                size: 16,
                                color: noticeColor,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  warning
                                      ? '${l10n.tripNotices(notices)} · '
                                            '${l10n.noticeAffectsTrip}'
                                      : l10n.tripNotices(notices),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: noticeColor,
                                    fontWeight: warning
                                        ? FontWeight.bold
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// No trips while some means of transport are off. Names what is on when
/// that is short ("only Flixtrain, Others"), else what is off, and offers
/// to search with all of them or to change the filter. No search without
/// the filter by itself: VRR allows only queries the user starts.
class _FilteredEmpty extends StatelessWidget {
  const _FilteredEmpty(this.excluded, this.means);

  final Set<TripMeans> excluded;
  final ExcludedMeansCubit means;

  /// Up to this many means on are listed by name.
  static const _maxListed = 3;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String names(bool Function(TripMeans) where) => [
      for (final m in TripMeans.values)
        if (where(m)) tripMeansLabel(l10n, m),
    ].join(', ');
    final on = TripMeans.values.length - excluded.length;
    return CenteredMessage(
      on <= _maxListed
          ? l10n.tripResultsEmptyOnly(names((m) => !excluded.contains(m)))
          : l10n.tripResultsEmptyWithout(names(excluded.contains)),
      icon: Icons.filter_alt_off_outlined,
      action: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Turning them on searches again (the page listens).
          FilledButton.tonal(
            onPressed: () => means.set(const {}),
            child: Text(l10n.tripMeansAll, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => TripMeansSheet.show(context),
            child: Text(l10n.tripMeansChange),
          ),
        ],
      ),
    );
  }
}

/// [child] with "Without …" above it while some means of transport are off.
class _WithMeansNote extends StatelessWidget {
  const _WithMeansNote(this.excluded, {required this.child});

  final Set<TripMeans> excluded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final means = context.maybeRead<ExcludedMeansCubit>();
    if (means == null && excluded.isEmpty) return child;
    // With "trains only" on, the chip says it; the list of what is off
    // would be long.
    final trainsOnly = setEquals(excluded, TripMeans.notTrains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (means != null)
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
            child: TrainsOnlyChip(),
          ),
        if (excluded.isNotEmpty && !trainsOnly)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TripMeansNote(excluded),
          ),
        Expanded(child: child),
      ],
    );
  }
}
