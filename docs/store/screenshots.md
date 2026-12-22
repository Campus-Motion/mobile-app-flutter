# Screenshots to capture

The list of screens to capture for each store and device size (#157). Taking the screenshots and designing store graphics are out of scope here.

## Rules

- Capture from a release build signed in to the production backend with the review account or another project test account ([review-notes.md](review-notes.md)). Never use demo mode or `MOCK_API` data: the stores require screenshots that show the real app.
- Every member, club and activity visible belongs to the project's test accounts or to a partner club that agreed to be listed. No real member's username or photo.
- No health data in any screenshot except the Edit Profile consent screen, and there only with invented values on a test account.
- English, light mode as shipped, the device clock and status bar clean (full battery, signal, no notifications).
- No text or frames added on top unless they are designed separately; any caption must name only features in [listing.md](listing.md).
- Do not capture the Connected Trail tab: it is a "coming soon" placeholder.

## Device sizes

| Store | Device | Size in pixels (portrait) | Number |
|---|---|---|---|
| Google Play | Phone | Any 16:9 or 9:16 between 320 and 3,840 px a side; 1080 x 1920 or larger recommended | 4 to 8 (2 minimum) |
| App Store | iPhone 6.9 inch | 1320 x 2868 (or 1290 x 2796) | 3 to 10 |
| App Store | iPhone 6.5 inch | 1284 x 2778 (or 1242 x 2688) | 3 to 10, only if App Store Connect still asks for it when 6.9 inch is provided |
| App Store | iPad 13 inch | 2064 x 2752 (or 2048 x 2732) | 3 to 10 |

The iOS project targets iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"` in `ios/Runner.xcodeproj/project.pbxproj`), so App Store Connect requires iPad screenshots. Every screen sits in a 450 px wide `MasterContainer`, so on iPad the app shows a centred column. See open question 1.

Check the sizes in Play Console and App Store Connect on the day of capture; both change.

## Screens, in order

The same list for every device size. The first three are the ones most people see.

| # | Screen | How to reach it | What must be visible |
|---|---|---|---|
| 1 | Home | Sign in | Events carousel with upcoming events and the news list |
| 2 | Record a workout | Sport > Activities > record | Sport selected, timer running, pause control |
| 3 | My Heatmaps & Statistics | Profile > My Heatmaps & Statistics | Per-sport statistics and a route heatmap from the test account's imported runs (the screen opens on running) |
| 4 | Events feed | Social > Feed | Events grouped by day, a partner club event with its logo |
| 5 | Event details | Tap an upcoming event that is not relayed from Strava and that the test account has not joined | Title, date, place, Join button |
| 6 | Activities list | Sport > Activities | Several activities with the private (lock) marker |
| 7 | Activity details | Tap an activity | Route map and the Private/Public setting |
| 8 | Find people | Social > Find people | Search results of test accounts with a Follow button |
| 9 | Edit Profile, health consent | Profile > Edit Profile | The consent checkbox and its explanation |
| 10 | Settings | Profile > Settings | Export My Data, Delete Health Data, Delete Account |

Google Play takes the first eight. The App Store takes all ten.

## Google Play graphics (designed separately)

- App icon: 512 x 512 PNG, from the Campus Motion icon in `mobile_app/assets/images/`.
- Feature graphic: 1024 x 500, required.

## Open questions

1. **iPad.** Keep iPad support and capture iPad screenshots of the centred 450 px layout, or set the iOS target to iPhone only before the first upload (it cannot be removed later for the same app without a new app record)?
2. **Test content.** Who creates the test accounts, activities and the partner club content shown in the screenshots, and which partner club agrees to appear?
