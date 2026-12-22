# Privacy answers for the stores

The answers for the Google Play **Data safety** form and the App Store Connect **App Privacy** labels (#157). They are taken from [RELEASE.md section 6](../RELEASE.md#6-privacy-declarations), checked against the backend findings in [PRIVACY_VERIFICATION.md](../PRIVACY_VERIFICATION.md) (#112) and against the code on `main`. The form wording changes from time to time: match each answer to the closest question on the day and record any difference here.

The privacy policy these answers must agree with is the text in PR #219 (open, closes #171). Rows that depend on it are marked **#219**. If #219 changes before it merges, update this file in the same week.

## What the app collects

The inventory both forms are built from. "Required" means a member cannot use the app without it.

| Data | Where it comes from | Required | Sent to | Visible to other members |
|---|---|---|---|---|
| Username | Sign-up, Edit Profile | Yes | Campus Motion API | Yes, to every signed-in member (search, followers, following, member profile) |
| Email address | Sign-up, Edit Profile | Yes | Campus Motion API | No (`GET /users/{id}` does not return it, PRIVACY_VERIFICATION section 3) |
| Password | Sign-up, change password | Yes | Campus Motion API (stored as a hash, **#219**) | No |
| Weight, height | Edit Profile, only after the consent checkbox | No | Campus Motion API inside `sensitive_data` | No |
| Date of birth | Edit Profile, only after the consent checkbox | No | Campus Motion API | No |
| Activities: type, title, duration, distance, date | Record, Log, FIT import | No | Campus Motion API | Only activities the member makes public; no screen shows another member's activities today ([MODERATION.md](../MODERATION.md) section 1) |
| GPS routes (coordinates and timestamps) | FIT files the member imports. The app does not read the device location: the Android manifest declares only `INTERNET` and `ACCESS_NETWORK_STATE`, and `Info.plist` has no location usage description. | No | Campus Motion API. The original FIT file and its health and sensor fields are discarded by the server ([API.md](../API.md)). | Same as activities (**#219** says a public activity shows its route to other members) |
| Event GPS route | FIT file the organizer imports for a past event | No | Campus Motion API | Yes, to members who open the event, whatever the visibility of the organizer's own activities. The backend access rule of `/events/{id}/waypoints` is not in this repository. |
| Fitness preferences: sports, levels, intensity, goals, distances | Profile | No | Campus Motion API | No |
| Follows, followers, joined events, followed clubs | Social and Sport tabs | No | Campus Motion API | Follows and followers: yes |
| Club proposal: club name, Strava link, description, contact name and email | Social > Clubs > Propose | No | Campus Motion API | No (admins only) |
| Profile photo | The app shows a photo from the backend but has **no screen to upload one** (`UserService.uploadPhoto` is not called by any screen). | - | - | Yes, if one exists |
| Security log: action, time, outcome, user id, username, IP address, app or browser identifier | Created by the server on sign-in, registration, password and health changes, and refused requests | Yes (automatic) | Campus Motion API | No |
| Workout drafts and pending activities | Kept on the device in secure storage until they are saved | - | Not sent until saved | No |

Not collected: contacts, messages, calendar, audio, photos or videos from the device, files other than FIT files, payment data, web browsing, advertising ID, crash logs, diagnostics, device location.

Third parties that receive a request from the app (RELEASE.md section 6, **#219**):

- `wmts.geo.admin.ch` (swisstopo, Switzerland), only when the member selects the optional Satellite map: the device IP address and the map area shown.
- `www.strava.com`, only when the member taps "View on Strava": the link opens outside the app, under Strava's own policy.
- Club logos: `OrganizationAvatar` and `EventPreviewCard` load each club's `logo_url`, an HTTPS address an admin types in, so the device fetches the image from whatever host that address names. See open question 6.
- Infomaniak (Switzerland) hosts the Campus Motion servers (**#219**). This is a service provider, not a third party in the sense of either form.

## Google Play: Data safety

### Overview questions

| Question | Answer | Why |
|---|---|---|
| Does your app collect or share any of the required user data types? | Yes | Account, health, fitness and location data are sent to the Campus Motion API. |
| Is all of the user data collected by your app encrypted in transit? | Yes | Every request uses HTTPS (`ApiService`, `RouteMap` tile URLs). |
| Which of the following methods of account creation does your app support? | Username and password (with email) | `lib/screens/auth/sign_up.dart`. No sign-in with another provider. |
| Do you provide a way for users to request that their data is deleted? | Yes | Settings > Delete Account and Delete Health Data. |
| Delete account URL | Open question 1 (#156) | Play requires it for apps with accounts. |
| Can users request that some data be deleted without deleting the account? | Yes | Delete Health Data; deleting a single activity. |
| Has your app been independently validated against a global security standard? | No | |
| Is your app a "families" app? | No | Members must be 18 or over (**#219**). |

### Data types

Every collected type below is also **not shared**: the Campus Motion API is the developer's own backend, and Infomaniak only hosts it. See open question 3 for swisstopo. None is processed ephemerally. None is used for advertising, marketing, personalisation by third parties, or analytics.

| Category | Data type | Collected | Required or optional | Purposes |
|---|---|---|---|---|
| Personal info | Email address | Yes | Required | App functionality, Account management |
| Personal info | User IDs | Yes (username, numeric user id) | Required | App functionality, Account management |
| Personal info | Name | Yes (contact name in a club proposal) | Optional | App functionality |
| Personal info | Other info | Yes (date of birth) | Optional | App functionality |
| Health and fitness | Health info | Yes (weight, height) | Optional | App functionality |
| Health and fitness | Fitness info | Yes (activities, fitness preferences) | Optional | App functionality |
| Location | Precise location | Yes (GPS routes from imported FIT files; see open question 2) | Optional | App functionality |
| App activity | Other user-generated content | Yes (activity titles, club proposal description) | Optional | App functionality |
| App activity | Other actions | Yes (follows, joined events, followed clubs) | Optional | App functionality |
| Device or other IDs | Device or other IDs | See open question 4 (IP address and app identifier in the security log) | Required | Fraud prevention, security, and compliance |
| Photos and videos | Photos | No, while the app has no photo upload. Change to Yes, Optional, App functionality, if an upload screen is added. | - | - |
| App info and performance | Crash logs, Diagnostics | No | - | - |
| Financial info, Messages, Contacts, Calendar, Audio, Files and docs, Web browsing, App interactions | - | No | - | - |

The FIT file itself is uploaded and discarded after the server extracts the route; the route is what is declared. If Play's help considers the uploaded file under "Files and docs", add it as collected, optional, processed ephemerally.

## App Store: App Privacy

### Tracking

| Question | Answer |
|---|---|
| Do you or your third-party partners use data for tracking? | No. No advertising, analytics or data broker SDK; no data is combined with third-party data. |

### Data collected

All types below are **linked to the user** (they are stored under the account) and **not used for tracking**. Apple's purpose for each is **App Functionality**, plus **Other Purposes** only where noted.

| Apple category | Data type | What it is |
|---|---|---|
| Contact Info | Email Address | Account email; contact email in a club proposal |
| Contact Info | Name | Contact name in a club proposal |
| Health and Fitness | Health | Weight and height, with consent |
| Health and Fitness | Fitness | Activities and fitness preferences |
| Location | Precise Location | GPS routes from imported FIT files (open question 2) |
| Identifiers | User ID | Username and numeric user id |
| User Content | Other User Content | Activity titles, club proposal text |
| Other Data | Other Data Types | Date of birth, with consent; follows, joined events, followed clubs |
| Identifiers or Diagnostics | Device ID or Other Diagnostic Data | Security log entries (open question 4); purpose: App Functionality, for security |

Not collected: Financial Info, Sensitive Info, Contacts, Browsing History, Search History (open question 8), Purchases, Usage Data (no analytics), Diagnostics (no crash reporting), Photos or Videos (no upload screen), Audio Data, Gameplay Content, Customer Support data, Physical Address, Phone Number, Coarse Location.

Date of birth is listed under Other Data because Apple has no birth date type; if reviewers or the form text suggest Health instead, move it.

### Other App Store questions

| Item | Answer |
|---|---|
| Privacy policy URL | Open question 2 in [listing.md](listing.md#open-questions) |
| Account deletion inside the app (guideline 5.1.1(v)) | Settings > Delete Account. It submits a deletion request; see open question 5. |
| Privacy manifest (`PrivacyInfo.xcprivacy`) | Not in `ios/Runner` today. Flutter plugins ship their own; check the warnings App Store Connect gives on the first upload. |

## Checks against RELEASE.md section 6

| RELEASE.md row | Matches the answers above |
|---|---|
| Account data | Yes |
| Health data | Yes. Date of birth is declared separately from health info because the forms classify it differently. |
| Activity data | Yes. FIT routes are declared as precise location. |
| Social data | Yes. The profile photo is not declared as collected because the app cannot upload one (RELEASE.md mentions the photo only as something members see). |
| Device location | Confirmed: the app does not read device location. |
| Analytics and advertising | Yes, none. |
| Third parties | Yes for swisstopo and Strava links. Club logo URLs are missing from RELEASE.md (open question 6). The web-only `gstatic.com` requests do not apply to the store apps. |
| Data in transit | Yes, HTTPS. |
| Deletion | Yes, in-app. The Play web link is still missing (#156). |

## Open questions

1. **Delete account URL for Play (#156, open).** The form cannot be completed without it.
2. **Precise location.** The app never reads the device's location, but imported FIT routes are a record of where the member was. The answers above declare them as precise location to be safe. The owners confirm, or decide that Play's and Apple's definitions (location of the device) exclude them and record why.
3. **swisstopo as sharing.** The optional Satellite view sends the device IP address and the map area to swisstopo. The answers treat this as not sharing user data, because no account, activity or location data is sent and the request is what loading an image needs. The owners confirm.
4. **Security log.** The server records the IP address and the app or browser identifier for 12 months (**#219**, Back_End_App#57). Decide whether this is declared (Play: Device or other IDs, purpose Fraud prevention, security, and compliance; Apple: Other Diagnostic Data or Device ID) or falls outside both forms. Declaring it is the safer choice.
5. **What deletion really does.** Today `DELETE /users/me` only flags the account and `DELETE /health` fails on the backend (PRIVACY_VERIFICATION sections 1 and 2; Back_End_App#41, #42, #47). Answering "users can request deletion" is true, but Play and Apple expect the deletion to happen. Both must be fixed and deployed before submission.
6. **Club logo URLs.** Club logos are fetched from any HTTPS host an admin enters, which sends the device IP address to that host. This is not in RELEASE.md section 6, the privacy policy (#219) or `AGENTS.md` section 8 rule 7. Either serve logos from the Campus Motion API or disclose it, then update these answers.
7. **Health data encryption (#222, #224, both open with the same title).** The answers say only "encrypted in transit". If client-side encryption ships before submission, nothing here changes, but the listing may then mention it. The two issues look like duplicates; one should be closed.
8. **Member search.** The app sends each search text to `/users/search`. The answers say Search History is not collected, which holds only if the backend and its proxy do not keep those texts in their logs. The backend owners confirm, or Search History is declared.
9. **Profile photo.** If a photo upload screen is added before the release, add Photos to both forms, and reporting and blocking become more pressing (#154).
