# RuhrTransit

See when buses and trains in the Ruhr area really leave, and plan trips across
Germany. No sign-up, no ads, no tracking.

An Android and iPhone app built with Flutter, in German, English, Arabic,
Spanish, Turkish and Ukrainian, with light and dark themes.

**Status:** in development, not yet in the Play Store or App Store. Before release it needs
production access from VRR, an upload key, store graphics, and finished legal
texts (see [Release](#release)).

## Features

**Departures**
- Live board for any stop, with delays, cancellations, platform changes and
  changed runs such as replacement trains
- Stops near you, as a list or on a map, filtered by type of transport
- A home-screen widget with the next departures of one chosen stop

**Trips**
- From and to stops, addresses and places: leave now, depart at or arrive by a
  time, with earlier and later trips
- Results left open are searched again when you come back after 5 minutes
- Start from your current location
- Walks with directions, lifts and stairs, and the time to change between rides
- A warning at the top of trip details when a live delay leaves less time to
  change than the walk takes, with a search for other connections from where
  you get off
- Where your train is now, along its run, from 30 minutes before departure
  until 10 minutes after arrival
- Notices and disruptions, the important ones first
- Trips on a map, in a tab of the trip details; a live ride shows its vehicle on the path, the part already covered in grey, and how far it has got (minutes, stops, next stop)

**Staying on time**
- Reminders 5 to 30 minutes before a ride, for trips and departures, updated
  with the current delay. They also work with the app closed
- An alert to get off: on any ride, a notification one stop before your stop,
  when the vehicle leaves the stop before. Also with the app closed
- Weather at your location on the planner, with a hint when rain or snow is
  coming, and a background that follows the sky

**Everyday use**
- Favourite stops and saved journeys, plus a search history
- Without a connection, the last loaded departures stay visible with the time
  they were fetched, and the app reloads when it is back online
- Accessibility: TalkBack labels, large text and "Remove animations" are
  supported

## Getting started

You need Flutter 3.41.2 (the version CI uses) and the Android SDK. The app
supports Android 7.0 (API 24) and newer, and iOS 14 and newer; iPhone builds
need a Mac or the CI.

```sh
flutter pub get    # also generates the localization files
flutter run
```

No API key is needed. Location, notifications and exact alarms are requested
only for the features that use them.

## Development

Run these before pushing; CI runs the same three:

```sh
dart format lib test tool
flutter analyze
flutter test
```

The tests include accessibility checks of every screen, in light and dark, at
100, 130 and 200 % text size. Manual checks before a release are in
[docs-notes/accessibility.md](docs-notes/accessibility.md).

### Project layout

```text
lib/
  core/       shared code: network, theme, map, widgets, localization
  features/   one folder per feature, split into data, domain and presentation
android/      Android code for the widget, connectivity and app language
assets/legal/ privacy policy and terms, one file per language
docs/         public website (GitHub Pages): privacy policy and terms
docs-notes/   release checklist, store texts, privacy and accessibility notes
tool/         scripts, see below
```

State lives in `flutter_bloc` cubits with sealed states. `get_it` is used only
where the app is put together. Text comes from the ARB files in
`lib/core/l10n/arb`, where German is the template.

### Scripts

```sh
# Refresh the recorded API responses used by tests
dart run tool/capture_efa_fixtures.dart

# Redraw the launcher PNGs for Android 7.1 and below and the iPhone app
# icons after changing res/drawable/ic_launcher_foreground.xml
dart run tool/render_icons.dart

# Regenerate the database code after changing its tables
dart run build_runner build
```

## Data sources

| Data | Source | Terms |
|---|---|---|
| Timetable and realtime | [VRR open service](https://www.opendata-oepnv.de/ht/de/organisation/verkehrsverbuende/vrr/openvrr/start) (EFA, rapidJSON) | OpenData ÖPNV usage agreement: live, user-triggered queries only, no bulk use |
| Weather | [Bright Sky](https://brightsky.dev), serving Deutscher Wetterdienst open data | Germany only |
| Maps | [basemap.de](https://basemap.de) by BKG | CC BY 4.0, © GeoBasis-DE / BKG |
| Maps near and across the borders | [TopPlusOpen](https://gdz.bkg.bund.de) by BKG, about 30 km past Germany's borders | dl-de/by-2-0, © BKG; abroad based on OpenStreetMap |

Timetable information is provided by Verkehrsverbund Rhein-Ruhr (VRR). All
information without guarantee. RuhrTransit is not an app of VRR.

Departures refresh only when the user asks, as the VRR terms require. The widget
shows what the app fetched last. The one request without a tap at that moment is
for a reminder or an alert to get off that the user has set: when it is due,
the app asks VRR for the ride's delay.

Both base URLs are in `lib/core/config/app_config.dart` and can be overridden:

```sh
flutter run --dart-define=EFA_BASE_URL=https://openservice-test.vrr.de/openservice
flutter run --dart-define=BRIGHT_SKY_BASE_URL=<url>
```

## Privacy

Privacy policy: https://shawnmuktadir.github.io/ruhr_transit/privacy-en.html
(German: [privacy-de.html](https://shawnmuktadir.github.io/ruhr_transit/privacy-de.html)).
The terms are linked from
[the site's start page](https://shawnmuktadir.github.io/ruhr_transit/).

The app has no accounts, no ads and no analytics.

- **Sent to VRR:** search terms, which can include a home address, the chosen
  stops and times, your coordinates for "Stops near me" (each time the tab
  opens once location is allowed) and when you start from your location, and
  the ride's details for a reminder.
- **Sent to Bright Sky:** your coordinates, rounded to about 1 km, for the
  weather, when the planner opens and location is allowed.
- **Sent to basemap.de and TopPlusOpen (both BKG):** the map area shown, through the map images requested.
- **Opened in Google Translate:** a VRR notice or delay reason (German), only
  when the app is in another language and you tap "Translate". It opens in the
  Translate app or the browser; nothing about you is in the text.
- **Stored on the device only:** favourites, search history (last 10), reminders,
  saved departures, widget data, map images (at most 100 MB), settings and the
  optional display name. Android's backup may include them.

The texts are in `assets/legal/` (shown in the app under Settings › Legal) and
built into the website in `docs/`; see
[docs-notes/privacy-policy.md](docs-notes/privacy-policy.md). Parts for only
Android or only iPhone are marked with `<!-- android -->` … `<!-- /android -->`
(or `ios`): the app shows only the parts for the device it runs on, the website
the full text.

## Known limits

- Trips with neither end in NRW are sometimes very slow. On one evening Berlin
  to Passau took 111 s and Hamburg to Freiburg got no answer in 150 s, while
  trips with an NRW end stayed fast; later the same kind of trips took 4 to
  20 s. The app waits up to 2 minutes for these instead of 15 seconds, and says
  so.
- Trip times are sent as picked on the phone and read by the timetable service
  as German local time. On a phone set to another time zone, chosen times are off
  by the difference.
- The timetable service has not shown cancelled legs in trip responses so far,
  so the trip planner does not mark them. The departure board does.
- Some long-distance trains arrive with no line name, and show as "Zug".
- Platforms come only from VRR. For some trains, often replacement trains or
  ones starting their run, it has none; the app then says "Platform not
  announced yet" instead of guessing. VRR does not say whether one will come.
- Weather covers Germany only; maps cover Germany and about 30 km beyond.
- On iPhone, reminders and alerts to get off come at the time known when they
  were set (iOS lets no app check the delay in the background), and there is no
  home-screen widget yet.
- On Android 12 and newer, alarms are only on time when "Alarms & reminders" is
  allowed for the app. Without it Android may deliver an alert to get off a few
  minutes late, possibly after the stop; the app says so and offers the setting.

## Release

The full checklist, including VRR production access, is in
[docs-notes/play-console.md](docs-notes/play-console.md). Store texts are in
[docs-notes/store-listing.md](docs-notes/store-listing.md). iPhone builds go to TestFlight
through GitHub Actions, no Mac needed: see [docs-notes/testflight.md](docs-notes/testflight.md).
For your own iPhone without a developer account, every CI run also attaches an
unsigned .ipa to install from Windows with Sideloadly: see
[docs-notes/sideloading.md](docs-notes/sideloading.md).

Create the upload key once. Keep the file and passwords outside the repository,
and back them up:

```sh
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties`, which git ignores:

```properties
storeFile=<absolute path to upload-keystore.jks>
storePassword=<password>
keyAlias=upload
keyPassword=<password>
```

Build the bundle for the Play Console:

```sh
flutter build appbundle --release
```

Without `key.properties`, the release build is signed with the debug key. That
works locally, but Play rejects it.
