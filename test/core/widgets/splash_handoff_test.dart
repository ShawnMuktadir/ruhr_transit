import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/widgets/splash_handoff.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    bool disableAnimations = false,
    Brightness brightness = Brightness.light,
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        platformBrightness: brightness,
      ),
      child: MaterialApp(
        builder: (context, child) => SplashHandoff(child: child!),
        home: Scaffold(
          body: Center(
            child: ElevatedButton(onPressed: onTap, child: const Text('App')),
          ),
        ),
      ),
    ),
  );

  final overlay = find.byKey(SplashHandoff.overlayKey);

  Color background(WidgetTester tester) => tester
      .widget<ColoredBox>(
        find.descendant(of: overlay, matching: find.byType(ColoredBox)),
      )
      .color;

  testWidgets('starts like the launch screen, then hands over to the app', (
    tester,
  ) async {
    await pump(tester);
    expect(overlay, findsOneWidget);
    expect(background(tester), SplashHandoff.lightBackground);

    // It starts after the first frame.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(overlay, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 550));
    expect(overlay, findsNothing);
    expect(find.text('App'), findsOneWidget);
  });

  testWidgets('the icon sits in the middle of the screen', (tester) async {
    await pump(tester);
    final icon = find.descendant(of: overlay, matching: find.byType(Center));
    expect(
      tester.getCenter(icon),
      tester.getCenter(find.byType(SplashHandoff)),
    );
  });

  testWidgets('follows the phone in dark mode, like the launch screen', (
    tester,
  ) async {
    await pump(tester, brightness: Brightness.dark);
    expect(background(tester), SplashHandoff.darkBackground);
  });

  testWidgets('taps reach the app while it runs', (tester) async {
    var taps = 0;
    await pump(tester, onTap: () => taps++);
    await tester.tap(find.text('App'));
    expect(taps, 1);
  });

  testWidgets('is quicker when animations are removed', (tester) async {
    await pump(tester, disableAnimations: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(overlay, findsNothing);
  });

  testWidgets('runs only once', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    await pump(tester, brightness: Brightness.dark);
    expect(overlay, findsNothing);
  });
}
