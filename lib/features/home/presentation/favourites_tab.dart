import 'package:flutter/material.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';
import 'package:ruhr_transit/core/widgets/page_title.dart';
import 'package:ruhr_transit/features/favourite_journeys/domain/favourite_journey.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_list.dart';

/// The saved journeys. Favourite stops live in the Departures tab.
class FavouritesTab extends StatelessWidget {
  const FavouritesTab({required this.onOpenJourney, super.key});

  final ValueChanged<FavouriteJourney> onOpenJourney;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PageTitle.appBar(
        context,
        title: AppLocalizations.of(context).navFavourites,
      ),
      body: FavouriteJourneysList(onOpen: onOpenJourney),
      bottomNavigationBar: const DataAttribution(),
    );
  }
}
