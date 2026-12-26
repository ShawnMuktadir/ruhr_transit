import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/core/widgets/title_tap.dart';

void main() {
  Widget page({VoidCallback? onTap, String? hint}) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      appBar: AppBar(
        title: TitleTap(onTap: onTap, hint: hint, child: const Text('Title')),
      ),
      body: ListView(
        children: [for (var i = 0; i < 100; i++) ListTile(title: Text('$i'))],
      ),
    ),
  );

  testWidgets('a tap on the title scrolls the list back to the top', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsNothing);

    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('jumps when animations are off', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: page(),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Title'));
    await tester.pump();
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('screen readers hear what the tap does', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(page());
    expect(
      tester.getSemantics(find.text('Title')),
      isSemantics(hasTapAction: true, onTapHint: 'scroll to the top'),
    );
    semantics.dispose();
  });

  testWidgets('onTap and hint replace scrolling to the top', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      page(onTap: () => taps++, hint: 'change the search'),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('0'), findsNothing);
    expect(
      tester.getSemantics(find.text('Title')),
      isSemantics(hasTapAction: true, onTapHint: 'change the search'),
    );
    semantics.dispose();
  });
}
