# Privacy promises checked against the backend

Answers to the questions of issue #112. Every answer comes from reading the backend source, [Campus-Motion/Back_End_App](https://github.com/Campus-Motion/Back_End_App) at commit `bc33941` (2026-12-09), not from calling the running service. A backend maintainer should confirm the rows marked **mismatch** against the deployed version, because the code on `main` may not be what runs on `api.campusmotion.ch`.

## Summary

| # | Question | Answer | Result |
|---|---|---|---|
| 1 | What does `DELETE /users/me` do? | Sets `deletion_requested_at`. Nothing is erased. | **mismatch** |
| 2 | What does `DELETE /health` do, is there a purge after 2 years? | The query names a table and a column that do not exist, so it cannot work. No purge job exists. | **mismatch** |
| 3 | Does `GET /users/{id}` return `email` for another member? | No. | ok |
| 4 | Can members be listed by numeric id? | Yes, by any signed-in user. | risk |
| 5 | Is the export complete (Article 20)? | The backend endpoint covers activities only. The Settings export covers most of the rest, but followers and following are cut at 20, and joined events are omitted. | partial |
| 6 | Does `privacy@campusmotion.ch` exist and who reads it? | The mailbox created is `support@campusmotion.ch`, not `privacy@campusmotion.ch`; who reads it still needs confirmation. | **mismatch** |

## 1. Account deletion

Source: `api_v1/src/users/users.service.ts` (`requestDeletion`), `api_v1/src/admin/admin.service.ts` (`deleteUser`), `initdb/02_schema.sql`.

- `DELETE /users/me` runs `UPDATE users SET deletion_requested_at = NOW()` and writes an audit log row. It deletes nothing. The backend's own endpoint documentation says "does not hard-delete immediately".
- The only code that removes a user row is `AdminService.deleteUser` (`DELETE FROM users WHERE id = ...`), run by hand by an admin. No scheduled job, `@Cron` task or script reads `deletion_requested_at` to purge accounts.
- When a user row is deleted, the foreign keys cascade for credentials, health data, activities and waypoints, follows, preferences, comments, likes and notifications. Events and news the user authored are kept with the author set to null. `audit_log.user_id` is set to null. Uploaded files on disk (`/uploads/profiles/...`, `/uploads/activities/...`) are not deleted by `AdminService.deleteUser`.
- Until an admin acts, a member who requested deletion can still sign in (the login query does not check the flag), is still returned by `GET /users/{id}`, `GET /users/{id}/followers` and `GET /users/{id}/following`, and keeps their activities. Only member search hides them.

The Settings dialog (`lib/screens/app/profile/settings.dart`) says "All data will be immediately erased from our servers" and the confirmation snack bar says "permanently deleted". Neither is true today. The audit log also keeps the username, IP address and user agent, and the admin deletion writes the deleted user's email and username into `audit_log.old_value`.

Follow-up needed: backend purge/anonymisation (plus blocking sign-in and cleaning uploaded files and audit PII) in `Campus-Motion/Back_End_App#42`; app Settings dialog rewording in #204; policy wording in #171 and audit-log retention in `Campus-Motion/Back_End_App#44`.

## 2. Health data deletion and retention

Source: `api_v1/src/health/health.service.ts` (`findOwn`, `create`, `delete`), `health.controller.ts`, `initdb/02_schema.sql`.

