# Functional overview

This document describes **what Campus Motion is for**, **who uses it** and **the principles behind it**, without implementation detail. For the technical view read [ARCHITECTURE.md](ARCHITECTURE.md); for the interface read [DESIGN.md](DESIGN.md).

## 1. What Campus Motion is

Campus Motion is a sports and health community app for the EPFL and UNIL campuses. It makes the sport happening on campus visible and easy to join: a connected running trail around campus, weekly events organized by students and clubs, personal activity tracking, and a social layer to find training partners.

The goal is a campus that moves together. Students should meet through sport, push each other, and stay healthy physically and mentally, in an environment that treats their health data with respect.

## 2. The problem it solves

- **Sport on campus is scattered.** Events live in club group chats, mailing lists and posters. A student who wants to join a run has no single place to look.
- **Training alone is hard to sustain.** Finding people at your level, nearby, with the same sport is mostly luck.
- **Health apps take more than they give.** Mainstream fitness apps send body metrics and location to third-party clouds and analytics. Students have little visibility or control.

## 3. Who uses it

| User | What they do |
|---|---|
| Student or staff member | Browses events and news, joins events, logs activities, follows other members, manages their own profile and data. |
| Moderator | Everything a member does, plus creating events and posting news. |
| Admin | Everything a moderator does, plus user management and moderation. |

Roles are enforced by the backend. The app currently exposes the member experience; moderator and admin tools are planned (see the open admin portal epic on GitHub).

## 4. Navigation: four tabs

After sign-in, the bottom bar gives access to four tabs. Each tab is one top-level screen.

| Tab | What it shows |
|---|---|
| **Home** | Upcoming events (horizontal carousel) and the latest campus sport news. |
| **Sport** | Three sub-tabs: **Activities** (your logged activities, with a button to log a new one), **Events** (upcoming and past events you joined, with a **Find events** button that opens the feed; you join or leave an event from its details screen), and **Connected Trail** (coming soon). |
| **Social** | Five sub-tabs: **Feed** (upcoming events from Campus Motion and partner clubs, with events from the clubs you follow first and a **Following only** filter), **Following**, **Followers** and **Find people** (search by username), to follow or unfollow other members, and **Clubs** (partner clubs to follow or propose). |
| **Profile** | Your profile, access to **My Heatmaps & Statistics** (per-discipline statistics and GPS route heatmaps), recent activities, profile editing and settings. |

Before sign-in, a welcome screen offers sign-in and sign-up. Developer and offline-demo builds also offer a demo mode; release builds do not.

## 5. The privacy promise

Health and body data are treated as the most sensitive data the app handles. The promise to users is:

- **Nothing sensitive without consent.** Weight, height and date of birth are only stored after the user explicitly opts in on Edit Profile, and consent can be withdrawn at any time from Edit Profile (or health data deletion requested from Settings). Health data is sent over HTTPS (TLS) to the Campus Motion API without client-side encryption yet.
- **Private by default.** A newly logged, recorded or FIT-imported activity is visible only to its owner until they choose to make it public.
- **Your data, under your control.** From Settings, users can export their profile, preferences, health data (if stored) and activities as a JSON file, request deletion of their health data, or request deletion of their account.
- **Limited retention.** New health records set a 2-year retention date (`retain_until`, kept unchanged on updates), unless consent is withdrawn or deletion is requested earlier.
- **No third-party cloud.** Personal and health data go only to Campus Motion's own backend, with no Firebase, analytics SDK or tracking. Route and heatmap screens load background map tiles from third-party tile providers (OpenStreetMap and Esri ArcGIS) without sending GPS tracks to them.
- **Transparency.** A privacy policy matching the current app is accessible from Sign-Up and Settings, so users can see what is stored about them and why.

Any feature that touches health data, location, or what other users can see must keep these promises. [ARCHITECTURE.md](ARCHITECTURE.md#6-privacy-architecture-gdpr) describes how the code enforces them.

## 6. Current status

| Area | Status |
|---|---|
| Sign-in, sign-up, demo mode | Working |
| Home: events carousel and news | Working |
| Sport: activities (record live, log, list, search, sort, delete) | Working |
| Profile: My heatmaps & statistics | Per-discipline activity count, total distance, total time, total elevation (except swimming) and GPS route density heatmap. |
| Sport: FIT import | Choose a FIT file from My heatmap, confirm, and save it as a private GPS activity. Requires the import-enabled backend; disabled in demo mode. |
| Sport: my events (joined, past) and event details (join, leave) | Working |
| Sport: connected trail | Placeholder ("coming soon") |
| Social: follow, unfollow, search, member profiles | Working |
| Profile, edit profile, settings, change password, data export, deletion | Working |
| Event details screen | In progress |
| Events feed from partner clubs (Strava) | Working (day-grouped feed in Social > Feed and the full feed opened from Home and Sport, followed clubs first; relayed events link to Strava with "View on Strava"; live Strava relay in progress) |
| Club directory and following clubs | Working |
| In-app admin portal | Working in mock mode (role-gated admin hub, club proposal review, partner club management: list/filter, edit, pause/resume relay, community managers; relayed event moderation: hide and pin). Live data needs the admin endpoints in Back_End_App |

The GitHub issues and epics are the source of truth for planned work: <https://github.com/Campus-Motion/mobile-app-v2/issues>.
