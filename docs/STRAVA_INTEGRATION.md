# Strava integration

How partner clubs' Strava events reach Campus Motion, and why. This answers the spike in #16 and is the input for the organization models in #17.

## Decision

**Email relay, plus manual events.** We do not call the Strava API for club events. A dedicated Strava account joins each partner club, with the club's agreement, and receives Strava's email announcement for every new club event. A backend job reads these emails and publishes each event as a Campus Motion event with a "View on Strava" link, where people sign up. Events that never got an announcement (created before we joined the club) are added by hand on the admin website or, later, by the club's community manager.

The relay already exists in the backend: `api_v1/src/strava-relay/` in Campus-Motion/Back_End_App (setup and behaviour in its README). It runs every 10 minutes and only publishes clubs listed as partners.

## Answers

### 1. Endpoint

The public Strava API v3 reference documents club endpoints (`GET /clubs/{id}`, `/clubs/{id}/members`, `/clubs/{id}/activities`, `/clubs/{id}/admins`), but **no endpoint for club group events**. `GET /clubs/{id}/group_events` exists in practice but is undocumented, so it can change or disappear without notice, and reading a club needs the OAuth token of one of its members.

Source: [Strava API v3 reference](https://developers.strava.com/docs/reference/).

### 2. Terms

Section 2.3 of the Strava API Policy only lets an app show a user's Strava data to that same user, and forbids showing data related to other users, **even when it is public on Strava**. A club's events are created by its admins, so showing them to Campus Motion users through the API is not allowed. The policy is part of the API Agreement.

The email relay does not use the API: it republishes an announcement that the club itself sent to its members, with the club's written agreement (collected by the "Propose your club" form, #19). We only keep the facts needed to point to the event (title, start time, club, link) and no member data.

Sources: [Strava API Policy](https://www.strava.com/legal/api_policy), [Strava API Agreement](https://www.strava.com/api-agreement).

### 3. Branding

- A link to an event on Strava uses the exact text **"View on Strava"**.
- We do not use the "Powered by Strava" logo: we do not display data from the Strava API.
- Nothing in the app may suggest that Strava develops or sponsors Campus Motion. Write "Strava", never modify its logo.

Source: [Strava API Brand Guidelines](https://developers.strava.com/guidelines/).

### 4. Rate limits

Not applicable to the relay, which makes no Strava API calls. For reference, the default limits of a Strava API app are 200 requests every 15 minutes and 2,000 a day overall, and 100 every 15 minutes and 1,000 a day for most endpoints. Most endpoints hit the daily limit first: polling 20 clubs every 15 minutes needs 1,920 requests a day, so 20 clubs fit only every 30 minutes (960 a day), and 100 clubs only every 3 hours (800 a day).

Source: [Strava rate limits](https://developers.strava.com/docs/rate-limits/).

### 5. Auth model

One service account (`events.campusmotion@gmail.com`) joins the partner clubs. Community managers do not connect their Strava account. The relay signs in to our API with its own moderator account.

### 6. Fallback

Already part of the decision: events the relay misses are added manually. If Strava changes its email format, unrecognised emails are starred in the inbox and the parser is updated (see the relay README).

## Field mapping

From a Strava announcement email to the `Event` model in the app (#17):

| Strava announcement | API field (`GET /events`) | `Event` field | Notes |
|---|---|---|---|
| Event title | `title` | `title` | |
| Date and time ("le ven. 30 oct. à 18:00") | `start_time` | `startTime` | Lausanne time converted to UTC; the year is inferred from the email date. |
| Club | `organization` (`id`, `name`, `logo_url`) | `organization` | Matched by Strava club id. |
| Link to the event | `strava_url` | `externalUrl` | Existing column on `events`. |
| (always) | `source: "strava"` | `source` | `campus_motion` for every other event. |
| Club's sport | `type` | `sport` | Set per club in the relay configuration. |
| Description, meeting point, route | not relayed | | The email does not contain them reliably; people read them on Strava. |
| Participants | not relayed | | Managed on Strava ("Participants are managed on Strava"). |

## Backend issues to file in Campus-Motion/Back_End_App

1. **Organizations data model:** extend the unused `communities` table into organizations (`strava_club_id`, `strava_url`, `sport_types`, `city`, `status`), and add followers, managers and proposals tables, with grants and row-level security.
2. **Organization endpoints for users:** directory, organization page and events, follow and unfollow, proposals (see [api/organizations.md](api/organizations.md)).
3. **Event source fields:** `source`, `organization_id`, `is_pinned` and `is_hidden` on events; the `organization_ids` and `followed_only` filters on `GET /events`; hidden events excluded.
4. **Relay reads partners from the database:** replace the `STRAVA_RELAY_CLUBS` environment variable with active organizations, and set `organization_id` and `source` on relayed events.
5. **Admin endpoints:** proposals, organizations, managers and event moderation, all returning 403 to non-admins.
