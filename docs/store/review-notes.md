# Review notes

What to give the Google Play and App Store reviewers (#157): an account they can sign in with and what to test. Release builds have no demo mode ([FUNCTIONAL_OVERVIEW.md](../FUNCTIONAL_OVERVIEW.md) section 4), so the reviewer needs a real account on the production backend.

## Review account

- One dedicated account on `api.campusmotion.ch`, used only for store review, created by a project owner with a username such as `store-review`.
- **The password is never written in this repository, an issue or a pull request.** It is kept in the owners' password manager and typed only into the Play Console (App content > App access) and App Store Connect (App Review Information > Sign-in information).
- Before each submission the owner checks that the account still signs in, has no health data stored, and has two or three sample activities (one recorded, one logged, one run imported from a FIT file, because the heatmap opens on running) so the heatmap and statistics are not empty.
- The account follows one or two other test accounts and one partner club, so the Social tab shows content. Those accounts also belong to the project, never to real members.
- After the review, the owner changes the password. If the review account asks for deletion during the review, the owner recreates it.

## Text for the reviewer

Paste into the notes field of both stores, with the account details in their own fields.

```text
Campus Motion is the sports and health community app for students and staff at EPFL and UNIL in Lausanne, Switzerland.

Sign in with the review account given in the sign-in fields. You can also create a new account from the welcome screen with any email address.

Suggested path:
1. Home: upcoming campus sports events and news.
2. Sport > Activities: record a workout (start, pause, finish, save) or log one. New activities are private; open one to see the Private/Public setting.
3. Profile > My Heatmaps & Statistics: statistics per sport and the heatmap of GPS routes from the sample activities. It opens on running, which has the sample route.
4. Social: search members by username, follow and unfollow, browse partner clubs.
5. Profile > Edit Profile: weight, height and date of birth can only be saved after ticking the consent box.
6. Settings: Export My Data, Delete Health Data, and Delete Account (please do not delete the review account; if you do, contact us and we will recreate it).

Members see each other's username, profile photo, role, join date, followers and following. There are no posts, comments or messages.

The app does not use the device location. GPS routes come only from FIT files the member imports.

Events marked "View on Strava" are published by partner clubs on Strava and open on Strava.

Contact: support@campusmotion.ch
```

Add, once decided:

- How to report or block a member, and which address receives reports ([MODERATION.md](../MODERATION.md) sections 5 and 6, #154).
- Whether objectionable usernames and photos are screened before other members see them (same section).
- That unticking the consent box and saving deletes the health data, once Back_End_App#41 is deployed. Until then the backend cannot delete it and the app shows an error, so Delete Health Data in step 6 depends on the same fix.
- What happens after Delete Account, in the words of the deployed backend (Back_End_App#42, #47).

## What the team tests before submitting

Using the review account on a release build from the store's test track (TestFlight, Play internal testing):

- [ ] Sign in, sign out, sign in again.
- [ ] Every step of the reviewer path above works and shows no error.
- [ ] The welcome screen shows no demo mode button.
- [ ] A FIT import from the review device works (the reviewer is unlikely to have a FIT file, so the sample activity must already exist).
- [ ] The privacy policy opens from Sign-Up and Settings and matches the published URL.
- [ ] The support email address answers.

## Open questions

1. Who owns the review account and the password manager entry?
2. Do the stores need a short video of the FIT import, since reviewers cannot import a file themselves? Only if a reviewer asks.
3. The reporting, filtering and deletion lines above are blocked by #154 and by the backend deletion fixes.
