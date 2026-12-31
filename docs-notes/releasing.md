# Releasing an update

## "What's new"

Before building the release, add an entry at the top of `releaseNotes` in
`lib/features/whats_new/domain/release_notes.dart`, with its lines as texts
in all 6 ARB files. Users who update see it once; it also shows under
Settings, About, "What's new".

## Version check

The app reads `docs/version.json` from the website at most once a day:

```json
{
  "android": { "latest": "1.1.0", "minimum": "1.0.0" },
  "ios": { "latest": "1.1.0", "minimum": "1.0.0" }
}
```

- `latest`: raise it **only after the store has approved** that version on
  that platform. Older versions show a banner ("A new version is
  available"), which the user can close until the next version.
- `minimum`: raise it only when older versions no longer work (for example
  after VRR changes its service). Older versions then show a page asking to
  update, instead of the app.
- **iPhone: never raise the iOS `minimum` before the App Store link is in
  the app** (see below). Without it the update page has no button on
  iPhone, and users below `minimum` could not get past it. A test fails if
  the iOS `minimum` is above 1.0.0 while `AppConfig.appStoreUrl` is empty.
- The app checks when it starts and when it comes back to the front, and
  asks the website at most once a day. Only a valid file is kept, so a Wi-Fi
  login page can't replace it.
- Merging to `main` publishes the file with GitHub Pages.

## Store links

The banner's "Update" button opens the store page. The Play Store link is
fixed (`AppConfig.playStoreUrl`). The App Store link needs the app's ID from
App Store Connect: until then the button is hidden on iPhone. Build with
`--dart-define=APP_STORE_URL=https://apps.apple.com/app/id<ID>`, or set the
default in `lib/core/config/app_config.dart`. Set the default in any case
before the first iPhone release: every iPhone version without it can never
show an Update button, and the test above reads the default.
