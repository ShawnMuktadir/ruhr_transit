import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/di/injection.dart';
import 'package:ruhr_transit/core/error/failure_message.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/app_loader.dart';
import 'package:ruhr_transit/core/widgets/cards.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';
import 'package:ruhr_transit/core/widgets/line_badge.dart';
import 'package:ruhr_transit/core/widgets/open_page.dart';
import 'package:ruhr_transit/core/widgets/place_name.dart';
import 'package:ruhr_transit/core/widgets/show_message.dart';
import 'package:ruhr_transit/core/widgets/translate.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journey_button.dart';
import 'package:ruhr_transit/features/nearby_stops/domain/location_source.dart';
import 'package:ruhr_transit/features/reminders/presentation/reminder_tile.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';
import 'package:ruhr_transit/features/trip_planner/domain/change_risk.dart';
import 'package:ruhr_transit/features/trip_planner/domain/journey.dart';
import 'package:ruhr_transit/features/trip_planner/domain/ride_progress.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_query.dart';
import 'package:ruhr_transit/features/trip_planner/domain/vehicle_run_repository.dart';
import 'package:ruhr_transit/features/trip_planner/domain/walk_to_stop.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/journey_share.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/live_runs.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/ride_stops.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/route_title.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/stop_actions.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_map.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_notices.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_results_page.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/trip_widgets.dart';
import 'package:ruhr_transit/features/trip_planner/presentation/walk_directions.dart';

/// Every leg of one journey, with the time to change between rides.
class JourneyDetailsPage extends StatefulWidget {
  const JourneyDetailsPage({
    required this.journey,
    this.query,
    this.runs = _runRepository,
    this.location = _locationSource,
    this.now = DateTime.now,
    super.key,
  });

  final Journey journey;

  /// What was searched; its stops can be saved as a favourite journey.
  final TripQuery? query;

  /// Makes one repository per ride for its vehicle's whole run (one each,
  /// so their refreshes do not cancel each other); tests pass a fake, null
  /// shows the rides without their runs.
  final VehicleRunRepository Function()? runs;

  /// Reads the user's location for the map's "show my location" button;
  /// null shows no button.
  final LocationSource Function()? location;

  /// The clock the vehicles' positions are calculated for.
  final DateTime Function() now;

  static VehicleRunRepository _runRepository() => getIt<VehicleRunRepository>();

  static LocationSource _locationSource() => getIt<LocationSource>();

  @override
  State<JourneyDetailsPage> createState() => _JourneyDetailsPageState();
}

