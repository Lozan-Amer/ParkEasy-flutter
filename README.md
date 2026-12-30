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
design and the data model. The server is the team's own Supabase project.

## Sprint 01 features

| # | Feature | Requirements (PRD v1.0) | Owner | PRD |
|---|---------|-------------------------|-------|-----|
| 4 | Sign up, log in, log out | FR-1, FR-3 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature4_Auth.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature4_Auth.docx) |
| 1 | Main map, current location and permission handling | FR-4, FR-5, FR-7 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature1_Map_Location.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature1_Map_Location.docx) |
| 2 | Destination search | FR-6 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature2_Destination_Search.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature2_Destination_Search.docx) |
| 3 | Nearby list, report details and navigation | FR-8, FR-13, FR-14 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature3_List_Details_Navigation.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature3_List_Details_Navigation.docx) |
| 5 | Report a free spot (expiry and accuracy rules) | FR-10 – FR-12 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature5_Report_Spot.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature5_Report_Spot.docx) |
| 6 | "Taken" and cancel my report | FR-15, FR-26 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature6_Report_Actions.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature6_Report_Actions.docx) |

The table follows the order in which a user meets the features; the
numbers match the PRD file names.

## Sprint 03 features

New features, taken from requirements of the product PRD that Sprint 01 did
not cover.

| # | Feature | Requirements (PRD v1.0) | Owner | PRD |
|---|---------|-------------------------|-------|-----|
| 7 | "May I park here?": AI check of a parking sign | FR-27 – FR-34 | Lozan | [PDF](docs/prd/ParkEasy_PRD_Feature7_Sign_Check.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature7_Sign_Check.docx) |
| 8 | My car: save where I parked and navigate back | FR-21, FR-22 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature8_My_Car.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature8_My_Car.docx) |
| 9 | Community score, leaderboard and display name | FR-18, FR-19, FR-25 | Ghazal | [PDF](docs/prd/ParkEasy_PRD_Feature9_Leaderboard.pdf) · [Word](docs/prd/ParkEasy_PRD_Feature9_Leaderboard.docx) |

Feature PRDs: [docs/prd](docs/prd), one document per feature, each
naming the student responsible for it.

Status: all the features above are implemented and covered by automatic tests.

## Tech stack

- Flutter 3.47 / Dart 3.13, Android (main target) and iOS
- Supabase (authentication and PostgreSQL database), through `supabase_flutter`
- `flutter_map` + `latlong2` (OpenStreetMap map), `geolocator` (location),
  `http` (destination search through Nominatim), `url_launcher` (navigation apps),
  `image_picker` + `image` (photos),
  `shared_preferences` (offline copy of "my car")
- A Supabase Edge Function (TypeScript) with a vision model (Google Gemini
  API), for the sign check
- `flutter_localizations` for Hebrew and right-to-left layout

## Project structure

```
lib/
  main.dart              entry point: read config, connect to Supabase
  app.dart               root widget: theme, Hebrew, right-to-left
  core/
    config/              AppConfig: settings read from .env
    theme/               colors and theme taken from the prototype
    media/               taking, resizing and cleaning photos
    time/                ServerClock: the server's time for expiry (NFR-11)
    widgets/             shared widgets (missing-settings screen)
  models/                ParkingReport and PaymentType
  features/
    auth/                AuthGate, login and sign-up screen S-1, logout (feature 4)
    home/                main screen (S-2)
    map/                 map, location service, markers (feature 1)
    reports/             loading the active reports around a point
    search/              destination search screen S-3 (feature 2)
    list/                nearby list under the map (feature 3)
    details/             report details S-5 (feature 3)
    navigation/          choosing Waze or Google Maps, S-6 (feature 3)
    report_spot/         reporting a free spot, S-4 (feature 5)
    report_actions/      "taken" and cancel my report (feature 6)
    sign_check/          sign check screens S-10 and S-11 (feature 7)
    my_car/              my car, S-8, with an offline copy (feature 8)
    leaderboard/         score, leaderboard and display name, S-9 (feature 9)
test/                    unit and widget tests (257)
integration_test/       on-device tests for a wrong phone clock
supabase/
  functions/check-sign/  server side of the sign check (feature 7)
  sql/                   the database: schema, and the score rules (feature 9)
docs/
  prd/                   feature PRDs (Word + PDF) and their screenshots
```

