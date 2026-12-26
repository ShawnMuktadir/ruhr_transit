import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/theme/app_theme.dart';

void main() {
  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    testWidgets('$name: the last action icon sits 16 from the edge, like '
        'the back arrow', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(
                  leading: const BackButton(),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.bookmark_border),
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      final back = tester.getRect(find.byIcon(Icons.arrow_back));
      final action = tester.getRect(find.byIcon(Icons.bookmark_border));
      expect(back.left, 16);
      expect(width - action.right, 16);
    });
  }

  testWidgets('right to left: the gap moves to the left', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.bookmark_border),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.getRect(find.byIcon(Icons.bookmark_border)).left, 16);
  });
}
