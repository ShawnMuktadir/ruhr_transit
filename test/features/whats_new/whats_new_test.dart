import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ruhr_transit/features/whats_new/data/whats_new_store.dart';
import 'package:ruhr_transit/features/whats_new/domain/app_version.dart';
import 'package:ruhr_transit/features/whats_new/domain/release_notes.dart';
import 'package:ruhr_transit/features/whats_new/presentation/whats_new.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/test_app.dart';

// Existing texts stand in for release lines; only the layout is tested.
final _notes = [
  ReleaseNote('1.2.0', (l10n) => [l10n.navDepartures]),
  ReleaseNote('1.1.0', (l10n) => [l10n.tripVia, l10n.tripReplacementBus]),
  ReleaseNote('1.0.1', (l10n) => [l10n.navFavourites]),
];

Future<PackageInfo> Function() _version(String version) =>
    () async => PackageInfo(
      appName: 'RuhrTransit',
      packageName: 'de.muktadir.ruhrtransit',
      version: version,
      buildNumber: '1',
    );

void main() {
  group('AppVersion', () {
    test('reads versions and compares them part by part', () {
      expect(AppVersion.tryParse('1.2.3+4'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('1.2'), const AppVersion(1, 2, 0));
      expect(AppVersion.tryParse('1.x'), isNull);
      expect(AppVersion.tryParse(''), isNull);
      expect(AppVersion.tryParse('1.2.3.4'), isNull);
      expect(
        AppVersion.tryParse('1.10.0')! > AppVersion.tryParse('1.9.0')!,
        isTrue,
      );
      expect(const AppVersion(2, 0, 0) > const AppVersion(1, 9, 9), isTrue);
      expect(const AppVersion(1, 0, 1) > const AppVersion(1, 0, 1), isFalse);
    });

    test('notes after the seen version up to this one, newest first', () {
      final versions = notesAfter(
        const AppVersion(1, 0, 0),
        const AppVersion(1, 1, 0),
        _notes,
      ).map((n) => n.version);
      // 1.2.0 is not out yet on this phone.
      expect(versions, ['1.1.0', '1.0.1']);
      expect(
        notesUpTo(const AppVersion(1, 2, 0), _notes).map((n) => n.version),
        ['1.2.0', '1.1.0', '1.0.1'],
      );
    });

    test('every release note has a valid version', () {
      for (final note in releaseNotes) {
        expect(
          AppVersion.tryParse(note.version),
          isNotNull,
          reason: note.version,
        );
      }
    });
  });

  group('WhatsNewGate', () {
    late WhatsNewStore store;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      store = WhatsNewStore(SharedPreferencesAsync());
    });

    Future<void> pump(WidgetTester tester, String version) async {
      await tester.pumpWidget(
        testApp(
          home: WhatsNewGate(
            store: store,
            packageInfo: _version(version),
            notes: _notes,
            child: const Scaffold(body: Text('Home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a new install shows nothing, but records the version', (
      tester,
    ) async {
      await pump(tester, '1.1.0');
      expect(find.text("What's new"), findsNothing);
      expect(await store.lastSeen(), '1.1.0');
    });

    testWidgets('after an update: the new versions once, then not again', (
      tester,
    ) async {
      await store.markSeen('1.0.0');
      await pump(tester, '1.1.0');

      expect(find.text("What's new"), findsOneWidget);
      expect(find.text('Version 1.1.0'), findsOneWidget);
      expect(find.text('Version 1.0.1'), findsOneWidget);
      expect(find.text('Version 1.2.0'), findsNothing);
      expect(find.text('Replacement bus'), findsOneWidget);
      expect(await store.lastSeen(), '1.1.0');

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text("What's new"), findsNothing);

      // Next start: already seen.
      await tester.pumpWidget(const SizedBox());
      await pump(tester, '1.1.0');
      expect(find.text("What's new"), findsNothing);
    });

    testWidgets('an update without notes shows nothing', (tester) async {
      await store.markSeen('1.2.0');
      await pump(tester, '1.3.0');
      expect(find.text("What's new"), findsNothing);
      expect(await store.lastSeen(), '1.3.0');
    });

    testWidgets('going back to an older version shows nothing', (tester) async {
      await store.markSeen('1.2.0');
      await pump(tester, '1.1.0');
      expect(find.text("What's new"), findsNothing);
      // Kept, so 1.1.0 → 1.2.0 again does not repeat it.
      expect(await store.lastSeen(), '1.2.0');
    });
  });

  group('WhatsNewTile', () {
    testWidgets('lists the notes up to this version', (tester) async {
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: WhatsNewTile(packageInfo: _version('1.1.0'), notes: _notes),
          ),
        ),
      );
      await tester.tap(find.text("What's new"));
      await tester.pumpAndSettle();

      expect(find.text('Version 1.1.0'), findsOneWidget);
      expect(find.text('Version 1.2.0'), findsNothing);
    });

    testWidgets('is hidden without notes', (tester) async {
      await tester.pumpWidget(
        testApp(
          home: Scaffold(
            body: WhatsNewTile(
              packageInfo: _version('1.1.0'),
              // The same as the app's list today, but not once it has notes.
              // ignore: avoid_redundant_argument_values
              notes: const [],
            ),
          ),
        ),
      );
      expect(find.text("What's new"), findsNothing);
    });
  });
}