class _JourneyDetailsPageState extends State<JourneyDetailsPage>
    with SingleTickerProviderStateMixin {
  /// "Details" and "Map"; the tabs only show when there is a map.
  late final TabController _tabs;

  /// The live rides' runs, shared by the rides, the changes and the map;
  /// null when the page shows no runs.
  LiveRuns? _live;

  /// Asks again every 30 seconds whether rides are live: a ride on screen
  /// moves from "upcoming" to "live" to "ended" while the page stays open.
  Timer? _tick;

  /// The walk a "show on map" tap asked the map to zoom to.
  final _mapFocus = ValueNotifier<Leg?>(null);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    if (widget.runs case final runs?) {
      _live = LiveRuns(runs, now: widget.now)..addListener(_onRuns);
      _tick = Timer.periodic(
        const Duration(seconds: 30),
        (_) => setState(() {}),
      );
    }
  }

  void _onRuns() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    _live?.dispose();
    _mapFocus.dispose();
    _tabs.dispose();
    super.dispose();
  }

  /// Opens trips from where [change] gets off to the destination, leaving
  /// when it arrives there; null without the search or the stop.
  VoidCallback? _searchOnFrom(Change change) {
    final query = widget.query;
    final from = alightingStopOf(change.from);
    if (query == null || from == null) return null;
    return () {
      final arrival = change.arrival;
      final onward = TripQuery(
        from: from,
        to: query.to,
        // Already there, or the time is in the past: from now.
        time: arrival.isAfter(widget.now())
            ? DepartAt(arrival.toLocal())
            : const LeaveNow(),
        excluded: query.excluded,
      );
      unawaited(context.openPage(TripResultsPage(query: onward)));
    };
  }

  /// Switches to the map, zoomed to [walk].
  void _showOnMap(WalkLeg walk) {
    // Cleared first, so a second tap on the same walk zooms again.
    _mapFocus
      ..value = null
      ..value = walk;
    _tabs.animateTo(1);
  }

  /// The changes with the live times of the rides' runs where loaded.
  List<Change> _changes(Journey journey) {
    final live = _live;
    DateTime? at(TransitLeg ride, {required bool arrival}) {
      final state = live?.loaded(ride);
      if (state == null) return null;
      final on = rideOnRun(ride, state.run);
      if (on == null) return null;
      final stops = state.run.stops;
      return arrival ? stops[on.alight].arrival : stops[on.board].departure;
    }

    return changesOf(
      journey,
      arrivalOf: (ride) => at(ride, arrival: true),
      departureOf: (ride) => at(ride, arrival: false),
    );
  }

  /// The trip with the walk to its first ride, once the user asked for it.
  Journey? _withWalk;
  WalkLeg? _walk;
  var _finding = false;

  /// Only on the user's tap: it sends the location to VRR, and may ask for
  /// the permission.
  Future<void> _findWay(TripActions actions, Stop stop) async {
    final walk = actions.walkToStop();
    setState(() => _finding = true);
    final result = await walk.find(stop);
    if (!mounted) return;
    setState(() => _finding = false);

    final l10n = AppLocalizations.of(context);
    void say(String message) =>
        ScaffoldMessenger.of(context).showMessage(message);
    switch (result) {
      case WalkFound(:final journey):
        final route = journey.legs.whereType<WalkLeg>().firstOrNull;
        if (route == null) {
          say(l10n.stopWalkNotFound);
          return;
        }
        final withWalk = withWalkToFirstRide(widget.journey, route);
        setState(() {
          _withWalk = withWalk;
          _walk = withWalk.legs.first as WalkLeg;
        });
      case WalkNoLocation(:final problem):
        showHereProblem(context, problem, walk.finder);
      case WalkNotFound():
        say(l10n.stopWalkNotFound);
      case WalkFailed(:final failure):
        say(failureMessage(l10n, failure));
    }
  }

  /// The row offering the way to the first stop: only for a trip that
  /// starts with a ride, in the app (not in a test of the page alone).
  Widget? _wayToFirstStop(BuildContext context) {
    final actions = TripActions.maybeOf(context);
    final first = widget.journey.legs.first;
    if (actions == null || first is! TransitLeg || _withWalk != null) {
      return null;
    }
    final stop = boardingStopOf(first);
    if (stop == null) return null;
    // The trip starts at the stop the user chose to start from: they plan
    // to be there, and from far away VRR finds no walk to it anyway.
    if (widget.query?.from case final from?
        when from.id == stop.id || from.fullName == stop.fullName) {
      return null;
    }
    final l10n = AppLocalizations.of(context);
    return ListCard(
      child: ListTile(
        leading: const Icon(Icons.directions_walk),
        title: Text(l10n.tripWayToStop(first.origin.name)),
        subtitle: Text(l10n.tripWayFromHere),
        trailing: _finding
            ? const AppLoader.small()
            : const Icon(Icons.chevron_right),
        onTap: _finding ? null : () => unawaited(_findWay(actions, stop)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final journey = _withWalk ?? widget.journey;
    final query = widget.query;
    final live = _live;
    final changes = _changes(journey);
    final atRisk = changes
        .where((change) => change.risk == ChangeRisk.atRisk)
        .firstOrNull;
    final wayToFirstStop = _wayToFirstStop(context);
    final l10n = AppLocalizations.of(context);
    final notices = journey.notices;
    final withMap = hasMap(journey);
    final onMap = withMap && _tabs.index == 1;
    final appBar = RouteTitle.appBar(
      context,
      from: query?.from.fullName ?? journey.legs.first.origin.name,
      to: query?.to.fullName ?? journey.legs.last.destination.name,
      via: query?.via?.fullName,
      bottom: withMap
          ? TabBar(
              controller: _tabs,
              tabs: [
                Tab(text: l10n.tripTabDetails),
                Tab(text: l10n.mapTitle),
              ],
            )
          : null,
      actions: [
        IconButton(
          icon: const Icon(Icons.share_outlined),
          tooltip: l10n.tripShare,
          onPressed: () =>
              JourneyShareSheet.show(context, journey, query: query),
        ),
        // Saved journeys have no stop on the way yet.
        if (query case final query? when query.via == null)
          FavouriteJourneyButton(from: query.from, to: query.to),
      ],
    );
    final details = ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        ListCard(
          child: ListTile(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [JourneyDate(journey), JourneyTimes(journey)],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    formatTripDuration(l10n, journey.duration),
                    if (journey.legs.every((leg) => leg is WalkLeg))
                      l10n.tripWalkOnly
                    else if (journey.transfers == 0)
                      l10n.tripDirect
                    else
                      l10n.tripTransfers(journey.transfers),
                    if (journey.isTimetableOnly) l10n.tripTimetableOnlyDetail,
                  ].join(' · '),
                ),
                PlatformChangeNote(journey),
              ],
            ),
          ),
        ),
        if (atRisk != null)
          ChangeAtRiskCard(atRisk, onSearch: _searchOnFrom(atRisk)),
        ReminderTile(journey, query: query),
        if (notices.isNotEmpty) ListCard(child: TripNoticesSection(notices)),
        const SizedBox(height: 4),
        ?wayToFirstStop,
        ..._legsWithChanges(
          journey.legs,
          changes,
          live,
          widget.now,
          opened: _walk,
          onShowOnMap: withMap ? _showOnMap : null,
        ),
      ],
    );
    return Scaffold(
      appBar: appBar,
      // Both tabs stay built, so the list keeps where it was scrolled and
      // the map where it was zoomed. Tabs are switched by tapping only:
      // a swipe on the map moves the map.
      body: withMap
          ? IndexedStack(
              index: _tabs.index,
              children: [
                details,
                TripMap(
                  journey: journey,
                  live: live,
                  now: widget.now,
                  showVehicles: onMap,
                  focus: _mapFocus,
                  location: widget.location?.call(),
                ),
              ],
            )
          : details,
      bottomNavigationBar: const DataAttribution(),
    );
  }

  /// The legs, with a change row before every ride that follows another
  /// ride. Walks in between count towards the change time.
  static List<Widget> _legsWithChanges(
    List<Leg> legs,
    List<Change> changes,
    LiveRuns? live,
    DateTime Function() now, {
    WalkLeg? opened,
    void Function(WalkLeg walk)? onShowOnMap,
  }) {
    final widgets = <Widget>[];
    final changeTo = {for (final change in changes) change.to: change};
    for (final leg in legs) {
      switch (leg) {
        case WalkLeg():
          widgets.add(
            ListCard(
              child: _WalkTile(
                leg,
                // The whole journey, or the way the user just asked for.
                showDirections: legs.length == 1 || identical(leg, opened),
                onShowOnMap: onShowOnMap == null || legLine(leg).length < 2
                    ? null
                    : () => onShowOnMap(leg),
              ),
            ),
          );
        case TransitLeg():
          if (changeTo[leg] case final change?) {
            widgets.add(_ChangeTile(change));
          }
          widgets.add(
            AccentCard(
              // Keeps its run and open rows when the walk appears above it.
              key: ObjectKey(leg),
              mode: leg.mode,
              child: _RideTile(leg, live: live, now: now),
            ),
          );
      }
    }
    return widgets;
  }
}

