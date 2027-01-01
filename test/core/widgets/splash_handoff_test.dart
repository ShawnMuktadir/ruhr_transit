import 'dart:async';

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
    expect(background(tester), SplashHandoff.background);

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

  testWidgets('stays light in dark mode, like the launch screens', (
    tester,
  ) async {
    await pump(tester, brightness: Brightness.dark);
    expect(background(tester), SplashHandoff.background);
  });

  testWidgets('is just a quick fade when opened for a page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => SplashHandoff(quick: true, child: child!),
        home: const Text('App'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(overlay, findsNothing);
  });

  testWidgets('says when it has finished', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => SplashHandoff(child: child!),
        home: Builder(
          builder: (context) {
            inside = context;
            return const Text('App');
          },
        ),
      ),
    );
    var finished = false;
    unawaited(SplashHandoff.finished(inside).then((_) => finished = true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(finished, isFalse);
    await tester.pumpAndSettle();
    expect(finished, isTrue);
  });

  testWidgets('is finished at once when there is none', (tester) async {
    late BuildContext inside;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          inside = context;
          return const SizedBox();
        },
      ),
    );
    var finished = false;
    unawaited(SplashHandoff.finished(inside).then((_) => finished = true));
    await tester.pump();
    expect(finished, isTrue);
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

  testWidgets('keeps the app\'s state when it ends', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => SplashHandoff(child: child!),
        home: const Scaffold(body: TextField()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Bochum');
    await tester.pumpAndSettle();
    expect(find.byKey(SplashHandoff.overlayKey), findsNothing);
    expect(find.text('Bochum'), findsOneWidget);
  });
}
