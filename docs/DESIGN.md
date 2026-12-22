---
name: Campus Motion
description: Campus sport sessions for EPFL and UNIL students, in the brand's own terracotta.
colors:
  primary: "#DE7356"
  primary-light: "#FBECE8"
  primary-dark: "#B54A2E"
  background: "#FFFFFF"
  card-background: "#FFFFFF"
  surface-light: "#F8F9FA"
  surface-warm: "#F6F2EF"
  divider: "#EEEEEE"
  text-primary: "#1E1E1E"
  text-secondary: "#6B6B6B"
  text-muted: "#6B6B6B"
  success: "#4CAF50"
  success-dark: "#2E7D32"
  warning: "#FFA000"
  error: "#D32F2F"
  info: "#1E88E5"
typography:
  field-figure:
    fontFamily: "Archivo"
    fontSize: "46px"
    fontWeight: 900
    lineHeight: 1
    fontFeature: "\"tnum\""
    fontVariation: "\"wdth\" 110"
  field-title:
    fontFamily: "Archivo"
    fontSize: "30px"
    fontWeight: 800
    lineHeight: 1.1
    fontFeature: "\"tnum\""
    fontVariation: "\"wdth\" 110"
  section-header:
    fontFamily: "Archivo"
    fontSize: "24px"
    fontWeight: 800
    lineHeight: 1.1
    fontFeature: "\"tnum\""
    fontVariation: "\"wdth\" 110"
  card-title-display:
    fontFamily: "Archivo"
    fontSize: "20px"
    fontWeight: 800
    lineHeight: 1.2
    fontFeature: "\"tnum\""
    fontVariation: "\"wdth\" 110"
  card-title:
    fontFamily: "Archivo"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.25
  body:
    fontFamily: "Archivo"
    fontSize: "14px"
    fontWeight: 400
  label:
    fontFamily: "Archivo"
    fontSize: "12px"
    fontWeight: 400
rounded:
  chip: "8px"
  button: "14px"
  tile: "14px"
  pill: "16px"
  card: "20px"
  action-pill: "24px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  screen: "24px"
  section: "32px"
components:
  tab-field:
    backgroundColor: "{colors.primary-dark}"
    textColor: "{colors.background}"
    typography: "{typography.field-title}"
    padding: "20px 24px 24px"
  card:
    backgroundColor: "{colors.card-background}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.card}"
    padding: "16px"
  button-primary:
    backgroundColor: "{colors.primary-dark}"
    textColor: "{colors.background}"
    rounded: "{rounded.button}"
    height: "48px"
  joined-pill:
    backgroundColor: "{colors.success-dark}"
    textColor: "{colors.background}"
    rounded: "{rounded.action-pill}"
    height: "48px"
    padding: "0 16px"
  bottom-bar-active-pill:
    backgroundColor: "{colors.primary-light}"
    textColor: "{colors.primary-dark}"
    rounded: "{rounded.pill}"
    width: "64px"
    height: "32px"
  event-date-tile:
    backgroundColor: "{colors.primary-dark}"
    textColor: "{colors.background}"
    rounded: "{rounded.tile}"
    width: "56px"
  event-date-tile-relayed:
    backgroundColor: "{colors.primary-light}"
    textColor: "{colors.primary-dark}"
    rounded: "{rounded.tile}"
    width: "56px"
---

# Design

How Campus Motion looks and why, for anyone adding a screen.

This is a reference for the pieces that exist and the decisions behind them. The rules a UI change has to satisfy are in [`.claude/skills/campus-motion-ui-quality/SKILL.md`](../.claude/skills/campus-motion-ui-quality/SKILL.md), written for agents but binding for everyone. Read that before writing a widget; read this to find what already exists and which token to use. [ARCHITECTURE.md](ARCHITECTURE.md) covers where files go. The machine-readable tokens are in the frontmatter above.

## The direction

