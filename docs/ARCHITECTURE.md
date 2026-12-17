# Technical architecture

This document is the technical source of truth: tech stack, layers, repository layout, routing, services, mock mode, privacy architecture, conventions and testing. For the product picture read [FUNCTIONAL_OVERVIEW.md](FUNCTIONAL_OVERVIEW.md); for the backend contract read [API.md](API.md); for the visual system read [DESIGN.md](DESIGN.md).

## 1. Tech stack

| Concern | Choice | Notes |
|---|---|---|
| Framework | **Flutter 3**, **Dart 3** (sound null safety) | One codebase for Android, iOS, web and desktop. |
| UI | Material widgets, custom tokens in `AppColors` | Theme seeded from the brand colour in `main.dart`. |
| Navigation | `Navigator` with named routes | One route table: `AppRoutes` in `lib/config/routes.dart`. |
| State | `StatefulWidget` + `setState`, `FutureBuilder` | No state-management library. Do not add one for a single feature. |
| Networking | `http` package behind `ApiService` | Bearer JWT, JSON in and out. |
| Backend | Campus Motion REST API, `https://api.campusmotion.ch` | Self-hosted and GDPR-compliant. **No Firebase.** |
| Other packages | `intl` (dates), `share_plus` (data export), `flutter_secure_storage` (token storage), `file_selector` (user-selected FIT files), `url_launcher` (opening map copyright links) | Add a package only with team agreement. |
| Quality | `flutter_lints`, `dart format`, `flutter test`, coverage floor | Enforced in CI. |
| Application ID | `ch.campusmotion.app` | Android `applicationId` and `namespace`, iOS and macOS bundle ID (test targets add `.RunnerTests`). The stores tie the app to it, so it never changes after the first upload. |

## 2. History and key decisions

These decisions explain constraints that look arbitrary without context. Do not reverse them without a team decision.

