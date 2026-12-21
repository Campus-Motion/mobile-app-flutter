# Backend API

The REST contract the app consumes, as implemented in `mobile_app/lib/services/`. The backend lives in its own repository (Campus-Motion/Back_End_App) and owns the authoritative contract; this page records what the app expects so mobile work can proceed without reading backend code. When a service changes an endpoint, update this page and `MockDataService` in the same PR.

## Basics

| | |
|---|---|
| Base URL | `https://api.campusmotion.ch` (`ApiService.baseUrl`). Debug and profile builds can use another server with `--dart-define=API_BASE_URL=http://localhost:3000`; release builds ignore the override |
| Format | JSON request and response bodies, `Content-Type: application/json; charset=UTF-8` |
| Auth | `Authorization: Bearer <access_token>`, token returned by `POST /auth/login`, stored in platform secure storage and held in memory by `ApiService` |
| List envelope | List endpoints return `{ "data": [ ... ] }` |
| Web | The backend CORS allow-list must include the page origin; local runs use `http://localhost:8080` |

### Roles

| Role | Can |
|---|---|
| `user` | Manage their own data (default role). |
| `moderator` | Also create events and post news. |
| `admin` | Full access, including user management and moderation. |

### Query parameters on lists

List endpoints accept optional pagination and filter parameters, for example `GET /events?limit=5&after=2026-04-01T00:00:00Z`. The ones the app uses are listed per endpoint below.

## Endpoints

### Auth (`AuthService`)

| Method | Path | Purpose |
|---|---|---|
| POST | `/auth/register` | Create an account (`username`, `email`, `password`, `terms_accepted_at` in UTC ISO 8601, `terms_version`). |
| POST | `/auth/login` | Sign in; returns the access token. |
| POST | `/auth/logout` | Invalidate the session. |
| PUT | `/auth/password` | Change password (current and new password). |

### Users and social (`UserService`)

| Method | Path | Purpose |
|---|---|---|
| GET | `/users/me` | Current user. |
| PUT | `/users/me` | Update `username` or `email`. |
| DELETE | `/users/me` | Delete the account and all its data (GDPR Art. 17). |
| POST | `/users/me/photo` | Upload a profile photo (multipart, field `photo`); returns `photo_url`. |
| GET | `/users/me/preferences` | Sport preferences. |
| PUT | `/users/me/preferences` | Update preferences. |
| GET | `/users/{id}` | Another user's public profile. |
| GET | `/users/search?q=&limit=` | Members whose username starts with `q` (case-insensitive, at least 2 characters, at most 20 results, public fields only). |
| GET | `/users/{id}/followers` | Followers list. Query: `limit` (default `20`), `cursor` (user ID). Returns `{ data, meta: { total, limit, has_more, next_cursor } }`. |
| GET | `/users/{id}/following` | Following list. Query: `limit` (default `20`), `cursor` (user ID). Returns `{ data, meta: { total, limit, has_more, next_cursor } }`. |
| POST | `/users/{id}/follow` | Follow a user. |
| DELETE | `/users/{id}/follow` | Unfollow a user. |

### Health (`UserService`)

