import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/platform/open_link.dart';
import 'package:ruhr_transit/core/widgets/data_attribution.dart';

import '../../helpers/test_app.dart';

void main() {
  late List<String> opened;
  late bool opens;

  setUp(() {
    opened = [];
    opens = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(linksChannel, (call) async {
          opened.add((call.arguments as Map)['url'] as String);
          return opens;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(linksChannel, null),
  );

  Future<void> pump(WidgetTester tester, Widget credit) async {
    await tester.pumpWidget(
      testApp(
        home: Scaffold(body: ListView(children: [credit])),
      ),
    );
  }

  testWidgets('tapping the credit opens vrr.de', (tester) async {
    await pump(tester, const DataAttribution());
    await tester.tap(find.textContaining('Verkehrsverbund Rhein-Ruhr'));
    await tester.pumpAndSettle();
    expect(opened, ['https://www.vrr.de']);
  });

  testWidgets('the address looks like a link', (tester) async {
    await pump(tester, const DataAttribution.inline());
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byType(DataAttribution),
        matching: find.byType(RichText),
      ),
    );
    final spans = <TextSpan>[];
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'www.vrr.de') spans.add(span);
      return true;
    });
    final link = spans.single.style!;
    final primary = Theme.of(
      tester.element(find.byType(DataAttribution)),
    ).colorScheme.primary;
    expect(link.color, primary);
    expect(link.decoration, TextDecoration.underline);
  });

  testWidgets('says so when vrr.de cannot be opened', (tester) async {
    opens = false;
    await pump(tester, const DataAttribution.inline());
    await tester.tap(find.textContaining('Verkehrsverbund Rhein-Ruhr'));
    await tester.pumpAndSettle();
    expect(find.text('Could not open vrr.de.'), findsOneWidget);
  });

  testWidgets('screen readers hear it as a link', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const DataAttribution.inline());
    expect(
      tester.getSemantics(find.textContaining('Verkehrsverbund Rhein-Ruhr')),
      matchesSemantics(
        label:
            'Timetable information provided by Verkehrsverbund Rhein-Ruhr '
            '(VRR, www.vrr.de). All information without guarantee.',
        isLink: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });
}
