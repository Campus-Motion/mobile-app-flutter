# Release checklist

One list that takes the team from a merged `main` to a store submission for Android, iOS and the web. Follow it in order and tick each step in the release pull request or issue. Steps that depend on another issue link it by number.

All Flutter commands run from `mobile_app/` with Flutter `3.47.6`, the version pinned in `mobile_app/pubspec.yaml` and CI.

## 1. Version and changelog

- [ ] Choose the version and update `version:` in `mobile_app/pubspec.yaml` in the same pull request as the changelog. It is `1.0.0+1` today: the part before `+` is the version name, the number after it is the build number and must grow with every store upload, or the stores reject the build.
- [ ] Move the entries of `Unreleased` in [../CHANGELOG.md](../CHANGELOG.md) under the new version and date (`YYYY-MM-DD`), following the rules at the top of that file (#126).
- [ ] Merge that change to `main` through a normal pull request.

## 2. Pre-flight on `main`

- [ ] `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, `flutter test --coverage` and `dart run tool/check_coverage.dart` pass.
- [ ] CI is green on `main`, including the release builds once they exist (#128).
- [ ] No open `priority: P0` issue is left in the release epic (#133).
- [ ] Application ID and bundle ID are the final ones, not `com.example.*` (#53), and names, icons and web metadata are the Campus Motion ones (#119).
- [ ] The privacy policy and the Terms of Service match what the app does (#110, #115, #171) and the backend mismatches in [PRIVACY_VERIFICATION.md](PRIVACY_VERIFICATION.md) (#112) are resolved or disclosed.
- [ ] The Settings deletion dialogs (`Delete Account` and `Delete Health Data` in `mobile_app/lib/screens/app/profile/settings.dart`) do not claim immediate or permanent erasure unless the backend actually performs that erasure (#204; policy disclosure alone does not satisfy this requirement).
- [ ] Owners confirm how third-party requests (map tiles, see section 6) are reconciled with `AGENTS.md` section 8 rule 7 ("No third parties. No data leaves the device except to the Campus Motion API."): either serve them through the Campus Motion API, or amend that rule to permit the disclosure and make the privacy policy and the store declarations match.
- [ ] The privacy policy and the Terms of Service are published at public URLs that open without signing in; both stores ask for them.

## 3. Android (Google Play)

- [ ] The release keystore exists, is stored outside the repository, and `android/key.properties` points to it (#120). A release build must fail without it.
- [ ] `flutter build appbundle --release` succeeds and the bundle is signed with the release key (`apksigner verify --print-certs` on an APK built from it, or Play App Signing).
- [ ] Play Console: store listing, screenshots, content rating questionnaire, target audience, and the **Data safety** form (section 6).
- [ ] Play Console: the privacy policy URL, and a web link where an account can be deleted (Play asks for one for apps that create accounts).
- [ ] Upload to an internal or closed test track first, install it from the store on a clean device, then promote with a staged rollout.

## 4. iOS (App Store)

- [ ] In Xcode (`open ios/Runner.xcworkspace`) set the Apple team, the bundle ID and signing for the `Runner` target.
- [ ] `flutter build ipa --release` succeeds and creates the IPA.
- [ ] Upload the IPA to App Store Connect with Xcode Organizer or Transporter (see [Flutter's iOS deployment guide](https://docs.flutter.dev/deployment/ios)).
- [ ] App Store Connect: listing, screenshots, age rating, support URL, privacy policy URL, and the **App Privacy** labels (section 6).
- [ ] Review notes: how a reviewer signs in or creates an account, because demo mode does not exist in release builds. If the app shows other members' content, see [MODERATION.md](MODERATION.md) for what Apple and Google require for reporting and blocking members.
- [ ] Test through TestFlight on a clean device before submitting for review.

## 5. Web

- [ ] The API accepts requests from the web origin (CORS) and the hosting path and `--base-href` are decided (#123).
- [ ] `flutter build web --release --no-web-resources-cdn --base-href <path>` (without `MOCK_API`) succeeds and creates `build/web`, where `<path>` is the hosting path decided in #123 (`/` when the site is served from the root of its host). In Flutter 3.47.6 the web build loads CanvasKit from `www.gstatic.com` (Google's CDN) unless that flag is given, which would send users' IP addresses to a third party; the flag bundles CanvasKit with the app instead.
- [ ] Deploy the contents of `build/web` to the chosen host and serve them over HTTPS. The host is not chosen yet (#123); write the exact deploy command or console steps here once it is.
- [ ] Check for requests to `fonts.gstatic.com`. Flutter web requests fallback fonts from `https://fonts.gstatic.com/s/` (the engine's default `fontFallbackBaseUrl`) whenever a screen shows a glyph that the bundled fonts lack, and the app bundles only SpaceMono, so such a request sends the visitor's IP address to Google. If any appears, bundle fonts that cover those glyphs, or set `fontFallbackBaseUrl` to a self-hosted origin. Declaring `fonts.gstatic.com` instead is possible only after the owners amend `AGENTS.md` section 8 rule 7 for it, as for the map tiles (section 2), and it then belongs in the privacy answers (section 6).
- [ ] On the deployed site: sign in, reload and stay signed in, open Home, Sport and Profile, and load a map. In the browser network tab, requests go only to the web host itself, `api.campusmotion.ch`, `tiles.campusmotion.ch` (and `wmts.geo.admin.ch` only if the optional Satellite style is selected; not to `www.gstatic.com`, and not to `fonts.gstatic.com` unless the owners have declared it under section 2).

### Staging (web)

Every merge into `main` builds the web app (`mobile_app/Dockerfile`) and deploys it to `https://app.staging.campusmotion.ch` through the shared pipeline ([Campus-Motion/deploy](https://github.com/Campus-Motion/deploy)), with `.github/workflows/deploy.yml`. Staging is reachable only from the EPFL network or the EPFL VPN. The workflow offers only staging: `push` (deploy the current `main`) and `rollback-staging`.

One-time setup, by someone who can log into the staging VM:

1. Run `sudo ./add-site.sh` in the `server` folder of the deploy repository clone on the staging VM. Site name `app`, repository `mobile-app-flutter`, container port `80`, domain `app.staging.campusmotion.ch`. For the certificate, answer the same as for the `api` site: `api.staging.campusmotion.ch` and `admin.staging.campusmotion.ch` present Let's Encrypt certificates, so answer `auto`. Nobody signs in before the app address has a browser-trusted certificate: a visitor who clicks through a certificate warning cannot tell the real site from one set up by someone on the same network, and that site could capture their password and session token. Do not answer `internal` unless every tester has installed Caddy's root certificate first.
2. Allow the web origin in the staging API: in `/srv/sites/api/app.env` (private to `github-deploy`: open it with `sudo -u github-deploy nano /srv/sites/api/app.env`) add `https://app.staging.campusmotion.ch` to `CORS_ORIGINS` (comma-separated, keep the existing origins), then restart the API with both the directory change and the command run as that user: `sudo -u github-deploy sh -c 'cd /srv/sites/api && docker compose up -d --force-recreate'`.
3. Check it from a computer on the EPFL network. The API's certificate is publicly trusted, so no certificate option is needed. The first line must show `204`, and a header `Access-Control-Allow-Origin: https://app.staging.campusmotion.ch` must appear:

   ```bash
   curl -i -X OPTIONS https://api.staging.campusmotion.ch/events -H "Origin: https://app.staging.campusmotion.ch" -H "Access-Control-Request-Method: GET"
   ```

4. Run the **Deploy** workflow (action `push`) once, or merge anything into `main`. `app.env` stays empty: the app has no server-side settings, and the staging API address is built into the image by `staging-build-args`.

Production is not set up, and the workflow does not offer it. Add it only when the production site, its address and its CORS origin exist.

## 6. Privacy declarations

Fill the store forms from what the app does today. Check each row against [PRIVACY_VERIFICATION.md](PRIVACY_VERIFICATION.md) (#112) before submitting.

| Topic | What the app does |
|---|---|
| Account data | Username, email and password, sent to the Campus Motion API over HTTPS. |
| Health data | Weight, height and birth date, only after explicit consent, sent inside `sensitive_data` with `client_key_version`. Deletable in Settings. |
| Activity data | Activities (type, title, duration, distance), imported FIT routes and the heatmaps built from them. Private by default. |
| Social data | Followers and following, the public username and photo of members. |
| Device location | The Android manifest declares only `INTERNET` and `ACCESS_NETWORK_STATE`, and iOS declares no location usage description. Confirm whether the app reads device location before answering the location questions. |
| Analytics and advertising | None. No analytics, crash-reporting or advertising SDK. |
| Third parties | Account, activity, health and social data go only to the Campus Motion API, and default map styles (Dark and Standard, Switzerland and Alps coverage) are served first-party by `tiles.campusmotion.ch`. The third-party requests below carry only the device IP address and what the request itself needs. Switching to the optional Satellite (CH) map style requests aerial imagery from `wmts.geo.admin.ch` (Federal Office of Topography swisstopo, Switzerland), which receives only the device IP address and the map area requested. A web build made without `--no-web-resources-cdn` also loads CanvasKit from `www.gstatic.com`, and any web build requests fallback fonts from `fonts.gstatic.com` for glyphs the bundled fonts lack (section 5). Decision (2026-12-02, updated 2026-12-09): optional swisstopo Satellite is accepted for now, although it conflicts with the strict wording of `AGENTS.md` section 8 rule 7 (see section 2), because hosting alpine aerial imagery locally is impractical and navigation may also need external services; revisit when navigation services are chosen. Declare optional `wmts.geo.admin.ch` in the store forms and keep it disclosed in `PrivacyPolicyDialog`. |
| Data in transit | HTTPS. |
| Deletion | In-app: Settings, Delete Health Data and Delete Account. Export: Settings, Export My Data. |

## 7. After the release

- [ ] Tag the release commit `vX.Y.Z` and publish GitHub release notes taken from the changelog.
- [ ] Smoke test the store builds on a clean install: sign up, sign in, log an activity, open the heatmap, export data, log out.
- [ ] Keep the previous build artifacts. Rollback plan: halt the staged rollout on Google Play, remove the version from sale or submit an expedited fix on the App Store, and redeploy the previous build on the web.
- [ ] Open issues for anything found in the smoke test, and add the next `Unreleased` section to the changelog.
