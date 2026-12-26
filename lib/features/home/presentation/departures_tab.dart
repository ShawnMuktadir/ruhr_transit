import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';
import 'package:ruhr_transit/features/stop_search/presentation/stop_search_page.dart';

/// The Departures tab: favourite stops and a stop search; a stop opens its
/// live board.
class DeparturesTab extends StatelessWidget {
  const DeparturesTab({this.stops = const StopSearchPanel(), super.key});

  /// The stops and search; tests pass one with their own cubit.
  final Widget stops;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PageTitle.appBar(
        context,
        title: AppLocalizations.of(context).navDepartures,
      ),
      body: stops,
      bottomNavigationBar: const DataAttribution(),
    );
  }
}
