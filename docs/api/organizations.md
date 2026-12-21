# Organizations API

The contract for partner organizations (Strava clubs), their relayed events and their administration. The app implements it in mock mode (`MockDataService`); the backend implements it in Campus-Motion/Back_End_App (issues listed in [../STRAVA_INTEGRATION.md](../STRAVA_INTEGRATION.md#backend-issues-to-file-in-campus-motionback_end_app)). Conventions are the same as in [../API.md](../API.md): JSON, `snake_case`, lists wrapped in `{ "data": [ ... ] }`, errors as `{ "message": "..." }`.

On the backend, organizations extend the existing `communities` table; `events.community_id` becomes the event's organization.

## Objects

### Organization

```json
{
  "id": 1,
  "name": "Lakeside Runners",
  "description": "Weekly runs along the lake for all levels.",
  "logo_url": null,
  "strava_club_id": "1234567",
  "strava_url": "https://www.strava.com/clubs/1234567",
  "sport_types": ["run"],
  "city": "Lausanne",
  "follower_count": 42,
  "is_followed": true,
  "status": "active"
}
```

- `sport_types`: activity types, as in `GET /activities` (`run`, `cycle`, `walk`, `hike`, `swim`, `other`; see `ActivityType`).
- `is_followed`: whether the signed-in user follows it.
- `status`: `pending`, `active` or `paused`. Users only ever see `active` organizations; a paused organization's events are hidden too.

### Organization summary (inside an event)

```json
{ "id": 1, "name": "Lakeside Runners", "logo_url": null }
```

### Event, new fields

`GET /events`, `GET /events/{id}` and `GET /organizations/{id}/events` return events with these extra fields. All are optional, so an older payload still parses.

| Field | Type | Default | Meaning |
|---|---|---|---|
| `source` | `campus_motion` or `strava` | `campus_motion` | Where the event comes from. |
| `organization` | organization summary or `null` | `null` | Who organizes it; `null` for Campus Motion's own events. |
| `strava_url` | string or `null` | `null` | Link to the event on Strava (existing column). The app shows "View on Strava" only for a group event page, `https://www.strava.com/clubs/<id or slug>/group_events/<id>`. |
| `location` | string or `null` | `null` | Meeting point. |
| `is_pinned` | boolean | `false` | Shown first in the feed. |

Admin responses also include `is_hidden` (boolean).

### Organization proposal

```json
{
  "id": 7,
  "club_name": "Dorigny Cycling Club",
  "strava_url": "https://www.strava.com/clubs/dorigny-cc",
  "description": "Road rides from campus every Saturday.",
  "contact_name": "Alex Martin",
  "contact_email": "alex.martin@epfl.ch",
  "is_organizer": true,
  "status": "pending",
  "rejection_reason": null,
  "submitted_at": "2026-12-01T09:30:00Z",
  "submitted_by": 1
}
```

`is_organizer` is the club's consent: the sender confirms they organize the club and agree that its public events are shown in Campus Motion. A proposal without it is rejected with 400.

## User endpoints (`OrganizationService`)

| Method | Path | Success | Errors |
|---|---|---|---|
| GET | `/organizations?q=&limit=&offset=` | 200, active organizations whose name contains `q` (case-insensitive) | |
| GET | `/organizations/{id}` | 200, the organization | 404 unknown or not active |
| GET | `/organizations/{id}/events?after=` | 200, its visible events, by start time | 404 unknown or not active |
| POST | `/organizations/{id}/followers` | 201 `{ "follower_count": 43 }` | 404, 409 already following |
| DELETE | `/organizations/{id}/followers` | 200 `{ "follower_count": 42 }` | 404 unknown or not following. Works on a paused organization, so a user can always unfollow. |
| GET | `/users/me/organizations` | 200, the organizations the user follows, paused ones included (with their `status`), so the data export is complete. The feed also uses it to know whether the user follows any club | |
| GET | `/users/me/organization-proposals` | 200, the proposals the user submitted, for the data export | |
| POST | `/organization-proposals` | 201, the proposal (`status: pending`) | 400 missing or non-text field, a `strava_url` that is not a Strava club link (`https://www.strava.com/clubs/<id or slug>`), or no consent, 409 the club is already proposed or a partner |

`GET /events` gains two query parameters:

- `organization_ids=1,3`: only events of these organizations.
- `followed_only=true`: only events of organizations the user follows.

It never returns hidden events or events of paused organizations.

`POST` and `DELETE /events/{id}/participants` answer **409** `{ "message": "Sign up for this event on Strava" }` for a relayed event: people sign up on Strava.

The list of clubs a user follows is private: it is not part of `GET /users/{id}`.

## Admin endpoints (`AdminService`)

All return **403** `{ "message": "Forbidden" }` to anyone who is not an `admin`. The app hides these screens from other users, but the server check is what protects them.

| Method | Path | Body | Success | Errors |
|---|---|---|---|---|
| GET | `/admin/organization-proposals?status=` | | 200, proposals, newest first | |
| POST | `/admin/organization-proposals/{id}/approve` | `{ "strava_club_id": "1234567", "sport_types": ["run"] }`, both required | 200, the new organization (`active`) | 400 missing or invalid field, 404, 409 not pending or club id used by another club |
| POST | `/admin/organization-proposals/{id}/reject` | `{ "reason": "..." }` (at least 10 characters) | 200, the proposal | 400, 404, 409 not pending |
| GET | `/admin/organizations?status=` | | 200, all organizations, any status | |
| PUT | `/admin/organizations/{id}` | any of `name`, `description`, `logo_url`, `strava_club_id` (`null` unlinks the club from Strava: the relay ignores it), `sport_types`, `status` (`active` or `paused`) | 200, the organization | 400, 404, 409 club id used by another club |
| GET | `/admin/organizations/{id}/managers` | | 200, users (`id`, `username`, `photo_url`) | 404 |
| POST | `/admin/organizations/{id}/managers/{user_id}` | | 201, the managers | 404, 409 already a manager |
| DELETE | `/admin/organizations/{id}/managers/{user_id}` | | 200, the managers | 404 |
| GET | `/admin/events?after=&organization_id=&source=` | | 200, events by start time, including hidden ones, with `is_hidden` | |
| PUT | `/admin/events/{id}` | `{ "is_hidden": true }` and/or `{ "is_pinned": true }` | 200, the event | 404 |

### Approving a club

A proposal only has the club's link, and a link like `https://www.strava.com/clubs/dorigny-cc` holds a name, not the number the relay needs. To approve, the admin:

1. Opens the club on Strava and reads its number (in the club's page or member links, `strava.com/clubs/<number>`), and picks its sports.
2. Calls `approve` with `strava_club_id` and `sport_types`.
3. Has the service account (`events.campusmotion@gmail.com`) join the club on Strava, so it receives the club's event announcements.

From then on the relay matches each announcement email to the club by `strava_club_id` and publishes the event with the club as its `organization`. Events created before the service account joined are added by hand.

Community managers are stored per organization, not as a global role: the user roles stay `user`, `moderator` and `admin`.

There is no "sync now" endpoint: the relay reads new announcements every 10 minutes.
