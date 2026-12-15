# ParkEasy

*Stop searching, start parking.*

ParkEasy is a community app for drivers. A driver who is about to leave a
parking spot reports it, and drivers looking for parking see the active
reports on a map and in a list, then navigate there with Waze or Google Maps.

Academic project, course **"פיתוח אפליקציות מובייל חכמות עם AI"**,
Kinneret Academic College, semester A, 2026–2027.
Team: **Lozan Amer** and **Ghazal Abu Shibly**.

This is the Flutter (Dart) version of the app. It is written from scratch,
using the earlier Lovable web prototype only as a reference for the
design and the data model, and it reuses the prototype's Supabase backend.

## Sprint 01 features

| # | Feature | Requirements (PRD v1.0) | Owner | PRD |
|---|---------|-------------------------|-------|-----|
| 1 | Main map, current location and permission handling | FR-4, FR-5, FR-7 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature1_Map_Location.pdf) |
| 2 | Destination search | FR-6 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature2_Destination_Search.pdf) |
| 3 | Nearby list, report details and navigation | FR-8, FR-13, FR-14 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature3_List_Details_Navigation.pdf) |
| 4 | Sign up, log in, log out | FR-1, FR-3 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature4_Auth.pdf) |
| 5 | Report a free spot (expiry and accuracy rules) | FR-10 – FR-12 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature5_Report_Spot.pdf) |
| 6 | "Taken" and cancel my report | FR-15, FR-26 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature6_Report_Actions.pdf) |

Feature PRDs: [docs/prd](docs/prd). How the team's work fits together:
[docs/INTEGRATION.md](docs/INTEGRATION.md) (English) and
[docs/LOZAN_GUIDE_HE.md](docs/LOZAN_GUIDE_HE.md) (Hebrew setup guide).

Status: all six features are implemented and covered by automatic tests.

## Tech stack

- Flutter 3.47 / Dart 3.13, Android (main target) and iOS
- Supabase (authentication and PostgreSQL database), through `supabase_flutter`
- `flutter_map` + `latlong2` (OpenStreetMap map), `geolocator` (location),
  `http` (destination search through Nominatim), `url_launcher` (navigation apps)
- `flutter_localizations` for Hebrew and right-to-left layout

## Project structure

```
lib/
  main.dart              entry point: read config, connect to Supabase
  app.dart               root widget: theme, Hebrew, right-to-left
  core/
    config/              AppConfig: settings read from .env
    theme/               colors and theme taken from the prototype
    time/                ServerClock: the server's time for expiry (NFR-11)
    widgets/             shared widgets (missing-settings screen)
    dev/                 temporary developer sign-in (debug only)
  models/                ParkingReport and PaymentType
  features/
    auth/                AuthGate + login screen (S-1)
    home/                main screen (S-2)
    map/                 map, location service, markers (feature 1)
    reports/             loading the active reports around a point
    search/              destination search screen S-3 (feature 2)
    list/                nearby list under the map (feature 3)
    details/             report details S-5 (feature 3)
    navigation/          choosing Waze or Google Maps, S-6 (feature 3)
test/                    unit and widget tests (188)
integration_test/       on-device tests for a wrong phone clock
docs/
  prd/                   feature PRDs (Word + PDF) and their screenshots
  INTEGRATION.md         how the features connect (English)
  LOZAN_GUIDE_HE.md      setup and integration guide in Hebrew
```

## Requirements

- Flutter 3.47 or newer (Dart 3.13), checked with `flutter doctor`
- Android Studio with an Android emulator (API 34 or newer) or an Android phone
- Windows users: keep the project in a short path **without Hebrew letters
  and outside OneDrive**, for example `C:\dev\ParkEasy-flutter`. Gradle fails
  on paths with Hebrew characters.
- The Supabase URL and publishable key of the team's project (ask a team
  member; they are never stored in GitHub)

## How to run

1. Clone and get the packages:
   ```
   git clone https://github.com/Lozan-Amer/ParkEasy-flutter.git
   cd ParkEasy-flutter
   flutter pub get
   ```
2. Create the configuration file. Copy `.env.example` to `.env` and fill in
   `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Optionally add a test
   account for the temporary developer sign-in (`DEV_TEST_EMAIL`,
   `DEV_TEST_PASSWORD`). `.env` is ignored by Git and must never be committed.
3. Start an emulator and run:
   ```
   flutter run --dart-define-from-file=.env
   ```
   In VS Code you can press F5 instead: `.vscode/launch.json` already passes
   the flag.

Running without `.env` opens a screen that explains what is missing
instead of crashing. Sign up in the app with an email and a password
(FR-1); the temporary developer sign-in button was removed.

### Release build without test passwords

The temporary developer sign-in exists only in debug builds. For a release
build, create `release.env` with only `SUPABASE_URL` and
`SUPABASE_PUBLISHABLE_KEY` (it is ignored by git, like `.env`), then:

```
flutter build apk --release --dart-define-from-file=release.env
```

## Quality checks

```
flutter analyze
flutter test
```

`flutter test` runs the unit and widget tests (188). Two extra tests run on
the emulator, with isolated test data (nothing is written to Supabase):

```
flutter test integration_test/clock_skew_test.dart -d emulator-5554 --dart-define-from-file=release.env
flutter test integration_test/clock_change_during_use_test.dart -d emulator-5554 --dart-define-from-file=release.env
```

They check expiry and search while the emulator's clock is wrong; the
second one expects the clock to be moved back during its announced pause.
Note: `flutter test` on a device uninstalls the app at the end, so the
signed-in session on the emulator is lost and must be restored.

### Time

Report expiry and "דווח לפני…" use `ServerClock` (`lib/core/time/`): the
server's time from the `Date` header of every Supabase response, advanced
by a monotonic timer. It is behind the server by less than one second
(the header has whole seconds) plus the network delay of that response,
and never ahead. The search's one-request-per-second limit also uses a
monotonic timer. Neither is affected by changing the phone's clock.

## Security

- No keys or passwords are stored in this repository. `.env` is listed in
  `.gitignore`; `.env.example` shows only the key names.
- The app uses only the Supabase **publishable (anon) key**. Access to data
  is enforced by the database's row-level security rules.
- Release builds never contain the test account: the developer sign-in
  exists only in debug builds, and `release.env` holds only the URL and
  the publishable key.
- APK files and other build output are not committed (`/build/` is ignored).

## Team workflow

`main` always compiles. Each person works on their own branch
(`feature/<name>-<feature>`), commits from their own GitHub account, and
merges through a pull request after `flutter analyze` and `flutter test`
pass. Details: [docs/INTEGRATION.md](docs/INTEGRATION.md).