## Requirements

- Flutter 3.47 or newer (Dart 3.13), checked with `flutter doctor`
- Android Studio with an Android emulator (API 34 or newer) or an Android
  phone
- Windows users: keep the project in a short path **without Hebrew letters
  and outside OneDrive**, for example `C:\dev\ParkEasy-flutter`. Gradle fails
  on paths with Hebrew characters.
- The Supabase URL and publishable key of the team's project (the test
  values are in the course submission document; they are never stored in
  GitHub)

## How to run

Quick check without building: the course submission (Moodle) includes a
ready `ParkEasy.apk`. Start an Android emulator, drag the file onto its
window and open ParkEasy.

To build and run from the source code:

1. Clone and get the packages:
   ```
   git clone https://github.com/Lozan-Amer/ParkEasy-flutter.git
   cd ParkEasy-flutter
   flutter pub get
   ```
2. Create the configuration file. Copy `.env.example` to `.env` and fill in
   `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. `.env` is ignored by Git
   and must never be committed.
3. Start an Android emulator (Android Studio > Device Manager, or in
   VS Code click the device name in the bottom status bar and pick the
   emulator) and run:
   ```
   flutter run --dart-define-from-file=.env
   ```
   In VS Code you can press F5 instead: `.vscode/launch.json` already passes
   the flag.
4. Allow the location permission when the app asks for it. A new emulator
   is located in California, so set a location near the reported spots:
   open the emulator's Extended Controls (the `...` button) > Location,
   choose a point and press "Set Location".

Running without `.env` opens a screen that explains what is missing
instead of crashing. Sign up in the app with an email and a password
(FR-1).

### Release build

Create `release.env` with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`
(it is ignored by git, like `.env`), then:

```
flutter build apk --release --dart-define-from-file=release.env
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. It can
be dragged onto an emulator or installed on a phone.

## Quality checks

```
flutter analyze
flutter test
```

`flutter test` runs the unit and widget tests (257). Two extra tests run on
the emulator, with isolated test data (nothing is written to Supabase):

```
flutter test integration_test/clock_skew_test.dart -d emulator-5554 --dart-define-from-file=release.env
flutter test integration_test/clock_change_during_use_test.dart -d emulator-5554 --dart-define-from-file=release.env
```

The server function has its own tests, with a fake model (Node 22 or newer):

```
node --experimental-strip-types --test supabase/functions/check-sign/tests/*.test.ts
```

The two emulator tests check expiry and search while the emulator's clock is wrong; the
second one expects the clock to be moved back during its announced pause.
Note: `flutter test` on a device uninstalls the app at the end, so the
signed-in session on the emulator is lost and must be restored.

### Sign check (feature 7)

The phone sends the photo to the Edge Function `check-sign`. The vision model
only extracts what is written on the sign; the decision (allowed, prohibited
or not enough information) is made by fixed rules in `rules.ts`. The photo and
the answer are not stored on our server. The function asks one Gemini model,
and a second one if the first is busy. The key exists only in the server's
secrets (`GEMINI_API_KEY`). On the free tier Google may use the content that
it receives to improve its products, so photograph only the sign.

### Community score (feature 9)

Only the database changes the score (NFR-15): +10 for a report, -10 when its
reporter cancels it. The rules are in `supabase/sql/community_score.sql`.

### Setting up a new server

The team's server is ready, so this is needed only for another copy of it:

1. Create an empty Supabase project. In its SQL editor run
   `supabase/sql/schema.sql` and then `supabase/sql/community_score.sql`.
2. In Authentication > Providers > Email, turn off "Confirm email".
3. In Edge Functions > Secrets, add `GEMINI_API_KEY` (from Google AI Studio).
4. Deploy the function with the Supabase CLI:
   ```
   supabase functions deploy check-sign --no-verify-jwt --project-ref YOUR-PROJECT-ID
   ```
   The function checks the logged-in user by itself.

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
- APK files and other build output are not committed (`/build/` is ignored).

## Team workflow

`main` always compiles. Each person works on their own branch
(`feature/<name>-<feature>`), commits from their own GitHub account, and
merges through a pull request after `flutter analyze` and `flutter test`
pass. The commit history shows each student's own work.
