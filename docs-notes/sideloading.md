# Installing on an iPhone from Windows (Sideloadly)

For testing on your own iPhone without a Mac and without a paid Apple
Developer account. For other testers, or anything longer-lived, use
TestFlight (`testflight.md`).

## 1. Get the .ipa

Every CI run on GitHub builds an unsigned .ipa:

1. GitHub > the repository > **Actions** > **CI** > the latest run on
   `main` (green tick).
2. At the bottom, under **Artifacts**, download **ios-unsigned-ipa**.
   GitHub hands it out as a zip; unzip it to get
   `RuhrTransit-unsigned.ipa`.

Artifacts are kept for 14 days. For a fresh one: **Actions** > **CI** >
**Run workflow** > branch `main` > **Run workflow**, and wait about 12
minutes.

## 2. Install it

One-time setup on Windows:

- Install **iTunes** and **iCloud** from Apple's website (the versions
  from apple.com, not the Microsoft Store), so Windows can talk to the
  iPhone.
- Install **Sideloadly** from https://sideloadly.io.

Each install:

1. Connect the iPhone by USB, unlock it and tap **Trust** if asked.
2. Open Sideloadly, drag `RuhrTransit-unsigned.ipa` onto it.
3. Enter your Apple ID and press **Start**. Sideloadly signs the app with
   it. Use an Apple ID you do not mind using for this; a separate one is
   fine.
4. On the iPhone, the first time:
   - Settings > General > **VPN & Device Management** > your Apple ID >
     **Trust**.
   - Settings > Privacy & Security > **Developer Mode** > on (iOS 16 and
     later), then restart as asked.

## Limits with a free Apple ID

- The app stops opening after **7 days**. Install it again the same way;
  favourites and settings stay.
- At most **3 sideloaded apps** at a time on the iPhone.
- Location, reminders (local notifications), sharing and the weather work.
  There is no home-screen widget on iOS in this app anyway.
