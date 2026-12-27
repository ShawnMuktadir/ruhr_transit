import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/storage/setting_cubit.dart';
import 'package:ruhr_transit/core/widgets/app_sheet.dart';
import 'package:ruhr_transit/core/widgets/heading.dart';
import 'package:ruhr_transit/features/trip_planner/domain/trip_means.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which means of transport the user turned off, saved on the phone and
/// applied to every trip search. Provided above `MaterialApp`.
class ExcludedMeansCubit extends SettingCubit<Set<TripMeans>> {
  ExcludedMeansCubit(SharedPreferencesAsync preferences)
    : super(
        SettingStore(
          preferences,
          key: 'trip_means_excluded_v1',
          defaultValue: const {},
          // Names, so a reordered enum does not change what was saved.
          fromText: (text) => {
            for (final name in text.split(','))
              ...TripMeans.values.where((means) => means.name == name),
          },
          toText: (excluded) => [for (final m in excluded) m.name].join(','),
        ),
      );

  /// Turns [means] on or off. The last one that is on stays on: a trip
  /// needs something to travel with.
  Future<void> toggle(TripMeans means) async {
    final excluded = {...state};
    if (!excluded.remove(means)) {
      if (excluded.length == TripMeans.values.length - 1) return;
      excluded.add(means);
    }
    await set(excluded);
  }

  /// Every means on again, as on a new phone.
  Future<void> reset() => set(const {});

  /// Only trains are on.
  bool get isTrainsOnly => setEquals(state, TripMeans.notTrains);

  /// Only trains, or every means again.
  Future<void> trainsOnly({required bool on}) =>
      set(on ? TripMeans.notTrains : const {});
}

/// "Trains only" with one tap, and every means again with another. VRR
/// returns its few best trips, often by tram or bus; this asks for train
/// routes instead.
class TrainsOnlyChip extends StatelessWidget {
  const TrainsOnlyChip({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<ExcludedMeansCubit>();
    return FilterChip(
      avatar: const Icon(Icons.train),
      label: Text(AppLocalizations.of(context).tripTrainsOnly),
      selected: cubit.isTrainsOnly,
      onSelected: (on) => unawaited(cubit.trainsOnly(on: on)),
    );
  }
}

/// The name of [means] on its tile and in "Without …".
String tripMeansLabel(AppLocalizations l10n, TripMeans means) =>
    switch (means) {
      TripMeans.regionalTrain => l10n.meansRegionalTrain,
      TripMeans.suburbanTrain => l10n.modeSuburbanTrain,
      TripMeans.subway => l10n.modeSubway,
      TripMeans.tram => l10n.modeTram,
      TripMeans.bus => l10n.modeBus,
      TripMeans.onDemand => l10n.meansOnDemand,
      TripMeans.ice => l10n.meansIce,
      TripMeans.intercity => l10n.meansIntercity,
      TripMeans.flixtrain => l10n.meansFlixtrain,
      TripMeans.ferry => l10n.meansFerry,
      TripMeans.other => l10n.meansOther,
    };

/// A small line under the tile of [means], for the ones whose name alone
/// does not say what they cover.
String? tripMeansDetail(AppLocalizations l10n, TripMeans means) =>
    means == TripMeans.other ? l10n.meansOtherDetail : null;

/// The icon of [means] on its tile, like the stops' mode icons.
IconData tripMeansIcon(TripMeans means) => switch (means) {
  TripMeans.regionalTrain => Icons.train,
  TripMeans.suburbanTrain => Icons.directions_railway,
  TripMeans.subway => Icons.subway,
  TripMeans.tram => Icons.tram,
  TripMeans.bus => Icons.directions_bus,
  TripMeans.onDemand => Icons.hail,
  TripMeans.ice => Icons.directions_railway_filled,
  TripMeans.intercity => Icons.train_outlined,
  TripMeans.flixtrain => Icons.directions_transit,
  TripMeans.ferry => Icons.directions_boat,
  TripMeans.other => Icons.emoji_transportation,
};

/// The heading above the tiles: a badge that shows the means one by one,
/// the title, how many are on, and "Reset" while any is off. [trailing]
/// goes at the end, e.g. a scroll hint. Only works below an
/// [ExcludedMeansCubit].
class TripMeansHeader extends StatelessWidget {
  const TripMeansHeader({this.trailing, super.key});

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final excluded = context.watch<ExcludedMeansCubit>().state;
    final all = TripMeans.values.length;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Heading(
          l10n.tripMeansTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          excluded.isEmpty
              ? l10n.tripMeansAllOn
              : l10n.tripMeansSomeOn(all - excluded.length, all),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    // Always laid out, only hidden while everything is on, so the title
    // does not change width and the tiles do not jump under the finger.
    final reset = _Shown(
      shown: excluded.isNotEmpty,
      child: Tooltip(
        message: l10n.tripMeansResetHint,
        child: TextButton.icon(
          onPressed: context.read<ExcludedMeansCubit>().reset,
          icon: const Icon(Icons.restart_alt),
          label: Text(l10n.tripMeansReset),
        ),
      ),
    );
    // Beside the title while there is room; below it at a large text size.
    final large = MediaQuery.textScalerOf(context).scale(10) > 14;
    return Row(
      children: [
        _MeansBadge(excluded: excluded),
        const SizedBox(width: 12),
        Expanded(
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, reset],
                )
              : title,
        ),
        if (!large) reset,
        ?trailing,
      ],
    );
  }
}

