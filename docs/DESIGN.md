# Design

How Campus Motion looks and why, for anyone adding a screen.

This is a reference for the pieces that exist and the decisions behind them. The rules a UI change has to satisfy are in [`.claude/skills/campus-motion-ui-quality/SKILL.md`](../.claude/skills/campus-motion-ui-quality/SKILL.md), written for agents but binding for everyone. Read that before writing a widget; read this to find what already exists and which token to use. [ARCHITECTURE.md](ARCHITECTURE.md) covers where files go.

## The direction

Warm, light and calm. White surfaces, one terracotta brand colour used for action and emphasis, and greys for everything else. Colour should mean something: the brand colour says "this is interactive or important", status colours say success, warning or error, and activity colours identify a sport.

Hierarchy comes from type size, weight and spacing, not from stacking boxes. A screen is a header, then sections; a section is a title, then cards. If you need a card inside a card, reconsider the layout.

The app is a phone app on every platform. `MasterContainer` keeps every screen in a centred column of at most 450 px.

## Colour tokens

Every colour comes from `AppColors` (`mobile_app/lib/constants/colors.dart`). Writing `Color(0xFF...)` or `Colors.*` in a screen or widget is a bug, even if the value matches a token. If you need a colour that does not exist, add a token there first and explain why in the PR.

