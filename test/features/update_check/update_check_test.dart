import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ruhr_transit/core/config/app_config.dart';
import 'package:ruhr_transit/core/version/app_version.dart';
import 'package:ruhr_transit/features/update_check/data/update_checker.dart';
import 'package:ruhr_transit/features/update_check/domain/update_info.dart';
import 'package:ruhr_transit/features/update_check/presentation/update_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/test_app.dart';

const _json = '''
{
  "android": { "latest": "1.2.0", "minimum": "1.0.0" },
  "ios": { "latest": "1.1.0", "minimum": "1.1.0" }
}''';

const _upToDate =
    '{"android": {"latest": "1.0.0", "minimum": "1.0.0"}, '
    '"ios": {"latest": "1.0.0", "minimum": "1.0.0"}}';
const _newer =
    '{"android": {"latest": "1.1.0", "minimum": "1.0.0"}, '
    '"ios": {"latest": "1.1.0", "minimum": "1.0.0"}}';

/// Answers with [answer], which a test can change, and counts the checks.
class _ChangingChecker extends UpdateChecker {
  _ChangingChecker(this.answer) : super(Dio(), SharedPreferencesAsync());

  String answer;
  int calls = 0;

  @override
  Future<String?> versionInfo() async {
    calls++;
    return answer;
  }
}

Future<PackageInfo> Function() _version(String version) =>
    () async => PackageInfo(
      appName: 'RuhrTransit',
      packageName: 'de.muktadir.ruhrtransit',
      version: version,
      buildNumber: '1',
    );

