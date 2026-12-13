import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/l10n/app_language.dart';
import 'package:ruhr_transit/core/l10n/gen/app_localizations.dart';
import 'package:ruhr_transit/features/legal/domain/legal_platform.dart';
import 'package:ruhr_transit/features/legal/presentation/legal_page.dart';
import 'package:ruhr_transit/features/legal/presentation/markdown_view.dart';

void main() {
  group('parseMarkdown', () {
    test('reads headings, paragraphs, bullets and callouts', () {
      final blocks = parseMarkdown('''
> **Draft** – check
> before publishing.

# Title

First line
second line.

## Section
- one
  continued
- two

Last.
''');

      expect(blocks.map((b) => (b.runtimeType, b.text)), [
        (MarkdownCallout, '**Draft** – check before publishing.'),
        (MarkdownHeading, 'Title'),
        (MarkdownParagraph, 'First line second line.'),
        (MarkdownHeading, 'Section'),
        (MarkdownBullet, 'one continued'),
        (MarkdownBullet, 'two'),
        (MarkdownParagraph, 'Last.'),
      ]);
      expect((blocks[1] as MarkdownHeading).level, 1);
      expect((blocks[3] as MarkdownHeading).level, 2);
    });

    test('bold parts are bold, the rest is not', () {
      final span = inlineSpans('no **ads** at all', null);
      final parts = span.children!.cast<TextSpan>();

      expect(parts.map((p) => p.text), ['no ', 'ads', ' at all']);
      expect(parts[1].style?.fontWeight, FontWeight.bold);
      expect(parts[0].style, isNull);
    });
  });

  group('legalTextFor', () {
    const text =
        '# Title\n- both\n<!-- android -->\n- Android only\n'
        '<!-- /android -->\n<!-- ios -->\n- iPhone only\n<!-- /ios -->\n'
        '- both again';

    test('keeps only the parts for the device', () {
      expect(
        legalTextFor(text, platform: LegalPlatform.android),
        '# Title\n- both\n- Android only\n- both again',
      );
      expect(
        legalTextFor(text, platform: LegalPlatform.ios),
        '# Title\n- both\n- iPhone only\n- both again',
      );
    });

    test('keeps every part for the website, without the markers', () {
      expect(
        legalTextFor(text),
        '# Title\n- both\n- Android only\n- iPhone only\n- both again',
      );
      expect(hasPlatformParts(text), isTrue);
      expect(hasPlatformParts('# Title\n- both'), isFalse);
    });

    test('a marker left open or closed wrongly is an error, not a gap', () {
      expect(
        () => legalTextFor('<!-- android -->\n- a'),
        throwsFormatException,
      );
      expect(
        () => legalTextFor('<!-- android -->\n- a\n<!-- /ios -->'),
        throwsFormatException,
      );
      expect(
        () => legalTextFor('<!-- android -->\n<!-- ios -->\n<!-- /ios -->'),
        throwsFormatException,
      );
    });
  });

  group('legal texts', () {
    test('mark the same device parts in German and English, and read on '
        'every device', () {
      for (final document in LegalDocument.values) {
        final de = File(
          document.assetFor(AppLanguages.byCode('de')!),
        ).readAsStringSync();
        final en = File(
          document.assetFor(AppLanguages.byCode('en')!),
        ).readAsStringSync();
        List<String> markers(String text) => [
          for (final line in text.split('\n'))
            if (line.trim().startsWith('<!--')) line.trim(),
        ];
        expect(markers(de), markers(en), reason: document.name);
        for (final text in [de, en]) {
          for (final platform in [null, ...LegalPlatform.values]) {
            final shown = legalTextFor(text, platform: platform);
            expect(shown, isNot(contains('<!--')), reason: document.name);
          }
        }
      }
    });

    test('the privacy policy shows Android steps on Android, iPhone steps '
        'on an iPhone', () {
      final privacy = File(
        LegalDocument.privacy.assetFor(AppLanguages.byCode('en')!),
      ).readAsStringSync();
      final android = legalTextFor(privacy, platform: LegalPlatform.android);
      final iphone = legalTextFor(privacy, platform: LegalPlatform.ios);
      expect(android, contains('Clear storage'));
      expect(android, isNot(contains('iPhone: delete the app')));
      expect(iphone, contains('iPhone: delete the app'));
      expect(iphone, isNot(contains('Google Play services')));
      expect(iphone, isNot(contains('Reminders** (Android only)')));
    });
    // Adding a language must not leave the legal pages without a text.
    test('exist for every language, starting with the title', () {
      for (final document in LegalDocument.values) {
        for (final language in AppLanguages.all) {
          final file = File(document.assetFor(language));
          expect(file.existsSync(), isTrue, reason: file.path);
          final blocks = parseMarkdown(file.readAsStringSync());
          expect(blocks.first, isA<MarkdownHeading>(), reason: file.path);
          expect(blocks.whereType<MarkdownCallout>(), isEmpty);
        }
      }
    });

    test('name who is responsible, with no placeholders left', () {
      for (final document in LegalDocument.values) {
        for (final language in AppLanguages.all) {
          final text = File(document.assetFor(language)).readAsStringSync();
          final reason = document.assetFor(language);
          expect(text, contains('Md Muktadir'), reason: reason);
          expect(text, contains('mmuktadir778@gmail.com'), reason: reason);
          // Both texts refer to "the date at the top".
          expect(
            parseMarkdown(text)[1].text,
            matches(RegExp(r'^(Last updated|Stand): \d')),
            reason: reason,
          );
          // No Impressum (a free hobby app): nothing may point to one.
          expect(text, isNot(contains('Impressum')), reason: reason);
          expect(
            RegExp(r'\[(PLATZHALTER|PLACEHOLDER):').hasMatch(text),
            isFalse,
            reason: reason,
          );
          expect(RegExp(r'\[[A-ZÄÖÜ -]+\]').hasMatch(text), isFalse);
          // Plain hyphens and commas only.
          expect(text, isNot(contains('–')), reason: reason);
          expect(text, isNot(contains('—')), reason: reason);
        }
      }
    });

    test('only German and English exist; other languages get English', () {
      final spanish = AppLanguages.byCode('es')!;
      expect(LegalDocument.isTranslated(spanish), isFalse);
      expect(
        LegalDocument.privacy.assetFor(spanish),
        'assets/legal/privacy_en.md',
      );
      expect(
        LegalDocument.terms.onlineFor(spanish).path,
        '/ruhr_transit/terms-en.html',
      );
      expect(LegalDocument.isTranslated(AppLanguages.byCode('de')!), isTrue);
    });

    test('link to the same text online', () {
      String online(LegalDocument document, String code) =>
          document.onlineFor(AppLanguages.byCode(code)!).toString();
      const base = 'https://shawnmuktadir.github.io/ruhr_transit';
      expect(online(LegalDocument.privacy, 'de'), '$base/privacy-de.html');
      expect(online(LegalDocument.terms, 'en'), '$base/terms-en.html');
      // Each of them exists in docs/.
      for (final document in LegalDocument.values) {
        for (final language in AppLanguages.all) {
          final file = document.onlineFor(language).pathSegments.last;
          expect(File('docs/$file').existsSync(), isTrue, reason: file);
        }
      }
    });

    test('say only what the app does', () {
      for (final language in AppLanguages.all) {
        final privacy = File(
          LegalDocument.privacy.assetFor(language),
        ).readAsStringSync();
        // Values from the code: the nearby search radius and the number of
        // boards kept for offline use.
        expect(privacy, contains('1 km'));
        expect(privacy, contains('10'));
        expect(privacy, contains('openservice.vrr.de'));
      }
    });
  });

  group('LegalPage', () {
    Future<void> pumpPage(
      WidgetTester tester,
      LegalDocument document, {
      String locale = 'en',
      AssetBundle? bundle,
    }) async {
      final page = LegalPage(document);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: bundle == null
              ? page
              : DefaultAssetBundle(bundle: bundle, child: page),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the privacy policy in English with its date', (
      tester,
    ) async {
      await pumpPage(tester, LegalDocument.privacy);

      expect(find.text('Privacy policy'), findsWidgets);
      expect(find.textContaining('Last updated'), findsOneWidget);
      expect(find.textContaining('no user account'), findsOneWidget);
    });

    testWidgets(
      'in Arabic shows the English text, left to right, with a note',
      (tester) async {
        await pumpPage(tester, LegalDocument.privacy, locale: 'ar');

        expect(find.text('سياسة الخصوصية'), findsWidgets);
        expect(
          find.textContaining('الألمانية والإنجليزية فقط'),
          findsOneWidget,
        );
        final english = find.textContaining('Last updated');
        expect(english, findsOneWidget);
        expect(Directionality.of(tester.element(english)), TextDirection.ltr);
      },
    );

    testWidgets('on Android, shows the Android parts and says so', (
      tester,
    ) async {
      await pumpPage(tester, LegalDocument.privacy);
      final shown = tester.widget<MarkdownView>(find.byType(MarkdownView));
      expect(shown.source, contains('Clear storage'));
      expect(shown.source, isNot(contains('iPhone: delete the app')));
      expect(
        find.text(
          'Shown for Android: parts for other devices are left out. '
          'The full text is online.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('on an iPhone, shows the iPhone parts and says so', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pumpPage(tester, LegalDocument.privacy);
      final shown = tester.widget<MarkdownView>(find.byType(MarkdownView));
      expect(shown.source, contains('iPhone: delete the app'));
      expect(shown.source, isNot(contains('Google Play services')));
      expect(find.textContaining('Shown for iPhone'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('the terms have no device parts, so no note', (tester) async {
      await pumpPage(tester, LegalDocument.terms);
      expect(find.byType(MaterialBanner), findsNothing);
    });

    testWidgets('shows the terms in German', (tester) async {
      await pumpPage(tester, LegalDocument.terms, locale: 'de');

      expect(find.text('Nutzungsbedingungen'), findsWidgets);
      expect(
        find.textContaining('kostenloses privates Projekt'),
        findsOneWidget,
      );
    });

    testWidgets('explains a loading error and retries', (tester) async {
      final bundle = _FlakyBundle();
      await pumpPage(tester, LegalDocument.privacy, bundle: bundle);
      expect(find.text('The text could not be loaded.'), findsOneWidget);

      bundle.fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.textContaining('# '), findsNothing);
      expect(find.text('Loaded'), findsOneWidget);
    });
  });
}

class _FlakyBundle extends CachingAssetBundle {
  bool fail = true;

  @override
  Future<ByteData> load(String key) => throw UnimplementedError();

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (fail) throw FlutterError('Unable to load asset: $key');
    return '# Loaded';
  }
}