**Terracotta, committed.** Each of the four tabs (Home, Sport, Social, Profile) opens on a solid deep terracotta field (`primaryDark`) with white type and the logo's oval track lines faint in its top right corner. Below the field, a warm off-white ground (`surfaceWarm`) carries white cards with one soft warm shadow. The brand colour owns the top of the screen instead of being a small accent on grey.

Titles and figures are set in Archivo italic, heavy and slightly wide, which echoes the slanted logo. Numbers are tabular and large: the week on Home is three big figures on the field, not a row of small stats.

Colour still has to mean something below the field: terracotta says "interactive or important", status colours say success, warning or error, and activity colours identify a sport. Hierarchy comes from type size, weight and spacing, not from stacking boxes. A screen is a field, then sections; a section is a title, then cards. If you need a card inside a card, reconsider the layout.

The app is a phone app on every platform. `MasterContainer` keeps every screen in a centred column of at most 450 px.

**The Field Owns The Top Rule.** Tab screens start with `TabField`; pushed screens (Settings, Admin, Club, details) keep `ScreenHeader` on white. Do not put a terracotta field on a pushed screen, and do not give a tab screen a white header.

## Colour tokens

Every colour comes from `AppColors` (`mobile_app/lib/constants/colors.dart`). Writing `Color(0xFF...)` or `Colors.*` in a screen or widget is a bug, even if the value matches a token. If you need a colour that does not exist, add a token there first and explain why in the PR.