| Group | Tokens | Use for |
|---|---|---|
| Brand | `primary` (#DE7356), `primaryLight`, `primaryDark` (#B54A2E) | `primary` for brand accents, icons and illustrations; `primaryLight` for tinted backgrounds; `primaryDark` for primary buttons with white text, outline buttons, active tab labels and links (meets WCAG AA 4.5:1 on white and `primaryLight`). |
| Surfaces | `background`, `cardBackground`, `surfaceLight`, `divider` | Screen background, cards, subtle panels and input fills, separators. |
| Text | `textPrimary`, `textSecondary`, `textMuted` (#757575) | Body and titles, supporting text, hints and timestamps (all reach at least 4.5:1 on white). |
| Status | `success`, `warning`, `error` (#D32F2F), `info` | Feedback only: confirmations, warnings, errors (`error` reaches 4.5:1 with white text for danger buttons), neutral notices. Never decoration. |
| Activities | `activityRun`, `activityWalk`, `activityCycle`, `activityHike`, `activitySwim`, `activityDefault` | Sport icons and accents. Canonical order, short labels (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`), icons and colours come from `ActivityType` (`lib/models/activity_type.dart` and `lib/constants/activity_types.dart`), or `ActivityCard.getActivityColor` / `getActivityIcon`, never a new switch. |
| Shadow | `shadow` | The one card shadow (8% black). |

Many screens still contain `Colors.*` literals from before the token system. When you touch a screen, migrate the colours in the part you change; do not add new ones.

## Spacing, radius, elevation

- **Spacing scale:** 4, 8, 12, 16, 20, 24, 32. Screen side padding is 24 (the `MasterContainer` default). Space between cards is 16.
- **Radius:** cards 20, buttons 14, chips and small tags 8.
- **Elevation:** one soft shadow (`AppColors.shadow`, blur about 10) on cards and the bottom bar. No stacked or coloured shadows.

## Typography

There is no type scale in code yet; these are the sizes in use. Stick to them.

| Role | Size | Weight |
|---|---|---|
| Screen title | 28 | bold |
| Section header (`SectionHeader`) | 22 | bold |
| Card title | 16 | semibold |
| Body | 14 to 15 | regular |
| Caption, label, timestamp | 12 | regular, `textSecondary` or `textMuted` |

## Shared widgets

Check this list before building anything. Reuse first, compose second, create a new widget in `lib/widgets/` only when nothing fits, and add it to this table in the same PR.

| Widget | File | Use it for |
|---|---|---|
| `MasterContainer` | `master_container.dart` | The root of every screen: 450 px column, safe area, scrolling, pull-to-refresh (`onRefresh`), bottom bar and FAB slots. |
| `CampusMotionBottomBar` | `bottom_bar.dart` | The four main tabs (0 Home, 1 Sport, 2 Social, 3 Profile). |
| `TopAppBar` | `top_bar.dart` | The logo header at the top of tab screens. |
| `SectionHeader` | `section_header.dart` | A bold title that opens a section ("Upcoming Events"), with an optional `trailing` action widget. |
| `AppCard` | `app_card.dart` | Any card: 20 radius, shadow, padding, optional `onTap`. |
| `AppButton` | `app_button.dart` | Every button. Variants `primary`, `secondary`, `outline`, `danger`; `isLoading` shows a spinner and blocks taps; optional `icon`. |
| `StatItem` | `stat_item.dart` | A figure with unit and label ("12.4 km, Distance"). |
| `ActivityCard` | `activity_card.dart` | One logged activity: sport icon and colour, title, date, duration, public or private badge. Delegates sport icon and colour lookup to `ActivityType`. |
| `ActivitiesTab` | `activities_tab.dart` | Personal activities tab body for the Activity Hub: start workout button, offline sync banner, `WeeklySummaryCard`, search/sort/type filter bar, and paginated `ActivityCard` list with delete confirmation. |
| `ActivityEventsTab` | `activity_events_tab.dart` | Events tab body for the Activity Hub: upcoming joined events carousel (`EventPreviewCard`), `Find events` button, past joined events list, and loading/empty/error states. |
| `ConnectedTrailTab` | `connected_trail_tab.dart` | Placeholder tab body (`EmptyState`) for the upcoming Connected Trail feature in the Activity Hub. |
| `EventPreviewCard` | `event_preview_card.dart` | An upcoming-event preview: compact square tile for horizontal carousels by default (showing `EventCountdownBadge` for events within 7 days), or a full-width feed card (`fullWidth: true`) with organization logo and name, pin icon, location and `SourceBadge`. |
| `EventCountdownBadge` | `event_countdown_badge.dart` | Compact pill badge pairing `Icons.schedule` with a relative countdown label (`Today`, `Tomorrow`, `In N days`) using `AppColors.primaryDark` on `AppColors.cardBackground`. |
| `SourceBadge` | `source_badge.dart` | Small "via Strava" chip shown on relayed partner club events and clubs. |
| `NewsCard` | `news_card.dart` | One news item with optional cover photo, date, title, body, and optional line truncation with a `Read more` cue. |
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
| `WeeklySummaryCard` | `weekly_summary_card.dart` | Current-week (Monday 00:00 local time through now) activity summary built with `AppCard` and three `StatItem` tiles (sessions, total distance in `km`, total active time). |
| `ActivityTypeFilterBar` | `activity_type_filter_bar.dart` | Horizontal bar of harmonized activity-type filter chips driven by `ActivityType.values` (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`) supporting single-select or multi-select filtering. |
| `ActivityTypeFilterDropdown` | `activity_type_filter_dropdown.dart` | Discreet dropdown button opening a vertical multi-select column of `ActivityType.values` (`Run`, `Cycle`, `Walk`, `Hike`, `Swim`, `Other`) for filtering the Activity Hub list. |
| `ScreenHeader` | `screen_header.dart` | Back button and centred title at the top of a pushed screen (Settings, Admin, Club). |
| `LabeledTextField` | `labeled_text_field.dart` | Outlined form field with a floating label, optional suffix icon, character counter and validator. |
| `LogActivitySheet` | `log_activity_sheet.dart` | Modal bottom-sheet form for manual activity logging and `.FIT` file or folder imports, defaulting visibility to private (`isPublic = false`). |
| `SearchField` | `search_field.dart` | Filled search input with a search icon, optional clear button, and focus/submit callbacks (Find people, Clubs, Activity Hub). |
| `FollowButton` | `follow_button.dart` | Compact Follow / Following toggle for members and clubs; the "following" label is configurable ("Unfollow" for members), and `isPending` shows a spinner and ignores taps. |
| `OrganizationAvatar` | `organization_avatar.dart` | A club's logo, or its initials on the brand tint when it has none. |
| `OrganizationCard` | `organization_card.dart` | One partner club in a list: `OrganizationAvatar` (logo or initials), name, sports from `ActivityType`, follower count, `SourceBadge`, optional `FollowButton`, and optional `badge` and `footer` slots. |
| `ProposalCard` | `proposal_card.dart` | One submitted club proposal in the admin review list: club name, icon-and-label status badge (`Pending`, `Approved`, `Rejected`), contact name, submission date and description or rejection preview. |
| `ActivitySortDropdown` | `activity_sort_dropdown.dart` | Discreet dropdown button opening a menu of `ActivitySortOption` values (`Newest`, `Longest distance`, `Longest duration`) for ordering the Activity Hub list, with a minimum 48x48 tap target. |
| `PasswordField` | `password_field.dart` | Filled password input with lock prefix icon, error border styling, and an accessible show/hide visibility toggle. |

### Building from a Figma screenshot

1. Name every visual element on the mockup and map it to a widget above.
2. Anything left over that appears more than once, or is more than a few lines of layout, becomes a new widget in `lib/widgets/`.
3. The screen file only composes those widgets inside `MasterContainer` and binds data to them.
4. Map every colour on the mockup to the closest `AppColors` token. If none is close, ask before adding a token.

## States

Every screen that loads data shows four states: loading (spinner in `primary`), loaded, empty (a short sentence saying there is nothing yet, and what to do), and error (a readable message and, where it makes sense, a retry). A button that triggers a request uses `AppButton(isLoading: ...)` so it cannot be tapped twice.

## Copy

- Short, direct and friendly. "Join event", not "Click here to join this event".
- Sentence case for buttons, titles and labels.
- **No emoji** in the interface, in commit messages, in PR descriptions, in issues or in documentation. Use icons from Material `Icons` when a visual cue is needed.
- Error messages say what went wrong and what to do next. Do not show raw exception text, stack traces or server responses to users. (Several screens still show `$e` in snack bars; fix them when you touch them.)
- Use realistic, anonymized names in mock data and tests. No `foo`, `bar` or `test`.

## Accessibility floor

- Tap targets at least 48 by 48.
- Text contrast at least 4.5:1 against its background. Use `primaryDark` (not `primary`) for text on light backgrounds and for buttons with white text; `textMuted` is darkened to `#757575` so secondary hints and inactive tab labels also reach 4.5:1.
- Never rely on colour alone: the public or private badge pairs its colour with an icon, and errors pair red with text.
- Icon-only buttons get a `tooltip` or `Semantics` label.
- Layouts must survive long names, large system font sizes and a 320 px wide screen without overflow.