const _v100 = AppVersion(1, 0, 0);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('UpdateInfo', () {
    test('reads the entry of each platform', () {
      final android = UpdateInfo.tryParse(_json, 'android')!;
      expect(android.latest, const AppVersion(1, 2, 0));
      expect(android.minimum, _v100);
      expect(UpdateInfo.tryParse(_json, 'ios')!.minimum.toString(), '1.1.0');
    });

    test('is null for a broken or missing entry', () {
      expect(UpdateInfo.tryParse('not json', 'android'), isNull);
      expect(UpdateInfo.tryParse('[]', 'android'), isNull);
      expect(
        UpdateInfo.tryParse('{"android": {"latest": "x"}}', 'android'),
        isNull,
      );
      expect(UpdateInfo.tryParse(_json, 'windows'), isNull);
    });

    test('status: up to date, available, dismissed, required', () {
      final info = UpdateInfo.tryParse(_json, 'android');
      expect(
        updateStatus(const AppVersion(1, 2, 0), info),
        UpdateStatus.upToDate,
      );
      expect(updateStatus(_v100, info), UpdateStatus.available);
      expect(
        updateStatus(_v100, info, dismissed: const AppVersion(1, 2, 0)),
        UpdateStatus.upToDate,
      );
      // An even newer version brings the banner back.
      expect(
        updateStatus(_v100, info, dismissed: const AppVersion(1, 1, 0)),
        UpdateStatus.available,
      );
      expect(
        updateStatus(_v100, UpdateInfo.tryParse(_json, 'ios')),
        UpdateStatus.required,
      );
      expect(updateStatus(_v100, null), UpdateStatus.upToDate);
    });
  });

  group('UpdateChecker', () {
    late FakeHttpAdapter adapter;
    late DateTime now;
    late UpdateChecker checker;
    var body = _json;
    var online = true;

    setUp(() {
      body = _json;
      online = true;
      now = DateTime(2027, 1, 10, 8);
      adapter = FakeHttpAdapter((options) async {
        if (!online) {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          );
        }
        return textResponse(body);
      });
      checker = UpdateChecker(
        Dio()..httpClientAdapter = adapter,
        SharedPreferencesAsync(),
        url: 'https://example.org/version.json',
        now: () => now,
      );
    });

    test('loads at most once a day', () async {
      expect(await checker.versionInfo(), _json);
      now = now.add(const Duration(hours: 23));
      body = _newer;
      expect(await checker.versionInfo(), _json);
      expect(adapter.requests, hasLength(1));
      now = now.add(const Duration(hours: 1));
      expect(await checker.versionInfo(), _newer);
      expect(adapter.requests, hasLength(2));
    });

    test('a page that is not the file keeps the last answer', () async {
      expect(await checker.versionInfo(), _json);
      now = now.add(const Duration(days: 2));
      // E.g. the login page of a hotel's Wi-Fi.
      body = '<html><body>Please log in</body></html>';
      expect(await checker.versionInfo(), _json);
      body = '{"android": {"latest": "soon"}}';
      expect(await checker.versionInfo(), _json);
      // Not kept as checked: the next start asks again.
      body = _newer;
      expect(await checker.versionInfo(), _newer);
    });

    test('offline, keeps the last answer', () async {
      expect(await checker.versionInfo(), _json);
      now = now.add(const Duration(days: 2));
      online = false;
      expect(await checker.versionInfo(), _json);
    });

    test('offline and never loaded: nothing', () async {
      online = false;
      expect(await checker.versionInfo(), isNull);
    });
  });

  group('UpdateGate', () {
    Future<UpdateChecker> checkerWith(String json) async {
      final checker = UpdateChecker(
        Dio()
          ..httpClientAdapter = FakeHttpAdapter(
            (_) async => textResponse(json),
          ),
        SharedPreferencesAsync(),
        url: 'https://example.org/version.json',
      );
      return checker;
    }

    Widget gate(
      UpdateChecker checker,
      String version, {
      TargetPlatform platform = TargetPlatform.android,
      Uri? link,
    }) => testApp(
      home: UpdateGate(
        checker: checker,
        packageInfo: _version(version),
        platform: platform,
        storeLink: () => link,
        child: const Scaffold(body: Text('Home')),
      ),
    );

    testWidgets('no banner when up to date', (tester) async {
      await tester.pumpWidget(gate(await checkerWith(_json), '1.2.0'));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
    });

    testWidgets('banner when a newer version exists; Later closes it '
        'until the next version', (tester) async {
      final checker = await checkerWith(_json);
      await tester.pumpWidget(
        gate(checker, '1.0.0', link: Uri.parse('https://example.org/store')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A new version is available in your app store.'),
        findsOneWidget,
      );
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Later'), findsNothing);
      expect(await checker.dismissed(), '1.2.0');

      // The next start: still closed.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(gate(checker, '1.0.0'));
      await tester.pumpAndSettle();
      expect(find.text('Later'), findsNothing);
    });

    testWidgets('no Update button without a store page', (tester) async {
      await tester.pumpWidget(gate(await checkerWith(_json), '1.0.0'));
      await tester.pumpAndSettle();
      expect(find.text('Later'), findsOneWidget);
      expect(find.text('Update'), findsNothing);
    });

    testWidgets('below the lowest version, asks to update instead of the '
        'app', (tester) async {
      await tester.pumpWidget(
        gate(
          await checkerWith(_json),
          '1.0.0',
          platform: TargetPlatform.iOS,
          link: Uri.parse('https://example.org/store'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsNothing);
      expect(
        find.textContaining('This version of RuhrTransit no longer works'),
        findsOneWidget,
      );
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
    });

    testWidgets('checks again when the app comes back', (tester) async {
      final checker = _ChangingChecker(_upToDate);
      await tester.pumpWidget(gate(checker, '1.0.0'));
      await tester.pumpAndSettle();
      expect(find.text('Later'), findsNothing);

      checker.answer = _newer;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('Later'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Later'), findsOneWidget);
      expect(checker.calls, 2);
    });

    testWidgets('a broken file changes nothing', (tester) async {
      await tester.pumpWidget(gate(await checkerWith('<html>'), '1.0.0'));
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
    });
  });

  test('docs/version.json is valid for both platforms', () {
    final json = File('docs/version.json').readAsStringSync();
    for (final platform in ['android', 'ios']) {
      final info = UpdateInfo.tryParse(json, platform);
      expect(info, isNotNull, reason: platform);
      expect(info!.minimum <= info.latest, isTrue, reason: platform);
    }
  });

  test('iOS needs the App Store link before "minimum" is raised', () {
    // Without the link the update page has no button on iPhone, and users
    // below "minimum" could not get past it (docs-notes/releasing.md).
    final json = File('docs/version.json').readAsStringSync();
    final ios = UpdateInfo.tryParse(json, 'ios')!;
    if (AppConfig.appStoreUrl.isEmpty) {
      expect(
        ios.minimum,
        const AppVersion(1, 0, 0),
        reason:
            'Set AppConfig.appStoreUrl in app_config.dart before raising '
            'the iOS minimum.',
      );
    }
  });
}