| Group | Tokens | Use for |
|---|---|---|
| Brand | `primary` (#DE7356), `primaryLight` (#FBECE8), `primaryDark` (#B54A2E) | `primaryDark` is the tab field ground (white text on it is 5.3:1), primary buttons with white text, outline buttons, active tab icon and label, links, day headers in the events feed and the time on event tiles (4.7:1 or better on white, `primaryLight` and `surfaceWarm`). `primary` for weekly bars, brand icons and illustrations, never for text. `primaryLight` for tints: the active tab pill, relayed `EventDateTile`, empty-day bar stubs. |
| Surfaces | `background`, `cardBackground`, `surfaceLight`, `surfaceWarm` (#F6F2EF), `divider` | `surfaceWarm` is the ground under the field on the four tab screens (`MasterContainer(backgroundColor: AppColors.surfaceWarm)`); cards on it stay white. `textPrimary` on it is 15:1, `primaryDark` 4.7:1 and `textSecondary` 4.8:1. `surfaceLight` for subtle panels and input fills, `divider` for separators and the bottom bar's top hairline. |
| Text | `textPrimary`, `textSecondary`, `textMuted` (#6B6B6B) | Body and titles, supporting text, hints and timestamps (at least 4.5:1 on white and on `surfaceWarm`). |
| Status | `success`, `successDark` (#2E7D32), `warning`, `error` (#D32F2F), `info` | Feedback only. `successDark` is for success that carries text: the solid "You are in" pill on the Home next-event card (white text 5.1:1) and success text on white or on a 14% `success` tint. `error` reaches 4.5:1 with white text for danger buttons. Never decoration. |
| Activities | `activityRun`, `activityWalk`, `activityCycle`, `activityHike`, `activitySwim`, `activityDefault` | Sport icons, `EventSportTile` tints (14% of the sport colour) and the sport art on the next-event card. Canonical order, short labels (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`), icons and colours come from `ActivityType` (`lib/models/activity_type.dart` and `lib/constants/activity_types.dart`), or `ActivityCard.getActivityColor` / `getActivityIcon`, never a new switch. |
| Shadow | `shadow` | The one card shadow: warm brown #5A2819 at 9%, so cards lift off `surfaceWarm`. |

Text, icons and lines on the terracotta field and on `successDark` use `onPrimary` (white; `TabField.tabBarLabelColor` and `tabBarIndicatorColor` expose it for tab bars), and `transparent` replaces `Colors.transparent`. Many screens still contain `Colors.*` literals from before the token system. When you touch a screen, migrate the colours in the part you change; do not add new ones.

## Spacing, radius, elevation

- **Spacing scale:** 4, 8, 12, 16, 20, 24, 32. Screen side padding is 24 (the `MasterContainer` default; the field uses it too). Space between cards is 16; between Home sections 32.
- **Radius:** cards 20, buttons, date tiles and badges 14, the active tab pill 16, the "You are in" pill 24 (fully round at 48 high), chips and small tags 8. `EventSportTile` rounds at 30% of its size.
- **Elevation:** one soft warm shadow (`AppColors.shadow`, blur 15, offset 0 5 on `AppCard`; blur 12 on the time badge of the next-event art). The field and the bottom bar are flat; the bar has a `divider` top hairline instead of a shadow. No stacked or coloured shadows.
- **Overlap:** on Home the next-event card straddles the field's lower edge; the field colour continues 56 px behind it. Only the next-event card does this.

## Typography

The font is **Archivo**, a variable font bundled in `mobile_app/assets/fonts/` (`Archivo.ttf`, `Archivo-Italic.ttf`) under the SIL Open Font License (`Archivo-OFL.txt`, keep it with the files). `ThemeData(fontFamily: AppType.family)` in `main.dart` makes it the default for all text.

Display type comes from `AppType.display(size, {color, weight, height})` in `mobile_app/lib/constants/typography.dart`: italic, weight 800 by default, width axis 110 and tabular figures. It drives the variable axes explicitly, so always use it instead of building an italic `TextStyle` by hand. Everything else is upright Archivo through a plain `TextStyle`.

| Role | Style | Where |
|---|---|---|
| Field figure | `AppType.display(46, weight: w900, height: 1.0)`, white | The three week figures on the Home field. |
| Field title | `AppType.display(30)`, white | `TabField.title` ("This week on campus", "Activity Hub"). |
| Section header (`SectionHeader`) | `AppType.display(24)` | "More events", "Latest news". |
| Card display title | `AppType.display(20 to 22)` | Next-event title (22), `NewsCard` title (20), "This week" on `WeeklySummaryCard` (20), time badge (20). |
| Tile figures | `AppType.display(18 to 24, weight: w900)`, `primaryDark` or white | Start time on the compact `EventPreviewCard` (18), day number on `EventDateTile` (24). |
| Feed day header | `AppType.display(15)`, `primaryDark` | Day groups in the events feed, followed by a `divider` hairline. |
| Card title | 14 to 16, bold or semibold | Compact event title (14 bold), feed event title (16 semibold). |
| Body | 14 to 15, regular or medium | Field figure labels (14 semibold, white), event details (15). |
| Caption, label, timestamp | 11 to 12, `textSecondary` or `textMuted` | "Tomorrow · N going", bar day labels, tab labels. |

**The Display Is Italic Rule.** Display sizes (15 and up) for titles and figures are `AppType.display`; body and labels stay upright. Do not mix in another family; `SpaceMono` in `pubspec.yaml` is a leftover, not a role.

## Shared widgets

Check this list before building anything. Reuse first, compose second, create a new widget in `lib/widgets/` only when nothing fits, and add it to this table in the same PR.

| Widget | File | Use it for |
|---|---|---|
| `MasterContainer` | `master_container.dart` | The root of every screen: 450 px column, safe area, scrolling, pull-to-refresh (`onRefresh`), bottom bar and FAB slots. Tab screens pass `useSafeArea: false` (the field draws behind the status bar) and `backgroundColor: AppColors.surfaceWarm`. |
| `TabField` | `tab_field.dart` | The terracotta header of the four tab screens: `primaryDark` ground with `TrackLanesPainter`, light status bar icons, then optional `leading` (logo or actions row), `title` in `AppType.display(30)` white, `child` (figures or subtitle) and `bottom` (usually a `TabBar` using `TabField.tabBarLabelColor` / `tabBarIndicatorColor`, flush with the lower edge). Side padding 24. |
| `TrackLanesPainter` | `tab_field.dart` | Four concentric ovals from the logo's track, white at 14%, stroke 2.5, centred near the top right, over an optional `ground` fill. Used by `TabField` and the next-event sport art; reuse it for brand texture instead of drawing new decoration. |
| `CampusMotionBottomBar` | `bottom_bar.dart` | The four main tabs (0 Home, 1 Sport, 2 Social, 3 Profile). White bar with a `divider` top hairline, no shadow. The active tab sits in a 64x32 `primaryLight` pill (radius 16, animated 250 ms) with a filled `CampusIcon` and bold label in `primaryDark`; inactive tabs are outline icons and regular labels in `textMuted`. Each tab is one 72x48 minimum target read once by screen readers (`selected` state). |
| `CampusIcon` | `campus_icon.dart` | The custom painted tab icons (`CampusIconType.home`, `sport`, `social`, `profile`) on a 24 unit grid with 2 unit round strokes, 26 px by default. Outline at rest; `active: true` fills the shapes and cuts the details (door, face) out in `knockoutColor`, which must match the background behind it. Only the bottom bar uses them; elsewhere use Material `Icons`. |
| `SectionHeader` | `section_header.dart` | An `AppType.display(24)` title that opens a section ("More events"), with an optional `trailing` action widget. |
| `AppCard` | `app_card.dart` | Any card: 20 radius, warm shadow, padding, optional `onTap`. |
| `AppButton` | `app_button.dart` | Every button. Variants `primary`, `secondary`, `outline`, `danger`; `isLoading` shows a spinner and blocks taps; optional `icon`. |
| `StatItem` | `stat_item.dart` | A figure with unit and label ("12.4 km, Distance"). |
| `ActivityCard` | `activity_card.dart` | One logged activity: sport icon and colour, title, date, duration, public or private badge. Delegates sport icon and colour lookup to `ActivityType`. |
| `ActivitiesTab` | `activities_tab.dart` | Personal activities tab body for the Activity Hub: start workout button, offline sync banner, `WeeklySummaryCard`, search/sort/type filter bar, and paginated `ActivityCard` list with delete confirmation. |
| `ActivityEventsTab` | `activity_events_tab.dart` | Events tab body for the Activity Hub: upcoming joined events carousel (`EventPreviewCard`), `Find events` button, past joined events list, and loading/empty/error states. |
| `ConnectedTrailTab` | `connected_trail_tab.dart` | Placeholder tab body (`EmptyState`) for the upcoming Connected Trail feature in the Activity Hub. |
| `EventPreviewCard` | `event_preview_card.dart` | An upcoming-event preview. Default: the compact 140 px tile for horizontal carousels, 12 padding: `EventSportTile` with the start time (`AppType.display(18, w900)`, `primaryDark`) on one line, the title (14 bold, one or two lines as text scale allows), then the countdown (`Today`, `Tomorrow`, `In N days` within 7 days, else `EEE d MMM`) and "N going" (left out for events relayed from Strava, whose sign-ups happen there) on one line; the start time scales down rather than clip, so the title keeps a full line at 2x text. `fullWidth: true`: the feed card with `EventDateTile`, organization logo and name, pin icon for pinned events, time, location and `SourceBadge` for relayed events, then an optional `footer` (admin moderation actions). |
| `EventSportTile` | `event_sport_tile.dart` | Rounded square (32 px default, radius 30% of size) tinted with the sport colour at 14%, holding the sport icon in that colour; calendar icon on terracotta when the event has no sport. |
| `EventDateTile` | `event_date_tile.dart` | 56 px wide date block of a feed event: day number in `AppType.display(24, w900)` over the short weekday (11, w700, uppercase), scaled down to fit at large text sizes. Solid `primaryDark` with white text for Campus Motion events, `primaryLight` with `primaryDark` text for events relayed from Strava. |
| `HomeField` | `home_field.dart` | The Home `TabField`: white logo, "This week on campus" and three count-up figures (events, sign-ups, km of routes) from `HomeWeekFigures`, which marks capped totals with "+". With `figures: null` (loading or failed) it keeps their height and shows nothing, never zeroes. `HomeField.overlap` is how far the field colour runs behind the next-event card. |
| `NextEventCard` | `next_event_card.dart` | The soonest event, large: sport art with `TrackLanesPainter` and a "N to start" badge, title in display type, details, "N going" (or the club for relayed events), then `Join` (`AppButton`, loading while `joined` is null), the solid `successDark` "You are in" pill, or `View event` for relayed events. Presentation only: the screen passes `joined`, `joining`, `onJoin` and `onOpen`. The action wraps under the count and the buttons grow with the text size. |
| `Rise` | `rise.dart` | Entrance motion: lifts its child 18 px into place, later `order`s 90 ms later; position only, never opacity. Still when the user reduced motion. |
| `SourceBadge` | `source_badge.dart` | Small "via Strava" chip shown on relayed partner club events and clubs. |
| `NewsCard` | `news_card.dart` | One news item with optional cover photo, date, title in `AppType.display(20)`, body, and optional line truncation with a `Read more` cue. 16 below each card. |
| `NewsArticleSheet` | `news_article_sheet.dart` | Scrollable modal bottom-sheet view of a full news item with optional cover photo, date, title, complete body and a close button. |
| `LegalDocumentDialog` | `legal_document_dialog.dart` | Shared modal dialog for legal documents (`title`, optional `version`, scrollable `LegalDocumentSection` list, close and dismiss actions). |
| `PrivacyPolicyDialog` | `privacy_policy_dialog.dart` | The privacy policy built on `LegalDocumentDialog`, opened with `PrivacyPolicyDialog.show(context)`. |
| `TermsDialog` | `terms_dialog.dart` | The Terms of Service built on `LegalDocumentDialog` with its version constant (`TermsDialog.version`), opened with `TermsDialog.show(context)`. |
| `ThemedText` | `themed_text.dart` | Text bound to the app text theme. |
| `HeatmapView` | `heatmap_view.dart` | Personal raster with pinch zoom, geographic bounds and no external map provider. |
| `LoadingState` | `loading_state.dart` | Centred brand-coloured spinner with optional fixed `height`. |
| `ErrorState` | `error_state.dart` | Error icon, message and optional `onRetry` `AppButton`. |
| `EmptyState` | `empty_state.dart` | Icon, title and optional subtitle when a section or list has no items. |
| `RouteMap` | `route_map.dart` | Route preview for activities and discipline heatmaps using Campus Motion's self-hosted Dark (default) and Standard OpenStreetMap tiles (`--dart-define=TILES_BASE_URL`, defaulting to `https://tiles.campusmotion.ch`, Switzerland and Alps coverage) and optional swisstopo Satellite (`wmts.geo.admin.ch`, Switzerland coverage), with polyline tracks, raster heatmaps, a planned route (`plannedPath`) drawn in one `AppColors.primary` line without the pace scale, an out-of-coverage notice pill, and a tappable OpenStreetMap / swisstopo attribution dialog. |
| `SportTypeSelector` | `sport_type_selector.dart` | Horizontal selectable sport pills driven by `ActivityType.values` (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`) using each type's icon and colour. |
| `WorkoutMetricsPanel` | `workout_metrics_panel.dart` | Live workout telemetry card showing status badge (`Ready`, `Recording`, `Paused`), elapsed time, distance, average pace and optional target loop progress. |
| `WorkoutControlBar` | `workout_control_bar.dart` | Workout recording controls (`Start activity`, `Pause`, `Resume`, `Finish`, `Discard`) built with `AppButton` variants. |
| `LoopRouteCard` | `loop_route_card.dart` | Pre-workout card toggling between `Free workout` and `Route selection`, with a target distance slider (`1.0` to `30.0` km), a message above `12` km and a slot for the route suggestions. Shown for running and walking only. |
| `PlannedRouteOptions` | `planned_route_options.dart` | Sits inside `LoopRouteCard` for running and walking: difficulty chips (`Easy`, `Moderate`, `Hard`), a `Find routes` action and the planner's suggested loops as a tappable list; picking one shows only that route, its path on a `RouteMap` and a `Choose another route` action. In route selection, `Start activity` stays disabled until a route is picked, and the picked route's map stays above the timer while recording or paused. |
| `DisciplineStatsCard` | `discipline_stats_card.dart` | Per-discipline summary split into two cards with external headings: `Total` (activity count, total distance, total time in `min`, optional total elevation gain/loss) and `Best` (longest distance, longest duration in `min`, optional `Best elevation` with an info popup explaining absolute elevation `D+ + |D-|` — elevation hidden for swimming), count-only mode for `Other`, and a GPS `.fit` coverage note when some activities lack GPS tracks. |
| `PersonalMilestonesCard` | `personal_milestones_card.dart` | Profile summary card displaying cross-sport highlights computed locally from logged activities: `Number of activities` and `Week Streak` (consecutive active ISO weeks). Hidden when there are no activities. |
| `WeeklySummaryCard` | `weekly_summary_card.dart` | Current-week (Monday 00:00 local time through now) summary on an `AppCard`: "This week" in `AppType.display(20)`, three `StatItem` figures in `primaryDark` (sessions, distance in `km`, active time) split by `divider` rules, then Mon to Sun minute bars (44 px peak, radius 6). Days with data are `primary`, today with data `primaryDark`, empty days a 4 px `primaryLight` stub; today's label is bold `primaryDark`. Each bar reads as "Mon: N min". |
| `ActivityTypeFilterBar` | `activity_type_filter_bar.dart` | Horizontal bar of harmonized activity-type filter chips driven by `ActivityType.values` (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`) supporting single-select or multi-select filtering. |
| `ActivityTypeFilterDropdown` | `activity_type_filter_dropdown.dart` | Discreet dropdown button opening a vertical multi-select column of `ActivityType.values` (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`) for filtering the Activity Hub list. |
| `ScreenHeader` | `screen_header.dart` | Back button and centred title at the top of a pushed screen (Settings, Admin, Club). |
| `LabeledTextField` | `labeled_text_field.dart` | Outlined form field with a floating label, optional suffix icon, character counter and validator. |
| `LogActivitySheet` | `log_activity_sheet.dart` | Modal bottom-sheet form for manual activity logging and `.FIT` file or folder imports, defaulting visibility to private (`isPublic = false`). |
| `SearchField` | `search_field.dart` | Filled search input with a search icon, optional clear button, and focus/submit callbacks (Find people, Clubs, Activity Hub). |
| `UserSearchField` | `user_search_field.dart` | Username search over a `SearchField`: waits for a 300 ms pause and 2 letters, then shows loading, an error with retry, "No members match" or one `resultBuilder` row per user. The search itself is passed in (`onSearch`). Fills the remaining height (Find people) or, with `shrinkWrap: true`, sits inside a scrolling screen (club community managers). |
| `FollowButton` | `follow_button.dart` | Compact Follow / Following toggle for members and clubs; the "following" label is configurable ("Unfollow" for members), and `isPending` shows a spinner and ignores taps. |
| `OrganizationAvatar` | `organization_avatar.dart` | A club's logo, or its initials on the brand tint when it has none. |
| `OrganizationCard` | `organization_card.dart` | One partner club in a list: `OrganizationAvatar` (logo or initials), name, sports from `ActivityType`, follower count, `SourceBadge`, optional `FollowButton`, and optional `badge` and `footer` slots. |
| `StatusBadge` | `status_badge.dart` | Small icon-and-label chip for an admin state (11 w600, radius 8): `surfaceLight` with `textPrimary`, or `primaryLight` with `primaryDark` when `highlighted` (club `Active` / `Paused`, event `Hidden` / `Pinned`). |
| `FilterChoiceChip` | `filter_choice_chip.dart` | One option of a single-choice list filter in the admin screens: solid `primaryDark` with white bold text when selected, `surfaceLight` with a `divider` border otherwise. |
| `ProposalCard` | `proposal_card.dart` | One submitted club proposal in the admin review list: club name, icon-and-label status badge (`Pending`, `Approved`, `Rejected`), contact name, submission date and description or rejection preview. |
| `ActivitySortDropdown` | `activity_sort_dropdown.dart` | Discreet dropdown button opening a menu of `ActivitySortOption` values (`Newest`, `Longest distance`, `Longest duration`) for ordering the Activity Hub list, with a minimum 48x48 tap target. |
| `PasswordField` | `password_field.dart` | Filled password input with lock prefix icon, error border styling, and an accessible show/hide visibility toggle. |

The Home screen composes `HomeField`, `NextEventCard`, `Rise` and the compact `EventPreviewCard` slider. It owns the next event's join state, so a join reloads the events and both "N going" and the week's sign-ups include the user; while events reload, the last ones stay on screen.

### Building from a Figma screenshot

1. Name every visual element on the mockup and map it to a widget above.
2. Anything left over that appears more than once, or is more than a few lines of layout, becomes a new widget in `lib/widgets/`.
3. The screen file only composes those widgets inside `MasterContainer` and binds data to them.
4. Map every colour on the mockup to the closest `AppColors` token. If none is close, ask before adding a token.

## Motion

Motion is short, one-off and decorative only; nothing depends on it.

- **Count-up:** the Home field figures count from 0 to their value when they first appear, then animate to new values on reload, 900 ms, ease out cubic. Assistive technology reads the final value.
- **Rise:** the next-event card lifts 18 px into place on first build, 520 ms plus 90 ms per later item, ease out cubic. It only moves; content is never hidden or faded.
- **State changes:** the bottom bar pill and the Join to "You are in" swap animate over 250 ms.

**The Still For Reduced Motion Rule.** Count-up and rise are skipped entirely when `MediaQuery.disableAnimationsOf(context)` is true: figures show their final value, the card sits in place. Any new entrance motion follows the same check.

## States

Every screen that loads data shows four states: loading (spinner in `primary`), loaded, empty (a short sentence saying there is nothing yet, and what to do), and error (a readable message and, where it makes sense, a retry). A button that triggers a request uses `AppButton(isLoading: ...)` so it cannot be tapped twice. On Home the field reserves the figures' height while events load, so the layout does not jump.

## Copy

- Short, direct and friendly. "Join event", not "Click here to join this event".
- Sentence case for buttons, titles and labels.
- **No emoji** in the interface, in commit messages, in PR descriptions, in issues or in documentation. Use icons from Material `Icons` (or `CampusIcon` in the bottom bar) when a visual cue is needed.
- No labels above titles. A title or figure stands on its own; small uppercase text is only a unit attached to a figure (the weekday on `EventDateTile`, "TO START" under the badge time).
- Error messages say what went wrong and what to do next. Do not show raw exception text, stack traces or server responses to users. (Several screens still show `$e` in snack bars; fix them when you touch them.)
- Use realistic, anonymized names in mock data and tests. No `foo`, `bar` or `test`.

## Accessibility floor

- Tap targets at least 48 by 48.
- Text contrast at least 4.5:1 against its background. Use `primaryDark` (not `primary`) for text on light backgrounds and for buttons with white text; `textSecondary` and `textMuted` are `#6B6B6B` so secondary text and inactive tab labels reach 5.3:1 on white and 4.8:1 on `surfaceWarm`. White on the `primaryDark` field is 5.3:1.
- Never rely on colour alone: the public or private badge pairs its colour with an icon, the active tab pairs its pill with a filled icon and bold label, the joined state says "You are in", and errors pair red with text.
- Icon-only buttons get a `tooltip` or `Semantics` label. Painted art (track lanes, large sport icons) is excluded from semantics.
- Layouts must survive long names, large system font sizes and a 320 px wide screen without overflow. The field figures and weekly stats scale down with `FittedBox`; the compact event title drops to one line when text is large.
- Respect reduced motion (see Motion).

## Known gaps

- **People going are a count only.** The direction called for avatar stacks; cards show "N going" until participant avatars are available to the client.
- **Route traces on activity cards** are a follow-up; `ActivityCard` shows no route preview yet.
- **Event cards have no photos.** The next-event card uses sport art (sport colour, track lanes, large icon); only news items carry cover photos.
