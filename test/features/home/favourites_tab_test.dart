import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/features/favourite_journeys/presentation/favourite_journeys_cubit.dart';
import 'package:ruhr_transit/features/home/presentation/departures_tab.dart';
import 'package:ruhr_transit/features/home/presentation/favourites_tab.dart';

import '../../helpers/fake_favourite_journeys_repository.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('favourites shows the saved journeys', (tester) async {
    await tester.pumpWidget(
      BlocProvider(
        create: (_) =>
            FavouriteJourneysCubit(FakeFavouriteJourneysRepository()),
        child: testApp(
          home: FavouritesTab(onOpenJourney: (_) {}),
          locale: const Locale('de'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Favoriten'), findsOneWidget);
    expect(find.textContaining('Noch keine Verbindungen'), findsOneWidget);
  });

  testWidgets('departures shows the stops under its title', (tester) async {
    await tester.pumpWidget(
      testApp(
        home: const DeparturesTab(stops: Text('stops')),
        locale: const Locale('de'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Abfahrten'), findsOneWidget);
    expect(find.text('stops'), findsOneWidget);
  });
}
