# Reporting and blocking members (store review)

Answers to the questions of issue #154: do the App Store and Google Play require reporting and blocking for what Campus Motion shows of other members, and what is the smallest compliant set. Checked against the store pages on 2026-12-09. Read the pages again before the submission: both can change.

Status: **research done, owner decision pending** (section 5).

## 1. What members can see of each other today

| Feature | Where | What another member sees |
|---|---|---|
| Member search | `lib/screens/app/social/index.dart` | Username and profile photo of any member matching 2 or more letters. |
| Followers and following lists | same screen | Username and profile photo. |
| Member profile | `lib/screens/app/social/user_profile.dart` | Username, profile photo, role, join date, a follow button. |
| Profile photo upload | `UserService` (`/users/me/photo`) | A photo the member chose, shown to every other member who finds them. |
| Activities | `Activity.isPublic`, default `false` | Nothing today: no screen lists another member's activities. #58 (share a profile link) and later features may change this. |

There is no free text written by a member and shown to others: no posts, comments, messages or bio. Events and news are posted by moderators and admins, and relayed organization events come from partner organizations, not from members.

So the user-generated content today is the **username** and the **profile photo**, both visible to every signed-in member, plus the **social graph** (who follows whom).

## 2. Apple App Store

Source: [App Store Review Guidelines, 1.2 User-Generated Content](https://developer.apple.com/app-store/review/guidelines/).

Apple's rule applies to "apps that enable users to create, generate, upload, share, or otherwise contribute content", and names social media and user-generated content platforms as examples. It does not define user-generated content more precisely. Such apps "must include":

1. A method for filtering objectionable material from being posted to the app.
2. A mechanism to report offensive content, with timely responses to concerns.
3. The ability to block abusive users from the service.
4. Published contact information so users can easily reach the developer.

The guideline gives no response time. Apple also asks the developer to remove violating content.

Account deletion is a separate rule (5.1.1(v)): an app that supports account creation must offer deletion inside the app. Campus Motion already does (Settings, Delete Account).

Applicability to Campus Motion (our reading, not Apple's statement): members upload a photo and choose a username that other members see, and they can find and follow each other. That is "contribute content" visible to others in a social setting, so a reviewer can reasonably apply 1.2. The risk is moderate: the content is limited to images and short names, but an offensive photo or username is possible and today there is no way to report it.

## 3. Google Play

Source: [User Generated Content policy](https://support.google.com/googleplay/android-developer/answer/9876937) (a summary page; Google says the full policy prevails).

Google defines user-generated content as "content that users contribute to an app, and which is visible to or accessible by at least a subset of the app's users". Its requirements:

- Users accept terms of use or a user policy before they can create or upload such content (this is #115).
- The terms define and prohibit objectionable content and behaviour.
- Moderation is "robust, effective, and ongoing" and includes "an in-app system for reporting and blocking objectionable UGC and users".
- Apps with publicly accessible UGC must offer in-app reporting of users and content, and blocking of users.
- Apps limited to a registered or verified group of users (for example one school) must at least offer in-app reporting of content and users.
- Features for 1:1 interaction (messages, tagging, mentions) must offer in-app blocking. Campus Motion has none today.

The page does not name usernames, profile photos or follower lists. A profile photo is content a user contributes that other users can see, so it falls under the definition as written. Google gives no response time, but lists apps that "continually fail to address user complaints" as violations.

Account deletion (a separate Google rule): an in-app deletion path and a **web link** where people can request deletion without reinstalling the app, entered in the Data safety form. That link is #156.

## 4. Answers to the four questions

1. **App Store, today and soon.** Probably yes. The guideline has no exact scope, but member photos, usernames and search make Campus Motion a social app in the sense of 1.2. #58 (shared profiles) makes it stronger. A reviewer who tests the social tab and finds no report or block is likely to ask for it.
2. **Google Play.** Yes by its definition, because profile photos are visible to other users. Because the user base is a registered group, in-app **reporting** is the floor; **blocking** is required once the app has public UGC or 1:1 interaction, and is expected for a member directory.
3. **Smallest compliant set** (proposed, for the owners to confirm):
   - Report a member from their profile, with a reason (offensive photo, offensive username, impersonation, other) and an optional note.
   - Block a member from their profile. Blocked members are hidden from search, follower and following lists, and cannot follow the blocker. Unblock from Settings.
   - A published contact for urgent reports: a monitored email address shown in Settings and in the store listing. The published address is `support@campusmotion.ch`; `privacy@campusmotion.ch` does not exist (owners, 2026-12-15).
   - A written promise on handling time, for example reports reviewed within one working day and offending content removed or the member suspended. The number is the owners' choice; the stores ask only for "timely".
   - Terms of Service that prohibit objectionable content, accepted at sign-up (#115).
   - Filtering, which Apple words as filtering objectionable material "from being posted". Reporting and admin removal happen after a photo or username is visible, so on their own they do not meet that wording literally. Two options, for the owners to choose in section 5:
     - **Pre-publication filter (closest to the wording):** the backend rejects usernames that match a blocklist of objectionable terms when an account is created or renamed, and screens an uploaded profile photo (an automated image-moderation service, or manual approval before it is shown to others). An external moderation service would be a new data recipient and must be added to the privacy policy (#171) and the store privacy declarations first.
     - **Post-publication removal only:** a minimal profile has no free text and no public photo feed, so the exposure is small, and report-and-remove is argued to be the practical filter. This is a reading of "timely responses" that Apple has not confirmed, so the owners must accept the risk of a rejection, and the review notes must say so plainly.
4. **Backend endpoints needed** (proposal, to agree with the backend team):
   - `POST /users/{id}/report` with `{ "reason": string, "note": string? }`.
   - `POST /users/{id}/block` and `DELETE /users/{id}/block`.
   - `GET /users/me/blocks`, so Settings can list and unblock.
   - Search, followers, following and `GET /users/{id}` exclude blocked members in both directions.
   - If the pre-publication filter is chosen: a username blocklist check on registration and rename, and a photo screening or approval step on `PUT /users/me/photo`, with a rejection response the app can show.
   - An admin way to see reports and remove a photo or suspend a member (today `moderator` and `admin` roles exist, but the app and API have no moderation tools; #14).

   Whether the backend team agrees to build this before the release is not known and must be asked.

## 5. Decision

To fill in by the project owners:

- [ ] Build the minimum set above before the first submission.
- [ ] Do not build it; instead submit and handle a rejection. If chosen, state the reason here and keep the review notes ready.
- Filtering choice: pre-publication filter, or post-publication removal only with the risk accepted: _________
- Response time promised to users: _________
- Contact address published for reports: _________
- Decided by and on: _________

Follow-up issues, once decided: one `feat(social)` issue for the app (report, block, hidden members, Settings list) and one backend issue for the endpoints. Link both from #133.

## 6. Review notes to give the stores

Whatever the decision, the review notes (RELEASE.md, section 4) should say that members only share a username and a photo, that there are no posts or messages, how to report or block a member (if built), which address receives reports, and which filtering choice from section 5 was made, including whether objectionable usernames and photos are screened before other members see them.
