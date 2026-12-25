import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/map/map_info.dart';

void main() {
  testWidgets('the ⓘ button says in short lines what the map covers', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Stack(children: [MapInfoButton()])),
      ),
    );

    expect(find.byTooltip('About this map'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pumpAndSettle();

    for (final line in [
      'About this map',
      'Germany: full map',
      'Near the border: about 30 km into neighbouring countries',
      'Further away: no map',
      'Map data: BKG (basemap.de, TopPlusOpen) and OpenStreetMap',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });
}