Special-category data. See [ARCHITECTURE.md](ARCHITECTURE.md#6-privacy-architecture-gdpr) before touching these.

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | The user's health record, or 404 if none. |
| POST | `/health` | Create it. Requires `consent_given_at`; metrics travel inside `sensitive_data` with `client_key_version`. |
| PUT | `/health` | Update it. |
| DELETE | `/health` | Delete it (consent withdrawn or erasure request). |

### Activities (`ActivityService`)

| Method | Path | Purpose |
|---|---|---|
| GET | `/users/me/activities` | Current user's own activities (private and public), cursor-paginated in `(started_at DESC, id DESC)` order. Query: `limit` (default `20`, max `100`), `cursor`, `type`, `after`, `before`, `public`. Returns `{ data, meta: { limit, has_more, next_cursor } }`. Falls back to `GET /activities` filtered to the signed-in user on HTTP 404 until `Back_End_App#33` is deployed. |
| GET | `/users/me/activities/stats` | Aggregated personal discipline statistics (`activity_count`, `gps_activity_count`, `total_distance_km`, `total_duration_minutes`, `total_elevation_gain_m`, `total_elevation_loss_m`, `longest_distance_km`, `longest_duration_minutes`, `biggest_elevation_m`). Query: `type`, `after`, `before`, `group_by=type`. Returns `Cache-Control: no-store`. Falls back to owned-activity aggregation with bounded waypoint fetches on HTTP 404 until `Back_End_App#34` is deployed. |
| GET | `/activities` | Legacy list. Query: `limit`, `cursor`, `type`, `public`. Returns `duration` (minutes) and optional `distance_km` (kilometres). |
| GET | `/activities/heatmap` | Personal GPS heatmap from the latest 20 activities with at least two waypoints; 204 when no moving route is available. |
| GET | `/activities/{id}` | One activity (includes `duration` and optional `distance_km`). |
| POST | `/activities` | Log an activity (`is_public` defaults to `false`; accepts `title`, `type`, optional `body`, optional `duration` in minutes, and optional `distance_km` in kilometres). |
| PUT | `/activities/{id}` | Update fields (including `duration` and `distance_km`). |
| DELETE | `/activities/{id}` | Delete. |

### Events (`EventService`)

| Method | Path | Purpose |
|---|---|---|
| GET | `/events` | List. Query: `limit`, `offset`, `after` (ISO 8601, upcoming only), `organization_ids` (comma-separated), `followed_only` (`true`). |
| GET | `/users/me/events` | Events the signed-in user joined (includes `joined_at`), ordered by start time. Used by the Sport tab's Events list and the Settings data export. Query: `limit` (default `20`, max `100`), `offset`, `after`, `before`. Returns `{ data, meta: { total, limit, offset, has_more } }`. |
| GET | `/events/{id}` | One event. |
| GET | `/events/{id}/participants` | Participants (list of users). |
| POST | `/events/{id}/participants` | Join. |
| DELETE | `/events/{id}/participants` | Leave. |

### Routes (`LoopRouteService`)

| Method | Path | Purpose |
|---|---|---|
| POST | `/routes/generate` | Up to three running loops for `distance_km` (1 to 12) and `difficulty` (`easy`, `moderate`, `hard`), starting inside EPFL. Returns `{ "data": [ route ] }`; each route has `id`, `length_km`, `gain_m`, `loss_m`, `mean_difficulty`, `max_grade_pct`, `path` (`[latitude, longitude]` points) and `difficulty` (one value per step of `path`). `503` when the planner is busy. |

### News (`NewsService`)

| Method | Path | Purpose |
|---|---|---|
| GET | `/news` | Latest news items. |

### Organizations (`OrganizationService`)

Partner clubs whose Strava events are relayed into the feed. Full contract, including the admin endpoints: [api/organizations.md](api/organizations.md).

| Method | Path | Purpose |
|---|---|---|
| GET | `/organizations` | Directory of active organizations. Query: `q`, `limit`, `offset`. |
| GET | `/organizations/{id}` | One organization. |
| GET | `/organizations/{id}/events` | Its visible events, by start time. Query: `after`. |
| POST | `/organizations/{id}/followers` | Follow. |
| DELETE | `/organizations/{id}/followers` | Unfollow. |
| GET | `/users/me/organizations` | Organizations the user follows. |
| GET | `/users/me/organization-proposals` | Proposals the user submitted (data export). |
| POST | `/organization-proposals` | Propose a club. |

### Admin (`AdminService`)

All admin endpoints require the `admin` role and return `403 Forbidden` to other users. Full contract: [api/organizations.md](api/organizations.md#admin-endpoints-adminservice).

| Method | Path | Purpose |
|---|---|---|
| GET | `/admin/organization-proposals?status=` | List club proposals (newest first), optionally filtered by `pending`, `approved` or `rejected`. |
| POST | `/admin/organization-proposals/{id}/approve` | Approve a pending proposal with `strava_club_id` and `sport_types`; returns the new active `Organization`. |
| POST | `/admin/organization-proposals/{id}/reject` | Reject a pending proposal with `reason` (at least 10 characters); returns the updated `OrganizationProposal`. |
| GET | `/admin/organizations` | All partner organizations, any status. Query: `status` (`active` or `paused`). |
| PUT | `/admin/organizations/{id}` | Update `name`, `description`, `logo_url`, `strava_club_id` (`null` unlinks from Strava), `sport_types`, or `status` (`active` or `paused`). |
| GET | `/admin/organizations/{id}/managers` | The organization's community managers (`id`, `username`, `photo_url`). |
| POST | `/admin/organizations/{id}/managers/{user_id}` | Make a user a community manager; returns the managers. 409 when they already are one. |
| DELETE | `/admin/organizations/{id}/managers/{user_id}` | Remove a community manager; returns the managers. |
| GET | `/admin/events?after=&organization_id=&source=` | Events by start time, hidden ones included, with `is_hidden`. `source` is `strava` or `campus_motion`. |
| PUT | `/admin/events/{id}` | Hide or show (`is_hidden`) and pin or unpin (`is_pinned`) an event; returns the event. |

## Models

Each response is parsed into a model in `mobile_app/lib/models/`: `User`, `UserPreferences`, `HealthData`, `Activity`, `Event`, `NewsItem`, `Organization`, `OrganizationProposal`. JSON keys are `snake_case`; Dart fields are `camelCase`; the mapping lives in each model's `fromJson` and `toJson`. A new field must be optional or defaulted in `fromJson` so older payloads still parse.

## Adding or changing an endpoint

1. Agree on the shape with the backend owner (link the backend issue in your PR).
2. Add or change the method in the right service; parse into a model; throw a readable `Exception` on a non-success status.
3. Add the handler to `MockDataService` with realistic data.
4. Add a test that runs the service in mock mode.
5. Update the tables on this page.

### Personal heatmap response

`ActivityService.getHeatmap()` calls `GET /activities/heatmap` with the existing
Bearer token. No user ID is accepted: the backend selects the signed-in owner's
activities, including private routes and excluding everyone else's public routes.
The internal renderer receives only latitude, longitude and recorded timestamps.
A 200 response contains `image` (PNG data URL), `bounds` (`[[south, west],
[north, east]]`), `runs`, `points`, `pixel_m` and `saturation`. No GPS tracks,
images or identity are cached or stored by the rendering flow. Responses use
`Cache-Control: no-store`. No qualifying data returns 204, excessive GPS data
returns 413 and an unavailable renderer returns 503.

The app displays the raster in a zoomable viewer without third-party map tiles.
Mock mode uses a synthetic route image. Manually logged activities have no GPS
route; activities populated through FIT import or the existing waypoint endpoint appear.

### FIT imports and activity export

The import-enabled backend accepts `POST /activities/import-fit` with Bearer
JWT and multipart field `file`. It creates one private activity (`type: other`,
`title: Imported FIT activity`) plus its GPS waypoints, returning the activity
with HTTP 201. The original file and health/sensor fields are discarded. Limits
are one FIT file, 10 MiB and 100,000 GPS points; unsupported/corrupt files return
422, oversized input 413, expired login 401 and an unavailable decoder 503.
Each import creates a new activity; duplicate uploads are not deduplicated.

`ActivityService.importFit` uses the shared `ApiService.uploadFile`. Multipart
writes never fall back to mock success. Demo mode returns a controlled error
without retaining the file or inventing a saved activity. `GET /activities/export`
returns all owned activities with GPS waypoints for the Settings data export;
other users' public activities are excluded. Import and export responses use
`Cache-Control: no-store`. A backend and renderer deployment is needed to use
these endpoints with real data.