- **Flutter instead of React Native (v2).** The project started in late 2025 as an Expo / React Native app. Upstream breakage on SDK updates, styling drift between Android and iOS, and a desire for compile-time type safety led to a rebuild in Flutter in early 2026.
- **Own backend instead of Firebase.** The v1 app stored activity and health data in Firebase. That made GDPR compliance hard and locked student health data into a third-party cloud. Firebase was removed entirely and replaced by a dedicated REST API. Never reintroduce a Firebase package, config file or SDK.
- **A phone-width shell on every platform.** The app is designed for phones. On wide screens it renders in a centred 450 px column (`MasterContainer`) instead of stretching.
- **Mock backend in the app.** Contributors often have no backend access. `MockDataService` lets every screen run offline, and lets tests exercise services without a network.
- **Route suggestions are generated on the backend, not on the phone.** A small internal route-planner service next to the API builds loops from a prebuilt campus path graph. The app never computes routes and never sends coordinates to a third party. Reasons and the contract are in [Route suggestions](#route-suggestions) (spike #75).

## 3. Layers

Dependencies point one way. A layer may use the layers below it, never the ones above.

```mermaid
flowchart TD
  Screens["Screens<br/>lib/screens/"] --> Widgets["Widgets<br/>lib/widgets/"]
  Screens --> Services["Services<br/>lib/services/"]
  Widgets --> Models["Models<br/>lib/models/"]
  Services --> Models
  Services --> Api["ApiService<br/>lib/services/api_service.dart"]
  Api --> Backend["REST API<br/>api.campusmotion.ch"]
  Api -. "mock mode or debug fallback" .-> Mock["MockDataService"]
  Screens --> Routes["AppRoutes<br/>lib/config/routes.dart"]
  Widgets --> Tokens["AppColors<br/>lib/constants/colors.dart"]
```

| Layer | Path | Owns | Must not |
|---|---|---|---|
| Screens | `lib/screens/` | Loading data through services, holding screen state, composing widgets, navigation. | Call `http`, build JSON, contain large inline-styled layouts or private `_buildCard()` helpers that duplicate a widget. |
| Widgets | `lib/widgets/` | Reusable visual components, one public widget per file. Take data and callbacks as constructor parameters. | Call services or `Navigator.pushNamed` directly (navigation goes through a callback), hardcode colours. |
| Services | `lib/services/` | One singleton per backend domain. Call `ApiService`, check status codes, parse JSON into models, throw clear exceptions. | Import Flutter UI (`material.dart`), hold UI state. |
| Gateway | `lib/services/api_service.dart` | Base URL, auth token, headers, mock switching. | Contain domain logic. |
| Models | `lib/models/` | Typed, null-safe data classes with `factory fromJson` and `toJson`. | Depend on Flutter or on services. |
| Routes | `lib/config/routes.dart` | Route name constants and the `generateRoute` switch. | Contain screen logic. |
| Tokens | `lib/constants/colors.dart` | Every colour the app uses. | Be bypassed by inline `Color(0x...)` or `Colors.*` in screens and widgets. |

## 4. Repository layout

```
mobile-app-v2/                      repository root: docs and agent instructions
  AGENTS.md  CLAUDE.md  CONTRIBUTING.md  README.md
  docs/                             documentation (this folder)
  .github/workflows/ci.yml          CI: format, analyze, test, coverage
  .github/workflows/pr-title.yml    Conventional Commits check on PR titles
  .github/dependabot.yml            weekly pub and GitHub Actions updates
  .github/ISSUE_TEMPLATE/           issue forms
  .claude/skills/  .agents/skills/  project skills for AI agents (mirrored)
  .cursor/rules/  .cursorrules      Cursor rules (pointers to AGENTS.md)
  mobile_app/                       the Flutter project; run commands here
    pubspec.yaml  analysis_options.yaml
    lib/
      main.dart                     entry point, theme, initial route
      config/routes.dart            AppRoutes
      constants/colors.dart         AppColors
      constants/activity_types.dart ActivityType UI icons, colours and dropdown builder
      models/                       activity, activity_type, event, health, news_item, user, user_preferences, waypoint
      services/                     api, auth, user, activity, event, news, mock_data
      widgets/                      shared components (catalog in DESIGN.md)
      screens/
        auth/                       welcome, sign_in, sign_up
        app/
          home/                     Home tab
          activity/                 Sport tab (activities, events, trail)
          events/                   Event details
          social/                   Social tab
          profile/                  Profile tab, edit, settings, change_password
    test/                           unit and widget tests
      widgets/                      one test file per shared widget
    tool/check_coverage.dart        coverage floor used by CI
    assets/                         images and fonts
```

A screen folder uses `index.dart` for the tab's root screen and a descriptive name for each sub-screen (`profile/edit.dart`, `profile/settings.dart`).

## 5. Key runtime flows

### Startup and sign-in

Sign-in calls `AuthService.login`, which posts to `/auth/login`, stores the JWT in platform secure storage via `ApiService.setToken`, and loads the current user. Sign-up calls `/auth/register`. On startup, `main()` reads the stored token and calls `AuthService.getProfile()`; if it succeeds, `MyApp` starts on `AppRoutes.dashboard`, and if no token is stored or the token is rejected/expired, `ApiService.clearToken` deletes it and `MyApp` starts on `AppRoutes.login` (the welcome screen). During a session, any HTTP 401 outside `POST /auth/login`, `POST /auth/register`, `POST /auth/logout` and `PUT /auth/password` clears the token and invokes `ApiService.onSessionExpired` once, which clears `AuthService.currentUser`, returns to `AppRoutes.login` and shows a snack bar. Signing out (`AuthService.logout`) deletes the stored token.

### Routing

Every screen is registered in `AppRoutes`:

| Constant | Path | Screen |
|---|---|---|
| `login` | `/` | `WelcomeScreen` |
| `signup` | `/signup` | `SignUpScreen` |
| `signin` | `/signin` | `SignInScreen` |
| `dashboard` | `/dashboard` | `HomeIndexScreen` (Home tab) |
| `trail` | `/trail` | `ActivityIndexScreen` (Sport tab) |
| `heatmap` | `/heatmap` | `HeatmapScreen` (personal route density and per-discipline statistics, opened from Profile) |
| `recordActivity` | `/activity/record` | `ActivityRecordScreen` |
| `social` | `/social` | `SocialIndexScreen` (Social tab) |
| `profile` | `/profile` | `ProfileIndexScreen` (Profile tab) |
| `userProfile` | `/users` (matched as `/users/<id>`) | `UserProfileScreen` (another member's public profile; own ID redirects to `profile`, signed-out links go through `signin`) |
| `editProfile` | `/profile/edit` | `ProfileEditScreen` |
| `settings` | `/profile/settings` | `ProfileSettingsScreen` |
| `changePassword` | `/profile/password` | `ChangePasswordScreen` |
| `feed` | `/feed` | `FeedIndexScreen` (upcoming Campus Motion and partner club events feed) |
| `eventDetails` | `/events/details` | `EventDetailsScreen` |
| `activityDetails` | `/activities/details` | `ActivityDetailsScreen` |
| `heatmaps` | `/heatmaps` | `HeatmapScreen` (My Heatmaps & Statistics, opened from Profile) |
| `organizationDetails` | `/organizations/details` | `OrganizationDetailsScreen` (a partner club's page; `int` id argument) |
| `proposeOrganization` | `/organizations/propose` | `ProposeOrganizationScreen` ("Add your club", from Settings and the Clubs tab) |
| `admin` | `/admin` | `AdminIndexScreen` (admins only; anyone else gets "not authorized") |
| `adminOrganizations` | `/admin/organizations` | `AdminOrganizationsScreen` (admins only; list, filter and pause/resume partner clubs) |
| `adminOrganizationEdit` | `/admin/organizations/edit` | `AdminOrganizationEditScreen` (admins only; edit club details, sports, Strava club ID and relay status; `int` id or `Organization` argument) |

To add a screen: add a constant, add a `case` in `generateRoute`, navigate with `Navigator.pushNamed(context, AppRoutes.<name>)`. Pass arguments through `RouteSettings.arguments`, not by constructing `MaterialPageRoute` inline in a screen. This table must be updated in the same PR.

### Route suggestions

Decision record for spike #75. The Route selection card asks the backend for up to three loops of a target distance and difficulty.

```mermaid
sequenceDiagram
  participant A as App (LoopRouteService)
  participant B as REST API (POST /routes/generate)
  participant P as Route planner (private network)
  A->>B: distance_km, difficulty, optional start
  B->>P: same body, never logged
  P-->>B: up to three routes
  B-->>A: { data: [route] }
```

**1. On the phone or on the backend?** The backend.

| | On the phone (Dart) | On the backend (chosen) |
|---|---|---|
| Offline | Works | Needs a connection. Mock mode returns fixed routes. |
| Latency | No round trip, but a graph search on the phone | One request. The search stops after 8 s and the API gives up after 30 s. |
| Data size | The graph file (about 31 MB as JSON) ships with every app release | The graph stays on the server and changes without an app release |
| Effort | The search would be rewritten in Dart | Built and tested in `Back_End_App/route_planner` |
| Location data | The start point never leaves the phone | The start point goes to our own API only |

Offline support and keeping the start point on the phone are real advantages of the on-device option. They were outweighed by the graph size, the update path and the work needed to port the search. Revisit if offline routes become a requirement.

**2. Data source.** OpenStreetMap paths and the swisstopo height service, used only when the graph is built (`build_campus_graph.py`), with fixed map coordinates. No user coordinate is sent to either service. At run time the start point travels from the app to `api.campusmotion.ch` and on to the planner over the private Docker network. The planner publishes no port and does not log request bodies. Before the graph is published, check the OpenStreetMap (ODbL) attribution and the swisstopo terms of use for the height service.

**3. Contract.**

- Request: `distance_km` (1 to 12), `difficulty` (`easy`, `moderate`, `hard`), optional `start` (`latitude`, `longitude`). Without `start` the loop begins inside EPFL.
- Response: `{ "data": [route] }`. A route has `id`, `length_km`, `gain_m`, `loss_m`, `mean_difficulty`, `max_grade_pct`, `path` (list of `[latitude, longitude]`) and `difficulty` (one value per step). The app model is `PlannedRoute`.
- A planned route is a plan, not a recording. It is not stored. A recorded workout uses `POST /activities/:id/waypoints`, whose points are `latitude`, `longitude`, optional `altitude_m`, `recorded_at` and `sequence_order`. The planned `path` can later be shown as a guide next to the recorded points, but the two are never mixed.
- Location use is optional: the app may omit `start`, and the route then starts inside EPFL.

### Bottom navigation

The four tabs (0 Home, 1 Sport, 2 Social, 3 Profile) are rendered by `CampusMotionBottomBar` (`lib/widgets/bottom_bar.dart`), passed to `MasterContainer.bottomNavigationBar` by each tab screen. Tapping an inactive tab calls `Navigator.pushReplacementNamed` with `AppRoutes.tabRoute(index)` so switching tabs replaces the current route instead of growing the back stack; tapping the active tab is a no-op.

### Data loading

A screen holds a service instance, starts the request in `initState`, and renders the result with `FutureBuilder` or by calling `setState` when the future completes. After any `await`, it checks `if (!mounted) return;` before touching `context`. Pull-to-refresh goes through `MasterContainer.onRefresh`.

### Mock mode

`ApiService.mockMode` routes every request to `MockDataService`, an in-memory store with realistic data for every endpoint in [API.md](API.md). It is enabled by:

- `--dart-define=MOCK_API=true` at launch;
- `AuthService.enterDemoMode()`, behind the demo button on the welcome and sign-in screens (`DemoModeButton`, shown only when `ApiService.isDemoModeAvailable`: debug builds, or launched with `MOCK_API=true`). The demo token lives in memory only, and the session ends (mock mode off unless launched with `MOCK_API=true`) at logout or when a real sign-in starts;
- tests, which set `ApiService.mockMode = true` in `setUp`.

In debug builds only, `ApiService` also falls back to mock data when a request throws or the server returns a 5xx status. Release builds rethrow.

**Rule:** when you add or change an endpoint in a service, add the matching handler to `MockDataService` in the same PR, so the feature works offline and can be tested.

## 6. Privacy architecture (GDPR)

Health metrics are special-category data under GDPR Article 9. These mechanisms implement the promises in [FUNCTIONAL_OVERVIEW.md](FUNCTIONAL_OVERVIEW.md#5-the-privacy-promise):

| Promise | Mechanism |
|---|---|
| Explicit consent (Art. 9) | `ProfileEditScreen` shows a consent checkbox. Health data is only sent with `consent_given_at` set; unchecking and saving requests deletion (`UserService.deleteHealth`). |
| Transport and payload | Health data is encrypted on the device, then sent over HTTPS (TLS) to `https://api.campusmotion.ch`. `UserService` encrypts `weight_kg`, `height_cm` and `born` with AES-256-GCM into `sensitive_data` (`client_key_version: 2`); no plaintext health field is sent. `HealthKeyService` holds a random data key per member; the server stores it only in a key envelope wrapped by a PBKDF2-HMAC-SHA256 key from the password (`/users/me/key-envelope`). The data key stays in secure storage for the session and is erased at sign-out and session expiry. Change Password sends the re-wrapped envelope; a password the envelope cannot open (a reset) deletes the health record. Version 1 (plaintext) records are encrypted at the next sign-in. Design decided in #111. |
| Private by default | The log-activity form (`ActivityIndexScreen`), live recording (`ActivityRecordScreen`) and FIT imports default to `isPublic = false`. |
| Erasure (Art. 17) | Settings: request health data deletion (`DELETE /health`) and account deletion (`DELETE /users/me`, followed by `AuthService.logout`). Verified backend behaviour and open mismatches are recorded in [PRIVACY_VERIFICATION.md](PRIVACY_VERIFICATION.md) (#112). |
| Portability (Art. 20) | Settings: export profile (`GET /users/me`), preferences (`GET /users/me/preferences`), health data if stored (`GET /health`, `null` only on 404), activities (`GET /activities/export`), local workout drafts, all pages of followers (`GET /users/{id}/followers`), all pages of following (`GET /users/{id}/following`), all pages of joined events (`GET /users/me/events`), followed organizations (`GET /users/me/organizations`) and organization proposals (`GET /users/me/organization-proposals`) as a `.json` file (`campus-motion-export-<date>.json`, falling back to text where file sharing is unsupported) through `share_plus` (`_exportData`). If any section fails to load, the export stops and reports which section(s) failed instead of substituting defaults. |
| Storage limitation (Art. 5) | New health records set `retain_until` to 2 years after `consent_given_at` (`HealthData.computeRetainUntil`) and keep it unchanged on updates. Backend purge enforcement is not yet implemented; see [PRIVACY_VERIFICATION.md](PRIVACY_VERIFICATION.md) (#112). |
| No third-party cloud | Personal and health data are sent only to the Campus Motion API (`https://api.campusmotion.ch`), with no Firebase, analytics or crash SDKs. Route and heatmap screens (`RouteMap`) load background map tiles from OpenStreetMap (`tile.openstreetmap.org`) and Esri ArcGIS (`server.arcgisonline.com`) without sending GPS tracks to them. |

```mermaid
sequenceDiagram
  participant U as User
  participant S as ProfileEditScreen
  participant Svc as UserService
  participant B as REST API
  U->>S: Ticks consent, enters weight and height
  S->>Svc: createHealth(HealthData with consentGivenAt)
  Svc->>B: POST /health (metrics inside sensitive_data)
  B-->>Svc: 201 Created
  U->>S: Unticks consent
  S->>Svc: deleteHealth()
  Svc->>B: DELETE /health
```

Any change that collects, displays or shares health data, location, or another user's data must keep every row of this table true.

## 7. Coding conventions

- **Minimal and reuse-first:** search for an existing widget, method or helper before writing one, extend it rather than copy it, and change only what the issue needs. Full rules in [AGENTS.md](../AGENTS.md#minimal-reuse-first-changes).
- **Files:** `snake_case.dart`, one public widget or class per file. Shared widgets in `lib/widgets/<name>.dart`.
- **Imports:** package imports (`package:mobile_app/...`).
- **Widgets:** prefer `StatelessWidget` with `const` constructors; use `StatefulWidget` only for local state. Use `super.key`.
- **Size:** keep screens focused. When a screen passes roughly 300 lines, extract widgets. (The 1,000-line Sport screen is being split in issue #9.)
- **Colours:** only `AppColors`. Spacing and radii follow [DESIGN.md](DESIGN.md).
- **Async:** `if (!mounted) return;` (or `if (!context.mounted) return;` in a builder) after every `await` before using `context`.
- **Errors:** services throw `Exception` with a readable message; screens catch and show a `SnackBar` or an error state. Never swallow an exception silently.
- **Logging:** `debugPrint`, never `print`.
- **Modern APIs:** `.withValues(alpha: ...)` instead of `.withOpacity()`, `SharePlus.instance.share()` instead of `Share.share()`, `activeThumbColor` instead of `activeColor` on switches.
- **Lints:** never add `// ignore:` or relax `analysis_options.yaml` to get green. Fix the code.

## 8. Testing and quality gates

| Kind | Where | What it covers |
|---|---|---|
| Widget tests | `test/widgets/<widget>_test.dart` | Each shared widget renders, reacts to taps, handles missing data. Pump inside `MaterialApp`. |
| Service tests | `test/` | Services against `MockDataService` (`ApiService.mockMode = true`), model parsing. |
| Model tests | `test/` | `fromJson` / `toJson` round trips, including old payloads without new fields. |

CI (`.github/workflows/ci.yml`) runs on every push to `main` and every pull request:

1. `dart format --output=none --set-exit-if-changed .`
2. `flutter analyze --fatal-infos`
3. `flutter test --coverage`
4. `dart run tool/check_coverage.dart` (line coverage floor, 90% today; raise it, never lower it)

A test file must end in `_test.dart` or `flutter test` will not run it.
