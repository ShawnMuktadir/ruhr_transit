import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/theme/app_theme.dart';
import 'package:ruhr_transit/core/widgets/floating_dock.dart';

import '../../helpers/test_app.dart';

void main() {
  const items = [
    DockItem(
      value: 0,
      icon: Icons.near_me_outlined,
      selectedIcon: Icons.near_me,
      label: 'Stops near me',
      shortLabel: 'Nearby',
    ),
    DockItem(
      value: 1,
      icon: Icons.star_outline,
      selectedIcon: Icons.star,
      label: 'Favourites',
    ),
    DockItem(
      value: 2,
      icon: Icons.directions,
      selectedIcon: Icons.directions,
      label: 'Plan',
    ),
    DockItem(
      value: 3,
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: 'Settings',
    ),
  ];

  Future<List<int>> pumpDock(
    WidgetTester tester, {
    int selected = 2,
    ThemeData? theme,
    Widget? body,
  }) async {
    final taps = <int>[];
    await tester.pumpWidget(
      testApp(
        theme: theme ?? AppTheme.light,
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            extendBody: true,
            body: body,
            bottomNavigationBar: FloatingDock<int>(
              leading: items.sublist(0, 2),
              centre: items[2],
              trailing: items.sublist(3),
              selected: selected,
              onSelected: (value) => setState(() {
                taps.add(value);
                selected = value;
              }),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  Color labelColor(WidgetTester tester, String label) =>
      DefaultTextStyle.of(tester.element(find.text(label))).style.color!;

  testWidgets('every item shows its name, the selected one in colour', (
    tester,
  ) async {
    const active = Color(0xFF3B5B8A);
    const grey = Color(0xFF6B7280);
    await pumpDock(tester);
    expect(labelColor(tester, 'Plan'), active);
    expect(labelColor(tester, 'Settings'), grey);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(labelColor(tester, 'Plan'), grey);
    expect(labelColor(tester, 'Settings'), active);
    expect(find.byIcon(Icons.settings), findsOneWidget);
  });

  testWidgets('every item, the round button too, can be tapped', (
    tester,
  ) async {
    final taps = await pumpDock(tester, selected: 0);
    for (final label in ['Favourites', 'Plan', 'Settings', 'Stops near me']) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }
    expect(taps, [1, 2, 3, 0]);
  });

  testWidgets('screen readers hear the name, the position and the state', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpDock(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Plan'))),
      matchesSemantics(
        label: 'Plan\nTab 3 of 4',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Settings'))),
      matchesSemantics(
        label: 'Settings\nTab 4 of 4',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    expect(find.bySemanticsLabel('Stops near me\nTab 1 of 4'), findsOneWidget);
    expect(find.text('Nearby'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('light mode uses the design colours, dark mode the theme', (
    tester,
  ) async {
    Color iconColor(IconData icon) =>
        tester.widget<Icon>(find.byIcon(icon)).color!;

    await pumpDock(tester, selected: 3);
    expect(iconColor(Icons.settings), const Color(0xFF3B5B8A));
    expect(iconColor(Icons.near_me_outlined), const Color(0xFF6B7280));

    final dark = AppTheme.dark;
    await pumpDock(tester, selected: 3, theme: dark);
    expect(iconColor(Icons.settings), dark.colorScheme.primary);
    expect(
      iconColor(Icons.near_me_outlined),
      dark.colorScheme.onSurfaceVariant,
    );
  });

  testWidgets('content behind the dock gets room to scroll clear of it', (
    tester,
  ) async {
    late double bottom;
    await pumpDock(
      tester,
      body: Builder(
        builder: (context) {
          bottom = MediaQuery.paddingOf(context).bottom;
          return const SizedBox.expand();
        },
      ),
    );
    expect(
      bottom,
      greaterThanOrEqualTo(FloatingDock.overhang + FloatingDock.dockHeight),
    );
  });
}