class _RideTile extends StatelessWidget {
  const _RideTile(this.leg, {required this.now, this.live});

  final TransitLeg leg;
  final LiveRuns? live;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Side by side when they fit, else the direction goes below: at
          // large text on a narrow phone the badge alone can fill the row.
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LineBadge(leg.line, mode: leg.mode),
              Text(
                l10n.tripDirection(leg.direction),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
          if (leg.isReplacement)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: ReplacementBusTag(detail: true),
            ),
          if (leg.isChangedRun)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.changedRunDetail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 8),
          RideStops(leg, live: live, now: now),
          for (final note in leg.notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (leg.notes.isNotEmpty) TranslateButton(leg.notes.join('\n')),
          GetOffAlertTile(leg),
        ],
      ),
    );
  }
}

class _WalkTile extends StatelessWidget {
  const _WalkTile(this.leg, {this.showDirections = false, this.onShowOnMap});

  final WalkLeg leg;

  /// Opens the walk on the map; null without a map.
  final VoidCallback? onShowOnMap;

  /// The whole journey is this walk, so its directions are open.
  final bool showDirections;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final minutes = leg.duration.inMinutes;
    final tile = ListTile(
      dense: true,
      leading: const Icon(Icons.directions_walk),
      title: Text(switch (leg.distanceMeters) {
        final meters? => l10n.tripWalkDistance(minutes, meters),
        null => l10n.tripWalk(minutes),
      }),
      subtitle: Text(
        '${leg.origin.name.isolatedIn(context)} ${routeArrow(context)} '
        '${leg.destination.name.isolatedIn(context)}',
      ),
      trailing: switch (onShowOnMap) {
        final onPressed? => IconButton(
          icon: const Icon(Icons.map_outlined),
          tooltip: l10n.walkShowOnMap,
          onPressed: onPressed,
        ),
        null => null,
      },
    );
    if (leg.steps.isEmpty) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tile,
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 4),
          child: WalkDirections(
            steps: leg.steps,
            paths: leg.stationPaths,
            initiallyExpanded: showDirections,
          ),
        ),
      ],
    );
  }
}

