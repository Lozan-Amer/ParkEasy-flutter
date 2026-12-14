# Integration guide: working in parallel

How Lozan and Ghazal build their Sprint 01 features at the same time,
in one app, without waiting for each other.

## 1. Who owns which files

Each feature lives in its own folder under `lib/features/`. You edit only
your own folders. Shared files are changed only at the marked
`INTEGRATION` comments.

| Area | Path | Owner |
|------|------|-------|
| Shared infrastructure | `lib/main.dart`, `lib/app.dart`, `lib/core/`, `lib/models/` | Shared (changes agreed together) |
| Login gate | `lib/features/auth/auth_gate.dart` | Shared |
| Login / sign-up screen S-1 (FR-1) | `lib/features/auth/login_screen.dart` (+ any new files in `features/auth/`) | **Lozan** |
| Logout (FR-3) | button at the `INTEGRATION (Lozan, FR-3)` comment in `home_screen.dart` | **Lozan** |
| Report a spot S-4 (FR-10 – FR-12) | `lib/features/report_spot/` (new folder) | **Lozan** |
| "Taken" and cancel (FR-15, FR-26) | `lib/features/report_actions/` (new folder) | **Lozan** |
| Main screen S-2, map (FR-4, FR-5, FR-7) | `lib/features/home/`, `lib/features/map/` | **Ghazal** |
| Destination search S-3 (FR-6) | `lib/features/search/` | **Ghazal** |
| List, details S-5, navigation S-6 (FR-8, FR-13, FR-14) | `lib/features/list/`, `lib/features/details/`, `lib/features/navigation/` | **Ghazal** |

## 2. Contracts between the features

These are the agreed connection points. If one needs to change, talk first.

1. **Login → map.** `AuthGate` listens to Supabase's auth state. After a
   successful sign-in or sign-up, Lozan's screen does nothing else: the
   gate opens the map. After `signOut()`, the gate shows `LoginScreen`.
   Keep the class name `LoginScreen({required AppConfig config})`.
2. **Report data.** Everyone uses the shared model
   `lib/models/parking_report.dart` (`ParkingReport`, `PaymentType`).
   Database values stay as in the prototype: the active status is
   `'available'` (`ParkingReport.activeStatus`), and the PRD's new
   "cancelled" state is written as the text `'cancelled'`.
3. **Report screen → map.** The map opens Lozan's report screen with
   `Navigator.push`. Her screen returns `true` with `Navigator.pop(context, true)`
   when a report was saved, and the map then reloads the reports.
4. **Details screen → actions.** Ghazal's details screen (S-5) has an
   `INTEGRATION (Lozan, FR-15 / FR-26)` comment. Lozan adds there one widget
   she owns, for example `ReportActionsBar(report: report)`, holding the
   "נתפסה" and "בטל דיווח" buttons. The comment is in
   `lib/features/details/report_details_sheet.dart`. After an action, the
   sheet should close with `Navigator.pop(context, true)`: the map then
   reloads and the report disappears.
5. **Database.** Nobody changes the Supabase database in Sprint 01. If a
   feature needs a database change, it is written up as an open question
   in its PRD and decided together.
6. **Time and expiry (NFR-11).** Never compare report times with the
   phone's clock (`DateTime.now()`). Use `ServerClock.instance.now()` from
   `lib/core/time/server_clock.dart`: the server's time, taken from every
   Supabase response and advanced by a monotonic timer, so a wrong or
   changed phone clock has no effect. It returns `null` until the first
   Supabase answer; then rely on the server's own filter
   (`expires_at > now`). `ParkingReport.isActive(now: ...)` requires it.

## 3. Daily Git workflow

- `main` always compiles and runs. Nobody commits directly to `main`.
- Each feature gets its own branch from `main`, for example
  `feature/ghazal-map` or `feature/lozan-auth`.
- Commit small steps with clear messages, from **your own** GitHub
  account, so each person's contribution is visible.
- Before merging into `main`: `flutter analyze` with no issues and
  `flutter test` passing. Then open a pull request and the other person
  reviews it.

## 4. Testing before the other's work is merged

Reading reports needs a logged-in user (the database's security rules).
Until Lozan's login is merged, the login screen shows a temporary
**"כניסת פיתוח"** button that signs in with a test account from `.env`
(`DEV_TEST_EMAIL`, `DEV_TEST_PASSWORD`). It appears only in debug builds
and only when those values exist. The file `lib/core/dev/dev_session_buttons.dart`
is deleted once the real login and logout are merged.

## 5. Getting started (Lozan)

1. Clone `https://github.com/Ghazal-AbuShibly/ParkEasy-Flutter.git` into a
   path without Hebrew letters and outside OneDrive, then run `flutter pub get`.
   A Hebrew step-by-step version is in [LOZAN_GUIDE_HE.md](LOZAN_GUIDE_HE.md).
2. Copy `.env.example` to `.env` and fill in the Supabase values
   (the same project as the prototype). Never commit `.env`.
3. Run `flutter run --dart-define-from-file=.env` and check that the
   login placeholder opens.
4. Create your branch, for example `git checkout -b feature/lozan-auth`,
   and start with `lib/features/auth/login_screen.dart`.
5. Write each feature's PRD in `docs/prd/` (format: Tutorial 1, section 08).
