# Content rating, target audience and age rating

The answers for the Google Play content rating questionnaire (IARC), the Play target audience section, and the App Store age rating (#157). The forms change wording from time to time: match each answer to the closest question on the day and record any difference here.

## What the answers rest on

- The app has no violence, sexual content, profanity, drugs, alcohol, tobacco, gambling, horror or crude humour, and no in-app purchases or advertising (`pubspec.yaml` has no billing or ad package).
- Members see each other's username, profile photo, role, join date, followers and following ([MODERATION.md](../MODERATION.md) section 1). There are no posts, comments, messages or chat. Club proposals are read only by admins.
- The app does not read the device location and does not show where a member currently is. Public activities and their routes are not shown to other members by any screen today. A past event can show the route its organizer imported to members who open the event.
- Links to Strava open outside the app. The app has no web browser and no free web access.
- The Terms of Service (`TermsDialog`) say that Campus Motion gives no medical advice.
- Minimum age 18, from the privacy policy in PR #219 (open).

## Google Play content rating (IARC)

| Section | Answer |
|---|---|
| Email address for the rating certificate | `support@campusmotion.ch` |
| App category | All other app types (not a game). If the form offers "Social networking, forums, blogs and UGC sharing" against "Utility, productivity, communication or other", choose the latter: social features are secondary. |
| Violence | No |
| Fear or horror | No |
| Sexuality or nudity | No |
| Language (profanity, crude humour) | No |
| Controlled substances (drugs, alcohol, tobacco) | No |
| Gambling, simulated gambling | No |
| Users can interact or exchange content | Yes. Members find and follow each other and see usernames and profile photos. No messaging or chat. |
| Shares the user's current location with other users | No |
| Allows purchase of digital goods | No |
| Unrestricted internet access (browser, search engine) | No |
| Is a news app or educational product | No |
| Contains or promotes hateful content | No |

Expected result: the lowest rating in each region, with the interactive element "Users Interact". Record the certificate ID and the ratings here after submitting.

## Google Play target audience and content

| Question | Answer |
|---|---|
| Target age groups | 18 and over only (**#219**) |
| Could the app unintentionally appeal to children? | No |
| Contains ads | No |
| Government app | No |
| Financial features | No |
| Health app declaration | Yes, if the form asks: fitness tracking and optional body metrics. Not a medical device, no diagnosis or treatment. |
| News app | No |
| Data safety | See [privacy-answers.md](privacy-answers.md) |
| App access | All functions need an account; give the review account in [review-notes.md](review-notes.md) |

## App Store age rating

| Question | Answer |
|---|---|
| Cartoon or fantasy violence | None |
| Realistic violence | None |
| Prolonged graphic or sadistic violence | None |
| Profanity or crude humour | None |
| Mature or suggestive themes | None |
| Horror or fear themes | None |
| Medical or treatment information | None (the app gives no medical advice) |
| Alcohol, tobacco or drug use or references | None |
| Simulated gambling | None |
| Sexual content or nudity | None |
| Graphic sexual content and nudity | None |
| Contests | None |
| Health or wellness topics (if asked) | Yes: fitness tracking and optional weight and height |
| Unrestricted web access | No |
| User-generated content | Yes (usernames and profile photos visible to other members) |
| Messaging and chat | No |
| Advertising | No |
| Parental controls | No |
| Age assurance | No. The app does not check age; the minimum age is stated in the privacy policy (**#219**). |
| Gambling | No |
| Made for Kids | No |

App Store Connect computes the rating from these answers. Record it here after submitting.

## Open questions

1. **Minimum age.** The privacy policy in PR #219 sets 18. The Terms of Service (`TermsDialog`) say nothing about age. If 18 stays, decide whether to raise the App Store rating to 18+ with Apple's age rating override, so the store and the policy agree. Play's target audience is already 18 and over.
2. **Reporting and blocking (#154, open).** Answering "users can interact" and "user-generated content: yes" is the honest answer, and it makes reviewers look for a way to report and block members. [MODERATION.md](../MODERATION.md) section 5 is still undecided; the decision must be made before submission.
3. **Public activities.** If a screen showing other members' public activities and routes is added (for example #58), "shares location with other users" may become Yes. Re-answer both questionnaires then.