/// Time between arriving and the next ride, flagged when walking leaves
/// less than [shortConnection] to spare, or no time at all.
class _ChangeTile extends StatelessWidget {
  const _ChangeTile(this.change);

  final Change change;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final risk = change.risk;
    final color = risk == ChangeRisk.ok ? null : theme.colorScheme.error;
    final tile = ListTile(
      dense: true,
      leading: Icon(
        risk == ChangeRisk.ok
            ? Icons.transfer_within_a_station
            : Icons.warning_amber,
        color: color,
      ),
      title: Text(switch (risk) {
        ChangeRisk.ok => l10n.tripChange(change.gap.inMinutes),
        ChangeRisk.short => [
          l10n.tripChange(change.gap.inMinutes),
          l10n.tripShortChange,
        ].join(' · '),
        ChangeRisk.atRisk => l10n.changeAtRisk,
      }, style: TextStyle(color: color)),
      subtitle: risk == ChangeRisk.atRisk
          ? Text(changeAtRiskDetail(l10n, change))
          : null,
    );
    // A change inside a station: its way is on the ride before.
    final steps = change.from.transferSteps;
    if (steps.isEmpty) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tile,
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 4),
          child: WalkDirections(steps: steps, paths: change.from.transferPaths),
        ),
      ],
    );
  }
}

/// Why [change] is at risk: the walk against the time left, or that the
/// next ride leaves before this one arrives.
String changeAtRiskDetail(AppLocalizations l10n, Change change) {
  if (change.gap <= Duration.zero) return l10n.changeAtRiskGone;
  // Rounded up: a walk of 90 seconds needs 2 minutes, not 1.
  final walk = (change.walking.inSeconds + 59) ~/ 60;
  return l10n.changeAtRiskTimes(walk, change.gap.inMinutes);
}

/// At the top of trip details while a change is at risk, so it is seen
/// without scrolling. Read by TalkBack as one item, and announced when it
/// appears.
class ChangeAtRiskCard extends StatelessWidget {
  const ChangeAtRiskCard(this.change, {this.onSearch, super.key});

  final Change change;

  /// Searches on from where the user gets off; no button when null.
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final onSearch = this.onSearch;
    final message = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.warning_amber, color: colors.onErrorContainer),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.changeAtRiskAt(change.to.origin.name),
                style: text.titleSmall?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  changeAtRiskDetail(l10n, change),
                  l10n.changeAtRiskHint,
                ].join(' '),
                style: text.bodyMedium?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: listCardMargin,
      child: Material(
        color: colors.errorContainer,
        shape: CardTheme.of(context).shape,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The message as one item, announced when it appears; the
              // button stays its own item.
              Semantics(
                container: true,
                liveRegion: true,
                child: MergeSemantics(child: message),
              ),
              if (onSearch != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onErrorContainer,
                    ),
                    icon: const Icon(Icons.alt_route),
                    label: Text(
                      l10n.changeSearchOnFrom(change.from.destination.name),
                    ),
                    onPressed: onSearch,
                  ),
                )
              else
                const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
