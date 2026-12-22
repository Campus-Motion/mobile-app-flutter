# Store listing

The text to paste into the Google Play Console store listing and the App Store Connect product page for the first release (#157, part of #133). Every feature named here exists in the app today; see [FUNCTIONAL_OVERVIEW.md](../FUNCTIONAL_OVERVIEW.md#6-current-status). Character counts include spaces and were counted on the exact text in the code blocks.

Before submission, a project owner approves this text in the pull request, and the open questions at the end are answered.

## Identity

| Field | Value | Count / limit |
|---|---|---|
| App name (Google Play title) | `Campus Motion` | 13 / 30 |
| App name (App Store) | `Campus Motion` | 13 / 30 |
| Application ID and bundle ID | `ch.campusmotion.app` (`android/app/build.gradle.kts`, `ios/Runner.xcodeproj`) | - |
| Default language | English (United States) on Play, English (U.S.) on the App Store. The app has no other language. | - |
| Contact email (both stores) | `support@campusmotion.ch` (owners, 2026-12-15, see [PRIVACY_VERIFICATION.md](../PRIVACY_VERIFICATION.md#6-privacycampusmotionch)) | - |
| Support URL (App Store, required) | Open question 1 | - |
| Marketing URL (App Store, optional) | Leave empty unless open question 1 gives a project website. | - |
| Website (Play, optional) | Same as the marketing URL. | - |
| Privacy policy URL (both stores, required) | Open question 2 | - |

## Category

| Store | Field | Value |
|---|---|---|
| Google Play | App or game | App |
| Google Play | Category | Health & Fitness |
| Google Play | Tags | Pick from Play's list: running, workout tracker, sports events (whichever of these Play offers on the day). |
| App Store | Primary category | Health & Fitness |
| App Store | Secondary category | Sports |

Health & Fitness matches the core of the app (activities, statistics, heatmaps, optional health metrics). Sports covers the campus events.

## App Store subtitle

```text
Sport and events on campus
```

26 / 30 characters.

## Google Play short description

```text
Log your workouts, join campus sports events and find people to train with.
```

75 / 80 characters.

## Full description (Google Play) and description (App Store)

The same text for both stores. 2,277 / 4,000 characters. Play shows the text as is; the App Store does not render bullets specially, so the hyphens stay as plain characters.

```text
Campus Motion is the sports and health community app for students and staff at EPFL and UNIL. It brings the sport happening on campus into one place: events you can join, your own activities, and the people you train with.

EVENTS
- See upcoming campus sports events and the latest campus sport news on the Home screen.
- Browse the events feed, which includes events from partner clubs. Events from the clubs you follow come first, and a filter shows only those.
- Join or leave an event from its details screen, and find your upcoming and past events in the Sport tab.
- Events that a partner club published on Strava open on Strava, where you sign up.

ACTIVITIES
- Record a workout live with a timer, pause and resume it, and save it with a summary.
- Log a workout after the fact, then search, sort and delete your activities.
- Ask for suggested running loops of a chosen distance that start on the EPFL campus.
- Import FIT files to save activities with their GPS route.
- See statistics per sport (number of activities, total distance, total time and, except for swimming, total elevation) and a heatmap of your GPS routes. Activities logged as Other are only counted.

COMMUNITY
- Find other members by username and follow them.
- See who you follow and who follows you.
- Follow partner clubs, or propose a club to add.

YOUR DATA
- Every new activity is private. Only you see it until you choose to make it public.
- Weight, height and date of birth are optional. They are stored only if you give explicit consent, which then requires a date of birth, and you can withdraw that consent at any time.
- From Settings you can export your data as a JSON file, and request the deletion of your health data or of your whole account.
- The app contains no advertising, analytics, tracking or crash-reporting software. Your account, activities and health data go only to the Campus Motion servers.
- Maps load from the Campus Motion map server. The optional Satellite view loads aerial imagery from swisstopo, the Swiss Federal Office of Topography, which receives your IP address and the map area shown, never your routes.

An account is required. You can create one in the app with a username, an email address and a password.

Campus Motion is not affiliated with Strava.
```

Each claim and where it comes from:

| Claim | Source |
|---|---|
| Events carousel and news on Home | `lib/screens/app/home/index.dart`, FUNCTIONAL_OVERVIEW section 4 |
| Events feed, followed clubs first, "Following only" filter | `lib/screens/app/feed/`, FUNCTIONAL_OVERVIEW section 4 |
| Join or leave from details, upcoming and past events in Sport | `lib/screens/app/events/details.dart`, FUNCTIONAL_OVERVIEW section 4 |
| Strava events open on Strava | `lib/screens/app/organizations/strava_link.dart`, [STRAVA_INTEGRATION.md](../STRAVA_INTEGRATION.md) |
| Live recording with timer, pause, resume, summary | `lib/screens/app/activity/record.dart` |
| Log, search, sort, delete | FUNCTIONAL_OVERVIEW section 6 |
| Suggested loops starting on the EPFL campus | `LoopRouteService.planRoutes` (`POST /routes/generate`) |
| FIT import with GPS route | `ActivityService.importFitFile` and `importFitFolder`, [API.md](../API.md) |
| Statistics per sport and heatmap | `lib/screens/app/heatmap/index.dart` (no elevation for swimming; Other shows only a count and no heatmap) |
| Search by username, follow, followers and following | `lib/screens/app/social/index.dart` |
| Follow and propose clubs | `lib/screens/app/organizations/` |
| Private by default | `Activity.isPublic` defaults to `false`; AGENTS.md section 8 |
| Health data only with consent, date of birth required once consent is given | `lib/screens/app/profile/edit.dart`, ARCHITECTURE section 6. Withdrawing consent fails until Back_End_App#41 is deployed. |
| Export, health deletion request, account deletion request | `lib/screens/app/profile/settings.dart` (`Export My Data`, `Delete Health Data`, `Delete Account`) |
| No advertising, analytics, tracking or crash reporting | `pubspec.yaml` has none of these packages; AGENTS.md section 7 |
| Maps from `tiles.campusmotion.ch`, optional swisstopo Satellite | `lib/widgets/route_map.dart`, [RELEASE.md](../RELEASE.md#6-privacy-declarations) section 6 |
| Account with username, email and password | `lib/screens/auth/sign_up.dart` |

Deliberately left out:

- The Connected Trail: it is a "coming soon" placeholder.
- The admin portal: it is not for members.
- "Hosted in Switzerland" and the 2-year or 30-day deletion periods: they come from the privacy policy in PR #219, which is not merged, and the 30-day erasure and 2-year purge are not enforced by the backend yet ([PRIVACY_VERIFICATION.md](../PRIVACY_VERIFICATION.md), Back_End_App#43 and #47). Add them only once both are true.
- Any statement that the app checks that a member belongs to EPFL or UNIL: sign-up accepts any email address.
- Any statement about encryption beyond HTTPS: health data is not encrypted on the device yet (#222, #224).

## App Store keywords

```text
EPFL,UNIL,running,workout,sport,events,fitness,heatmap,FIT,clubs,Lausanne,students,training
```

91 / 100 characters. Comma-separated with no spaces, as App Store Connect expects. "Campus" and "Motion" are left out because the app name is already indexed. See open question 4 about EPFL and UNIL.

## App Store promotional text (optional)

```text
Find campus sports events, log your workouts and follow other members. New activities are private by default, and health data is stored only with your consent.
```

159 / 170 characters. It can change without a new build.

## What's New (version 1.0.0)

```text
First release.
```

## Copyright (App Store)

```text
2026 Campus Motion
```

See open question 5.

## Open questions

1. **Support URL.** The App Store requires a support URL that opens a page with contact information. No Campus Motion web page exists in the repository. Who publishes it, and at which address?
2. **Privacy policy URL.** Both stores require a public URL that opens without signing in ([RELEASE.md](../RELEASE.md) section 2). The text is the one in PR #219; where is it published?
3. **Account deletion web link.** Google Play asks for a web page where people can request deletion without the app (#156, open). Store it here once it exists.
4. **EPFL and UNIL names.** The description and keywords name EPFL and UNIL, and the Satellite and loop features refer to the EPFL campus. Do the owners have permission from EPFL and UNIL to use their names in a store listing? Apple can reject keywords that use names the developer has no rights to. If not, drop them from the keywords and write "the Lausanne campuses" in the description.
5. **Copyright holder.** README says the code is copyright "the Campus Motion contributors". Which legal person holds the copyright line in App Store Connect, and which developer account (person or organisation) publishes the app?
6. **Strava wording.** The last line states that Campus Motion is not affiliated with Strava, following the branding rules in [STRAVA_INTEGRATION.md](../STRAVA_INTEGRATION.md). Keep it, or remove the Strava sentence from the description entirely?
