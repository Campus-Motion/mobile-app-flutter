# Privacy promises checked against the backend

Answers to the questions of issue #112. Every answer comes from reading the backend source, [Campus-Motion/Back_End_App](https://github.com/Campus-Motion/Back_End_App) at commit `bc33941` (2026-12-09), not from calling the running service. A backend maintainer should confirm the rows marked **mismatch** against the deployed version, because the code on `main` may not be what runs on `api.campusmotion.ch`.

## Summary

| # | Question | Answer | Result |
|---|---|---|---|
| 1 | What does `DELETE /users/me` do? | Sets `deletion_requested_at`. Nothing is erased. | **mismatch** |
| 2 | What does `DELETE /health` do, is there a purge after 2 years? | The query names a table and a column that do not exist, so it cannot work. No purge job exists. | **mismatch** |
| 3 | Does `GET /users/{id}` return `email` for another member? | No. | ok |
| 4 | Can members be listed by numeric id? | Yes, by any signed-in user. | risk |
| 5 | Is the export complete (Article 20)? | The backend endpoint covers activities only. The Settings export covers most of the rest, but followers and following are probably cut at 20. | partial |
| 6 | Does `privacy@campusmotion.ch` exist and who reads it? | Not answerable from code. | open |

## 1. Account deletion

Source: `api_v1/src/users/users.service.ts` (`requestDeletion`), `api_v1/src/admin/admin.service.ts` (`deleteUser`), `initdb/02_schema.sql`.

- `DELETE /users/me` runs `UPDATE users SET deletion_requested_at = NOW()` and writes an audit log row. It deletes nothing. The backend's own endpoint documentation says "does not hard-delete immediately".
- The only code that removes a user row is `AdminService.deleteUser` (`DELETE FROM users WHERE id = ...`), run by hand by an admin. No scheduled job, `@Cron` task or script reads `deletion_requested_at` to purge accounts.
- When a user row is deleted, the foreign keys cascade for credentials, health data, activities and waypoints, follows, preferences, comments, likes and notifications. Events and news the user authored are kept with the author set to null. `audit_log.user_id` is set to null.
- Until an admin acts, a member who requested deletion can still sign in (the login query does not check the flag), is still returned by `GET /users/{id}`, `GET /users/{id}/followers` and `GET /users/{id}/following`, and keeps their activities. Only member search hides them.

The Settings dialog (`lib/screens/app/profile/settings.dart`) previously said "All data will be immediately erased from our servers" and was updated in #204 to describe submitting a deletion request. The audit log also keeps the username, IP address and user agent, and the admin deletion writes the deleted user's email and username into `audit_log.old_value`.

Follow-up needed (backend): purge or anonymise on request, or reword the promise to match (#110, #171). Decide a retention period for the audit log (#171).

## 2. Health data deletion and retention

Source: `api_v1/src/health/health.service.ts` (`delete`), `health.controller.ts`, `initdb/02_schema.sql`.

- The table is `health_data` with a `user_id` column. `HealthService.delete` runs `DELETE FROM healthdata WHERE userid = ...`. No table `healthdata` or column `userid` exists anywhere in the schema or migrations, so the statement fails and `DELETE /health` cannot erase anything. The fix needs a test against a real database.
- The endpoint documentation describes the same route as "deletion request registered", while the code returns "permanently deleted". The two disagree.
- `retain_until` is a column the client writes: when a health record is created the app sets it to two years after the consent date (`HealthData.computeRetainUntil`) and keeps the stored value on later updates. Nothing in the backend reads it: no job deletes health rows after that date. The 2-year retention is not enforced server-side.
- Deleting the account would remove the health row through `ON DELETE CASCADE`, but see section 1: the account is not deleted.

Follow-up needed (backend): fix the query and add a test, implement a purge on `retain_until`, or stop promising automatic retention.

## 3. Email of other members

Source: `users.service.ts`.

- `getPublicProfile` returns `id, username, photo_url, section, role, created_at`.
- Search returns `id, username, photo_url, section, role, created_at`.
- Followers and following return `id, username, photo_url, role, followed_at`.

No email, health or location field is returned for another member. `User.fromJson` in the app reads `email`, which is simply absent for other members. The field is still needed for the signed-in member (the profile edit screen prefills it and the Settings export includes it). Result: ok, nothing to change.

## 4. Enumeration of members

- `users.id` is `SERIAL`, and `GET /users/{id}` returns any member to any signed-in user, so a signed-in client can walk every id and collect usernames, photos, sections and join dates. Search needs at least 2 letters and returns at most 20 results.
- The `@Throttle` decorators exist only on two event routes, and `app.module.ts` does not register a throttler module, so no request limit is visible for `/users/{id}` or search. A maintainer should confirm.
- Any signed-in user is a registered member of a closed group (EPFL and UNIL), so this is a limited risk, but the privacy policy should say that username, photo and section are visible to every member (#171).

Follow-up (backend, optional): rate limit the member lookups.

## 5. Data export

Source: `fit-imports.service.ts` (`exportActivities`), `activities.controller.ts` (`GET /activities/export`), and in the app `lib/screens/app/profile/settings.dart` (`_exportData`).

Two different things are called an export:

- **The backend endpoint** `GET /activities/export` returns the caller's activities with their waypoints and nothing else.
- **The Settings export in the app** builds one JSON file from several endpoints: profile, preferences, health data (including the consent timestamp when present), activities, local workout drafts and pending activities, followers, following, followed organizations and organization proposals. If any section fails to load, the export is refused and the user is told which one.

So the export is largely complete for what the app holds. What is still missing or unverified:

- **Followers and following may be cut at 20.** `UserService.getFollowers` and `getFollowing` call the endpoints without a limit, and the backend defaults to 20 per page with a cursor. The app does not page, so a member with more than 20 followers gets a partial list in the export. This needs a test and, if confirmed, a fix in the app (#114).
- **Data held only by the backend** that the app never reads is not in the export, for example `last_login_at`, `xp` and the audit log entries about the member. Whether Article 20 covers those is a question for the owners (#171).
- The export lives in the app, so there is no export for someone who has no access to the app (#156).

Follow-up: #114 for the paging gap and the completeness check.

## 6. privacy@campusmotion.ch

Nothing in the backend repository configures or mentions this address. Whether the mailbox exists, and who reads it, can only be answered by whoever owns the domain's mail. Until that is confirmed, the policy and the store listings must not promise an address that does not exist (#171, #154).

## Not checked

- The deployed backend, as opposed to the source on `main`.
- Database backups: if backups hold data after a deletion, the retention of backups must be stated.
- Where `api.campusmotion.ch` is hosted and its country (#171).
- The photo upload limits beyond what the controller declares.
- Comments and likes: the backend has `comments` and `likes` endpoints that accept free text from members. The app does not call them today, but they matter for #154 if the app ever does.

## Follow-ups

| Mismatch | Follow-up |
|---|---|
| Deletion is a flag only, not immediate erasure | Backend: purge or anonymise (`Back_End_App#42`); app: dialog updated (#204), policy (#171) |
| `DELETE /health` queries `healthdata` and `userid` | Backend bug with a test |
| `retain_until` is never enforced | Backend: scheduled purge, or change the promise (#110) |
| Settings export likely cuts followers and following at 20 | #114 |
| Audit log keeps IP address and user agent after deletion | Decide retention (#171) |
| `privacy@campusmotion.ch` unverified | Owner of the domain (#171, #154) |

Issues for the backend rows live in the backend repository and have to be filed there by someone with its triage rights, then linked from #133 and #112.