- The table is `health_data` with a `user_id` column. `HealthService.delete` runs `DELETE FROM healthdata WHERE userid = ...`. No table `healthdata` or column `userid` exists anywhere in the schema or migrations, so the statement fails and `DELETE /health` cannot erase anything. The fix needs a test against a real database.
- `initdb/02_schema.sql` (lines 51 to 52) is also missing a comma between `'health.deleted'` and `'user.update_xp'` in `CREATE TYPE audit_action`, so PostgreSQL concatenates them into `'health.deleteduser.update_xp'` on fresh databases; the audit insert in `HealthService.delete` (`action: 'health.deleted'`) will fail unless that enum is fixed too.
- `HealthService.findOwn` and `create` (`health.service.ts`, lines 72, 85 and 103 to 108) print the full `health_data` row and `CreateHealthDto` to stdout via `console.log` (including `born` and `sensitive_data`, which is currently unencrypted JSON until #111).
- The endpoint documentation describes `DELETE /health` as "deletion request registered", while the code returns "permanently deleted". The two disagree.
- `retain_until` is a column the client writes: when a health record is created the app sets it to two years after the consent date (`HealthData.computeRetainUntil`) and keeps the stored value on later updates. Nothing in the backend reads it: no job deletes health rows after that date. The 2-year retention is not enforced server-side.
- Deleting the account would remove the health row through `ON DELETE CASCADE`, but see section 1: the account is not deleted.

Follow-up needed (backend): fix the `DELETE /health` query and `audit_action` enum with a database test (`Campus-Motion/Back_End_App#41`), remove `console.log` calls on health payloads (`Campus-Motion/Back_End_App#48`), and implement a scheduled purge on `retain_until` (`Campus-Motion/Back_End_App#43`, or stop promising automatic 2-year retention in #171).

## 3. Email of other members

Source: `users.service.ts`.

- `getPublicProfile` returns `id, username, photo_url, section, role, created_at`.
- Search returns `id, username, photo_url, section, role, created_at`.
- Followers and following return `id, username, photo_url, role, followed_at`.

No email, health or location field is returned for another member. `User.fromJson` in the app reads `email`, which is simply absent for other members. The field is still needed for the signed-in member (the profile edit screen prefills it and the Settings export includes it). Result: ok, nothing to change.

## 4. Enumeration of members

- `users.id` is `SERIAL`, and `GET /users/{id}` (as well as `GET /users/{id}/followers` and `GET /users/{id}/following`) returns any member to any signed-in user, so a signed-in client can walk every id and collect usernames, photos, sections, join dates and social graphs. Search needs at least 2 letters and returns at most 20 results.
- `@Throttle` decorators exist only on some event and news routes, and `app.module.ts` does not register `ThrottlerModule` or `ThrottlerGuard` (already tracked in `Back_End_App#17`), so no request limit is enforced on `/users/{id}` or search.
- On the app side, the Social screen (`lib/screens/app/social/index.dart`) now searches by username (`GET /users/search`) and Profile (`lib/screens/app/profile/index.dart`) no longer shows a copyable numeric member id.
- Any signed-in user is a registered member of a closed group (EPFL and UNIL), so this is a limited risk, but the privacy policy should say that username, photo and section are visible to every member (#171).

Follow-up (backend, optional): rate limit the member lookups once `Back_End_App#17` registers the throttler.

## 5. Data export

Source: `fit-imports.service.ts` (`exportActivities`), `activities.controller.ts` (`GET /activities/export`), `users.service.ts` (`getMe`, `getMyEvents`, `getFollowers`, `getFollowing`), and in the app `lib/screens/app/profile/settings.dart` (`_exportData`) and `lib/services/user_service.dart`.

Two different things are called an export:

- **The backend endpoint** `GET /activities/export` returns all of the caller's activities (private and public) with their waypoints and `Cache-Control: no-store`, and nothing else (`activity_photos` is not included, though the app does not call the activity photo endpoints today; see Not checked).
- **The Settings export in the app** builds one JSON file from several endpoints: profile, preferences, health data (including `consent_given_at` and `retain_until` when present), activities, local workout drafts and pending activities, followers, following, followed organizations and organization proposals. If any section fails to load, the export is refused and the user is told which one.

So the export is largely complete for what the app holds. What is still missing:

- **Followers and following are cut at 20.** `UserService.getFollowers` and `getFollowing` (`lib/services/user_service.dart`) call `/users/{id}/followers` and `/users/{id}/following` without `limit` or `cursor` paging, while `UsersService` defaults to 20 rows per page. Any member with more than 20 followers or following receives a truncated list.
- **Joined events are omitted.** The backend already exposes `GET /users/me/events` for `event_participants`, which `_exportData` does not fetch yet.
- **Data held only by the backend** that the app never reads is not in the export, for example `section`, `updated_at`, `last_login_at`, `xp`, `deletion_requested_at` and the audit log entries about the member. Whether Article 20 covers those is a question for the owners (#171).
- The export lives in the app, so there is no export for someone who has no access to the app (#156).

Follow-up (app): #205 (paginate followers/following and include joined events in the export).

## 6. privacy@campusmotion.ch

Nothing in either repository configures or mentions a mailbox for `privacy@campusmotion.ch`. Project owner confirmation (2026-12-09): the mailbox created for the domain is **`support@campusmotion.ch`**, not `privacy@campusmotion.ch`, while `lib/widgets/privacy_policy_dialog.dart` still directs users to `privacy@campusmotion.ch`. Who monitors `support@campusmotion.ch` still needs to be confirmed and recorded for #171.

Follow-up: either create/alias `privacy@campusmotion.ch` to `support@campusmotion.ch` and verify delivery, or switch the in-app privacy policy and store declarations to `support@campusmotion.ch` (#171, #157).

## Not checked

- The deployed backend, as opposed to the source on `main`.
- Database backups: if backups hold data after a deletion, the retention of backups must be stated.
- Where `api.campusmotion.ch` is hosted and its country (#171).
- The photo upload limits beyond what the controller declares.
- Comments and likes: the backend has `comments` and `likes` endpoints that accept free text from members. The app does not call them today, but they matter for #154 if the app ever does.
- Activity photos: the backend exposes `POST`/`GET`/`DELETE /activities/:id/photos` and `GET /activities/export` does not include `activity_photos`. The app does not call those endpoints today; if activity photo uploads are added to the app later, `GET /activities/export` will need to include them.

## Follow-ups

#110 and #114 are closed and have been updated with these verification answers; the mismatches below are tracked in the open issues listed here.

| Mismatch | Owner | Follow-up |
|---|---|---|
| `DELETE /users/me` only sets a flag; Settings dialog promises immediate erasure; login/profile stay active and uploads/audit keep PII | Backend + App | `Campus-Motion/Back_End_App#42` (purge/anonymise, block login, clean uploads/audit PII); app Settings delete dialogs in #204; policy wording in #171 |
| `DELETE /health` queries `healthdata`/`userid`, `audit_action` enum misses a comma, and `health.service.ts` logs health payloads | Backend | `Campus-Motion/Back_End_App#41` (`DELETE /health` and enum fix with DB test), `Campus-Motion/Back_End_App#48` (remove health payload `console.log`) |
| `retain_until` (2-year health retention) is never enforced server-side | Backend | `Campus-Motion/Back_End_App#43` (scheduled purge), or adjust retention claim in #171 |
| Member lookups (`GET /users/{id}`, followers, following) have no active rate limit | Backend | Rate-limit once `Campus-Motion/Back_End_App#17` registers `ThrottlerModule` |
| Settings export cuts followers/following at 20 and omits joined events | App | #205 |
| Audit log keeps username, IP address and user agent after deletion | Backend + Policy | `Campus-Motion/Back_End_App#44` and policy retention wording in #171 |
| Privacy policy lists `privacy@campusmotion.ch`, but the created mailbox is `support@campusmotion.ch` (monitors unconfirmed) | Domain owner + App | Alias `privacy@` or switch policy and store answers to `support@campusmotion.ch` and confirm readers (#171, #157) |

Backend follow-up issues are tracked in `Campus-Motion/Back_End_App` and linked from #133 and #112.