/// Shows [child] or keeps its place empty, hidden from taps and TalkBack.
class _Shown extends StatelessWidget {
  const _Shown({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: shown ? 1 : 0,
    duration: const Duration(milliseconds: 200),
    child: ExcludeSemantics(
      excluding: !shown,
      child: IgnorePointer(ignoring: !shown, child: child),
    ),
  );
}

/// A rounded badge that shows the means that are on, one after another.
/// Still, with a general icon, when the device has animations turned off.
class _MeansBadge extends StatefulWidget {
  const _MeansBadge({required this.excluded});

  final Set<TripMeans> excluded;

  /// How long each means shows.
  static const interval = Duration(milliseconds: 2500);

  @override
  State<_MeansBadge> createState() => _MeansBadgeState();
}

class _MeansBadgeState extends State<_MeansBadge> {
  Timer? _timer;
  var _step = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && _timer == null) {
      _timer = Timer.periodic(_MeansBadge.interval, (_) {
        // Not while the page is hidden behind another tab or route.
        if (mounted && TickerMode.valuesOf(context).enabled) {
          setState(() => _step++);
        }
      });
    } else if (!animate) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final on = [
      for (final means in TripMeans.values)
        if (!widget.excluded.contains(means)) means,
    ];
    final icon = _timer == null || on.isEmpty
        ? Icons.commute
        : tripMeansIcon(on[_step % on.length]);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              // The new means rises in, the old one fades away.
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.6),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Icon(
                icon,
                key: ValueKey(icon),
                size: 20,
                color: colors.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tile per means of transport, on while trips may use it: three of
/// the same width in a row, on any phone. Fewer per row only when a word
/// of a name would not fit, e.g. at a large text size, so no word is ever
/// cut. Only works below an [ExcludedMeansCubit].
class TripMeansGrid extends StatelessWidget {
  const TripMeansGrid({super.key});

  static const _spacing = 8.0;

  /// Room for the text inside a tile: its padding on both sides.
  static const _tilePadding = 8.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final excluded = context.watch<ExcludedMeansCubit>().state;
    final cubit = context.read<ExcludedMeansCubit>();
    final style = TripMeansTile.labelStyle(context);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final labels = {
      for (final means in TripMeans.values) means: tripMeansLabel(l10n, means),
    };
    final details = {
      for (final means in TripMeans.values) means: tripMeansDetail(l10n, means),
    };
    // The widest single word: a tile may wrap between words, not inside.
    var widestWord = 0.0;
    void measure(Iterable<String> texts, TextStyle? style) {
      for (final word in texts.expand((t) => t.split(' '))) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: direction,
          textScaler: scaler,
        )..layout();
        if (painter.width > widestWord) widestWord = painter.width;
        painter.dispose();
      }
    }

    measure(labels.values, style);
    measure(details.values.nonNulls, TripMeansTile.detailStyle(context));
    return LayoutBuilder(
      builder: (context, constraints) {
        double columnWidth(int columns) =>
            (constraints.maxWidth - (columns - 1) * _spacing) / columns;
        final columns = [3, 2].firstWhere(
          (n) => columnWidth(n) - 2 * _tilePadding >= widestWord,
          orElse: () => 1,
        );
        const means = TripMeans.values;
        return Column(
          children: [
            for (var start = 0; start < means.length; start += columns)
              Padding(
                padding: EdgeInsets.only(top: start == 0 ? 0 : _spacing),
                // Tiles in a row share the height of the tallest.
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = start; i < start + columns; i++) ...[
                        if (i > start) const SizedBox(width: _spacing),
                        Expanded(
                          child: i < means.length
                              ? TripMeansTile(
                                  icon: tripMeansIcon(means[i]),
                                  label: labels[means[i]]!,
                                  detail: details[means[i]],
                                  selected: !excluded.contains(means[i]),
                                  onTap: () => cubit.toggle(means[i]),
                                )
                              // Keeps the last row's tiles as wide as the
                              // others.
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A means of transport that can be turned on and off: filled while on,
/// outlined while off.
class TripMeansTile extends StatelessWidget {
  const TripMeansTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.detail,
    super.key,
  });

  final IconData icon;
  final String label;

  /// A small line under [label], e.g. what "Others" covers.
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  static TextStyle? labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge;

  static TextStyle? detailStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected
        ? colors.onSecondaryContainer
        : colors.onSurfaceVariant;
    return Semantics(
      button: true,
      toggled: selected,
      label: detail == null ? label : '$label, $detail',
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.secondaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? BorderSide.none
              : BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TripMeansGrid._tilePadding,
                vertical: 10,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: foreground),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: labelStyle(context)?.copyWith(color: foreground),
                  ),
                  if (detail case final detail?)
                    Text(
                      detail,
                      textAlign: TextAlign.center,
                      style: detailStyle(context)?.copyWith(color: foreground),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Without ICE, Bus" while some means are off; nothing otherwise, so a
/// filter is never forgotten.
class TripMeansNote extends StatelessWidget {
  const TripMeansNote(this.excluded, {super.key});

  final Set<TripMeans> excluded;

  @override
  Widget build(BuildContext context) {
    if (excluded.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final names = [
      for (final means in TripMeans.values)
        if (excluded.contains(means)) tripMeansLabel(l10n, means),
    ].join(', ');
    return Row(
      children: [
        Icon(
          Icons.filter_alt_outlined,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            l10n.tripMeansWithout(names),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// The tiles in a sheet, from the results; a change searches again.
abstract final class TripMeansSheet {
  static Future<void> show(BuildContext context) => AppSheet.show<void>(
    context,
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    // The sheet's route is outside the page's providers.
    builder: (sheet) => BlocProvider.value(
      value: context.read<ExcludedMeansCubit>(),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [TripMeansHeader(), SizedBox(height: 12), TripMeansGrid()],
      ),
    ),
  );
}
