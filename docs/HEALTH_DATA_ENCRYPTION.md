# Health data encryption

Answers the spike #111: what "end-to-end encrypted" should mean for health data, how the keys work, what the backend needs, and which package to use. It also records how recorded routes are protected, since the owners asked for routes to be encrypted too (Campus-Motion/Back_End_App#56).

Status: **decided** (2026-12-15). The owners approved option B (section 4) and the `webcrypto` package (section 5). Implemented in #224 (app) and Campus-Motion/Back_End_App#59 (backend), both open.

## 1. What is protected today

| Data | Where | Today |
|---|---|---|
| Weight, height | `health_data.sensitive_data` | Plain JSON text (`{"weight_kg":70.5,"height_cm":180}`), written by `HealthData.toJson` (`mobile_app/lib/models/health.dart`) with `client_key_version: 1`. The column comment says "Base64 E2EE ciphertext", but nothing encrypts it. |
| Birth date | `health_data.born` | Plain `DATE`, `NOT NULL` (`initdb/02_schema.sql`). |
| Routes | `activity_waypoints` | Plain coordinates. Other members can read the routes of public activities (Back_End_App#56). |

In transit everything uses HTTPS. The database roles already keep `admin_role` away from `health_data` (`test/db-level/exp4-e2ee-opacity.spec.ts`), but the server process, the database superuser and any backup can read all three.

## 2. Answers to the spike questions

**Q1. What "encrypted before transmission" must mean.** Encryption on the device, with a key the server never stores in usable form. Encryption at rest on the server alone does not meet the promise: the API process would still hold the key and see the values. GDPR Art. 9 and Art. 32 do not require end-to-end encryption, but the app's architecture already promises it (`sensitive_data`, `client_key_version`), and health data is the most sensitive data the app holds.

**Q2. Where the key comes from.** See the recommended design (section 4): a random data key per member, stored on the server only wrapped by a key derived from the member's password. A second device derives the same wrapping key at sign-in. A password change re-wraps the data key. A lost password loses the health record, which the member re-enters (three values).

**Q3. What the backend accepts today.**
- `POST /health` (`CreateHealthDto`): `born` (date, required), `sensitive_data` (non-empty string, never decrypted, comment "Base64 E2EE ciphertext"), `client_key_version` (integer, at least 1), `consent_given_at`, `retain_until`.
- `PUT /health` (`UpdateHealthDto`): the same fields, optional, **plus** plaintext `weight_kg`, `height_cm` and `heart_rate_bpm`, which `HealthService.update` writes into their own columns.
- No server code reads the health values: the audit entries record field names only ("values not logged"), and no statistics or heatmap uses them.

So the ciphertext contract already exists. The backend needs three changes (section 6): a place to store the wrapped key, `born` moved into the ciphertext, and the plaintext health fields removed from `PUT /health`.

**Q4. Package.** `webcrypto` (section 5). It needs owner approval under `AGENTS.md`.

**Q5. Export, statistics and heatmaps.** Export already reads `GET /health` and builds the file on the device (`ProfileSettingsScreen._exportData`), so it decrypts there. It must not reuse `HealthData.toJson`, which now produces ciphertext for the server: export uses a separate plaintext representation (`HealthData.toExportJson`), so the file stays readable. Heatmaps and the new statistics (Back_End_App#52, #53) use activities and waypoints, not health data, so they are unaffected.

## 3. Options

| Option | How it works | Threat model | Cost |
|---|---|---|---|
| A. Server-side encryption at rest | The API encrypts with a key from its environment before writing. | Protects database dumps and backups. Does not protect against anyone who runs the API or reads its environment. Does not make "end-to-end" true. | Backend only, small. |
| B. Password-wrapped data key (recommended) | A random AES-256 data key per member encrypts the health JSON on the device. The server stores it wrapped by a key derived from the password (PBKDF2). | The database, backups, admins and the server at rest see only ciphertext. A compromised API that captures passwords at sign-in could unwrap the key: the server receives the password today (`POST /auth/login`). | App M, backend S. A lost password loses the health record. |
| C. Device-only key | The key is generated and kept in `flutter_secure_storage`, never leaves the device. | Strongest: the server never sees anything usable. | Every new device, reinstall or web session starts with no health data; the web build has no comparable secure storage. |

## 4. Recommendation: option B

**Keys**
- At the first sign-in after this ships, while the app still has the password the server just accepted, it generates a random 256-bit **data key**. Doing it at sign-in rather than at the first health save matters: a restored session (`AuthService` reloading the stored token) never has the password, and the app must not keep it.
- It derives a **wrapping key** from the password with PBKDF2-HMAC-SHA256, 600,000 iterations (OWASP Password Storage Cheat Sheet), and a random 16-byte salt.
- It encrypts the data key with AES-256-GCM under the wrapping key and stores the result, the **key envelope**, on the server: `{version, kdf: "pbkdf2-sha256", iterations, salt, nonce, wrapped_key}`, all Base64.
- The plain data key lives only in memory and in `flutter_secure_storage` on the device, and is erased at sign-out with the rest of the session (`AuthService.logout`). A restored session reads it from there. If it is missing (secure storage was cleared), health data stays locked until the next sign-in, which has the password again.

**Health record**
- `sensitive_data` becomes Base64 of `nonce (12 bytes) || AES-256-GCM ciphertext and tag` of the JSON `{"weight_kg", "height_cm", "born"}`.
- `client_key_version: 2` marks the new format. `1` stays readable as today's plain JSON, and the app re-saves a version 1 record as version 2 at the member's next sign-in, right after it unlocks the key, so existing records move over without a backend migration. (At sign-in rather than on load, so that reading a record never turns into a hidden write.)
- When the backend accepts a version 2 record, it clears the plaintext `born`, `weight_kg`, `height_cm` and `heart_rate_bpm` columns, so the migration leaves no plaintext copy behind.
- The version never goes down. An older app that cannot read version 2 would otherwise save version 1 plaintext, or empty values, over the encrypted record: the backend answers `409` to a version lower than the stored one and leaves the record unchanged.

**Sign-in on any device**
- After `POST /auth/login`, the app fetches the envelope, derives the wrapping key from the password it already has, and unwraps the data key.
- No envelope means the member has not signed in since this shipped; it does not mean there is no health record. The app creates the envelope, then checks `GET /health`: a version 1 record is re-saved as version 2 (above), and no record means no health data yet.
- The first envelope is created with `POST /users/me/key-envelope`, which never replaces one. If two devices sign in for the first time together, the second gets `409`, opens the stored envelope with the same password and uses that data key, instead of a key of its own that the stored record was not encrypted with.

**Password change** (`ChangePasswordScreen`)
- The app unwraps with the current password, re-wraps with the new one, and sends the new envelope in the same request as the password change, so the two cannot drift apart.

**Lost password** (future reset, #72 and Back_End_App#13)
- The envelope can no longer be opened. The app says so once, deletes the old health record (`DELETE /health`), replaces the envelope (`PUT /users/me/key-envelope`) and asks the member to enter their health data again. This is acceptable because the record is three values the member knows.
- This depends on `DELETE /health` really erasing the row. Its query named a table and column that do not exist; Back_End_App#45 fixes it and adds a real-database test (`test/health/health-delete.e2e-spec.ts`). Check the deployed backend before relying on it.

**Residual risk, stated honestly**
- The server sees the password at sign-in, so whoever controls a running API could capture it and unwrap the key. Closing that gap means deriving a separate authentication secret on the device so the server never sees the password. That changes sign-in for every account and is left for later.

## 5. Package: `webcrypto`

| | `webcrypto` | `cryptography` + `cryptography_flutter` |
|---|---|---|
| Publisher | google.dev, verified ("not an officially supported Google product") | dint.dev, verified |
| Latest release | 0.6.4, December 2026 | 2.9.0 and 2.3.4, both about 12 months old |
| Platforms | Android, iOS, web, desktop | Android, iOS, web, desktop; the native plugin covers Android, iOS, macOS only |
| AES-GCM, PBKDF2 | Yes, BoringSSL through FFI on mobile, the browser's Web Crypto on web | Yes, native on mobile with the plugin, Web Crypto on web |
| Argon2id | No | Yes, but not accelerated natively and not available in Web Crypto |
| Notes | Web needs a secure context (HTTPS or localhost), which production and staging have. No `deriveKey`: derive bits, then import them as a key. | Two packages to keep in step. |

Sources: https://pub.dev/packages/webcrypto, https://pub.dev/packages/cryptography, https://pub.dev/packages/cryptography_flutter.

`webcrypto` wins on maintenance, one package, and native speed on every platform for the two algorithms the design needs. Argon2id would be a stronger password hash, but neither package can run it fast on all three platforms, and PBKDF2 at the OWASP work factor is the standard choice where Argon2id is unavailable.

## 6. Follow-up issues

Both are filed and implemented; the lists below are the scope they were written from.

**App: `feat(profile): encrypt health data on the device`** (#222, implemented in #224)
- `HealthCryptoService` in `lib/services/` with key generation, wrapping, unwrapping, encryption and decryption, unit-tested against fixed vectors.
- `HealthData.toJson`, `fromJson`: version 2 format with `born` inside the ciphertext, version 1 still readable and upgraded at the next sign-in. A separate plaintext representation for Export My Data.
- Sign-in, sign-out, Change Password and the "cannot unlock" path as in section 4.
- Mock handlers for the envelope endpoints.
- The privacy policy (`PrivacyPolicyDialog`) and `docs/ARCHITECTURE.md` section 6 say health data is encrypted on the device only when this ships.

**Backend: `feat(health): store key envelopes and accept only encrypted health data`** (Back_End_App#58, implemented in Back_End_App#59)
- `GET`, `POST` (first envelope only, `409` if one exists) and `PUT` (replace, after a lost password) `/users/me/key-envelope`, owner-only, one envelope per member, deleted with the account.
- `PUT /auth/password` accepts an optional `key_envelope` and saves it in the same transaction.
- `health_data.born` becomes nullable and the DTOs stop requiring it. `PUT /health` stops accepting `weight_kg`, `height_cm` and `heart_rate_bpm`; the plaintext columns are dropped by a migration after existing data is checked.
- Accepting a version 2 record clears the plaintext columns, and a lower `client_key_version` than the stored one gets `409`.
- `DELETE /health` must work for the lost-password path (fixed in Back_End_App#45).
- A DB-level test proves the envelope is unreadable by other members and by `admin_role`.

## 7. Routes

Today other signed-in members can read the route of a public activity (section 1); the owners accepted that for this release (2026-12-15, #181). Back_End_App#56 is the follow-up that makes routes owner-only and encrypted at rest; its storage design is in Back_End_App#55. After it, routes stay readable by the server, but only for their owner. End-to-end encryption does not fit them today: the server parses FIT files, computes distance, elevation and statistics from the points (Back_End_App#53), and builds heatmaps from them. Encrypting routes on the device would move all of that into the app, a change much larger than this one. Revisit once health data encryption has shipped.

## 8. Until this ships

The privacy policy keeps saying health data is sent over HTTPS (TLS) and makes no encryption claim (#110, #219). `PrivacyPolicyDialog`'s test checks that the word "encrypt" does not appear until the feature exists.
