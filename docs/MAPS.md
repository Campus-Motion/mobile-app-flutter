# Map tile licences and provider decision

This document records the licensing, attribution and privacy audit for map tiles used by Campus Motion before the first public release (issue #155, part of #133). It answers the three questions in #155, compares replacement options against the third-party decision in #127, lists the required attribution text for each option, and records the follow-up work required before store and web submission.

## Current map tile usage in the app (audited before #164)

All interactive map views go through one shared widget, `RouteMap` (`mobile_app/lib/widgets/route_map.dart`), backed by `flutter_map` `8.4.0` (`TileLayer` with `NetworkTileProvider`). `RouteMap` is used on three screens today:

- `mobile_app/lib/screens/app/activity/details.dart` (single activity route)
- `mobile_app/lib/screens/app/events/details.dart` (event route preview)
- `mobile_app/lib/screens/app/heatmap/index.dart` (per-discipline personal route heatmap)

A second widget, `HeatmapView` (`mobile_app/lib/widgets/heatmap_view.dart`), renders a server-side raster image (`Image.memory`) and contacts no map tile provider.

Before #164, `_MapBaseStyle` in `mobile_app/lib/widgets/route_map.dart` defined three raster tile layers (defaulting to `dark`), all rendered with `userAgentPackageName: 'ch.campusmotion.app'` and a static 9 px non-interactive `_buildAttributionBadge` text widget:

| Style | Current URL template | `maxNativeZoom` | Current badge text |
|---|---|---|---|
| `dark` (default) | `https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}` | 16 | `© Esri` |
| `standard` | `https://tile.openstreetmap.org/{z}/{x}/{y}.png` | 19 | `© OpenStreetMap` |
| `satellite` | `https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}` | 17 | `© Esri` |

## 1. Esri (`server.arcgisonline.com`): terms, account and attribution

**Question 1:** May a public app use the Esri tile services in `lib/widgets/route_map.dart` (`World_Dark_Gray_Base` and `World_Imagery` on `server.arcgisonline.com`) without an ArcGIS account or API key, and under which terms and attribution?

**Answer: No.** The current unauthenticated setup and `© Esri` badge are **not compliant** for a public release.

### Authentication and terms

- Technically, the legacy ArcGIS Online REST endpoints on `server.arcgisonline.com` still serve tiles without a token, which is why they worked during development.
- Legally, Esri basemaps and tile services are governed by the [Esri Master Agreement](https://www.esri.com/en-us/legal/terms/full-master-agreement) and the [ArcGIS Developer Terms of Use](https://developers.arcgis.com/documentation/terms-of-use/).
- Public standalone apps using Esri basemaps outside Esri's own viewers (including third-party libraries such as `flutter_map`) must hold an ArcGIS account (such as an **ArcGIS Location Platform** account) and **authenticate every tile request with an API key or access token** (for example against `ibasemaps-api.arcgis.com`) so usage is metered against the account quota. Hardcoding unauthenticated `server.arcgisonline.com` URLs in a distributed app breaches those terms and risks unannounced blocking.
- Under [ArcGIS Location Platform pricing](https://developers.arcgis.com/pricing/), an authenticated account includes **2,000,000 free basemap tiles per month** (public and commercial apps permitted), then USD 0.15 per 1,000 additional tiles if pay-as-you-go is enabled (requests stop at the cap otherwise).
- Esri's terms prohibit bulk downloading or offline caching of standard basemap tiles outside Esri's export rules. Because `flutter_map` `8.4.0` enables `BuiltInMapCachingProvider` by default on native platforms (disk cache up to 1 GB), staying on Esri also requires confirming or disabling persistent disk caching for Esri layers.

### Required attribution

According to [ArcGIS Basemap Attribution](https://developers.arcgis.com/documentation/mapping-apis-and-services/deployment/basemap-attribution/), displaying Esri basemaps requires **both**:

1. **Esri attribution:** `"Powered by Esri"` clearly visible and unobstructed on the map (shortened to `"Esri"` only when space is severely constrained).
2. **Data source credits** matching the basemap layer:
   - `World_Dark_Gray_Base`: `Esri, HERE, Garmin, © OpenStreetMap contributors, and the GIS User Community`
   - `World_Imagery`: `Esri, Maxar, Earthstar Geographics, and the GIS User Community` (plus regional contributors when queried dynamically via the layer metadata / attribution endpoint)

The current 9 px `© Esri` badge omits `"Powered by Esri"` and all data source credits.

## 2. OpenStreetMap (`tile.openstreetmap.org`): policy, user agent and attribution

**Question 2:** Does the OpenStreetMap tile usage policy allow the `standard` style (`tile.openstreetmap.org`) for an app with the expected number of users, and is the current `userAgentPackageName: 'ch.campusmotion.app'` and the `"© OpenStreetMap"` badge enough?

**Answer: Normal interactive viewing is permitted when technical requirements are met, but OSMF may block access without notice if usage degrades the service (and commercial access can be withdrawn at any time), and the current `"© OpenStreetMap"` badge is not enough.**

### Usage policy and expected load

- `tile.openstreetmap.org` is run by the OpenStreetMap Foundation (OSMF) on donated resources for mappers and lightweight use. The [OSMF Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/) permits normal interactive viewing that meets its technical requirements, but OSMF may block access without notice if usage degrades the service, and commercial services can lose access at any time.
- The [`flutter_map` tile provider documentation](https://docs.fleaflet.dev/layers/raster-tile-layer/tile-providers) and its runtime [OSM tile server warning](https://docs.fleaflet.dev/osm-warn) (printed during `flutter test` on `route_map_test.dart`) likewise warn against pointing production apps at `tile.openstreetmap.org`.
- Campus Motion serves EPFL and UNIL (~30,000 students and staff combined, with an initial active user base likely in the hundreds to low thousands). Even if early traffic is modest, shipping a store build hardcoded to `tile.openstreetmap.org` leaves every installed app exposed to silent blocking (HTTP 403 or "Access blocked" tiles) or service withdrawal until a new store release ships.
- **Caching check (verified in `flutter_map` `8.4.0`):** OSMF requires caching tiles per HTTP `Expires` / `Cache-Control` headers (or at least 7 days), forbids `Cache-Control: no-cache`, and forbids bulk downloading or offline pre-fetching. `flutter_map` `8.4.0`'s default `NetworkTileProvider` enables `BuiltInMapCachingProvider` on native platforms (on-disk cache respecting HTTP freshness headers, up to 1 GB) and delegates to the browser HTTP cache on web. Campus Motion does no pre-fetching, so caching itself is compliant.

### `userAgentPackageName: 'ch.campusmotion.app'`

- **Android, iOS and desktop:** In `flutter_map` `8.4.0` (`TileLayer`), `userAgentPackageName: 'ch.campusmotion.app'` sets `User-Agent: flutter_map (ch.campusmotion.app)` when `!kIsWeb`. That is unique and avoids blocked placeholder IDs such as `com.example.*`, so it satisfies the native `User-Agent` rule once issue #53 updates the Android `applicationId` (still `com.example.mobile_app` in `mobile_app/android/app/build.gradle.kts`) and iOS bundle ID to `ch.campusmotion.app`.
- **Web:** Browsers do not allow web code to override the `User-Agent` header (`flutter_map` skips setting it when `kIsWeb` is true). Instead, the [OSMF Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/) requires a valid HTTP `Referer` header from web clients, so the production web host (#123) must **not** set `Referrer-Policy: no-referrer`.

### Attribution badge (`© OpenStreetMap`)

The current plain text badge `© OpenStreetMap` is **insufficient** under [OpenStreetMap Copyright and License](https://www.openstreetmap.org/copyright) and the [OSMF Attribution Guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines):

- The required text is **`© OpenStreetMap contributors`** (shortening to `© OpenStreetMap` is allowed only where physical space is severely constrained).
- Users must be informed that the data is under the **Open Database License (ODbL)** via a clickable link to `https://www.openstreetmap.org/copyright` on the attribution text, or (if the map overlay is not clickable) a clearly accessible attribution notice in an About / Legal / Settings screen. Today `_buildAttributionBadge` is non-interactive 9 px text and neither `PrivacyPolicyDialog` nor Settings includes an OSM / ODbL notice.

## 3. Replacement options, cost and fit with #127

**Question 3:** If either is not allowed, which provider or self-hosted option replaces it, at what cost, and does it fit the third-party decision recorded in #127?

Both current tile sources have release blockers (unauthenticated Esri violates Esri's terms; public `tile.openstreetmap.org` risks blocking and misses ODbL linking). `_MapBaseStyle` and `_buildAttributionBadge` in `mobile_app/lib/widgets/route_map.dart` must change before public release.

### Fit with the third-party decision in #127

In issue #127 (`docs/RELEASE.md`, PR #149, decision dated 2026-12-02), the team recorded that:

- Account, activity, health and social data go only to `api.campusmotion.ch`.
- Third-party map tile requests send only the device IP address and the requested tile coordinates (approximate viewed area).
- Third-party tile hosts were **accepted for now** as an exception, because future navigation features will likely need external services that are hard to replace locally; this is to be revisited when navigation services are chosen.
- Because that exception conflicts with the strict wording of `AGENTS.md` section 8 rule 7 ("No third parties. No data leaves the device except to the Campus Motion API."), `docs/RELEASE.md` keeps a pre-flight item for the owners to either **serve tiles first-party** through Campus Motion infrastructure, or **amend rule 7** to permit disclosed map-tile hosts and declare the chosen host(s) in the privacy policy (#110) and store privacy forms (#127, #157).

### Comparison of replacement options

| Option | Styles covered | Coverage | Cost and free tier | `flutter_map` impact | Fit with #127 and `AGENTS.md` rule 7 |
|---|---|---|---|---|---|
| **1. MapTiler Cloud** ([pricing](https://www.maptiler.com/cloud/pricing/), [terms](https://www.maptiler.com/terms/)) | Dark (`dataviz-dark` / `streets-v2-dark`), Standard (`streets-v2` / `outdoor-v2`), Satellite (`satellite` / `hybrid`) | Global | **Free (USD 0/mo):** ~100,000 req / 5,000 sessions per month, **non-commercial only**, MapTiler logo required. **Flex (USD 30/mo):** commercial use, ~500,000 req / 25,000 sessions, no logo required, spend cap supported. | Drop-in raster `TileLayer` (`?key=...`), zero new packages. Inject key via `--dart-define` (never commit). | Fits #127 exception. Swiss company (Unteraegeri, ZG; EU GDPR adequacy). Declare `api.maptiler.com` in #110, #127, #157 and amend rule 7. |
| **2. swisstopo WMTS** ([OGD terms](https://www.swisstopo.admin.ch/en/terms-of-use-free-geodata-and-geoservices), [geo.admin.ch docs](https://docs.geo.admin.ch)) | Standard (`ch.swisstopo.pixelkarte-farbe`), Light Grey (`ch.swisstopo.pixelkarte-grau`; no native dark raster, can tint/invert client-side or drop Dark), Satellite (`ch.swisstopo.swissimage`) | **Switzerland and immediate border only** (blank outside Switzerland) | **CHF 0**, no API key, no registration, commercial use allowed. Fair use: 1,200 req/min and 631M req/year. | Drop-in `EPSG:3857` `.jpeg` `TileLayer` (`maxNativeZoom: 18`), zero new packages, no key management. | Fits #127 exception. Swiss federal government host (`wmts.geo.admin.ch`, strong FADP/GDPR alignment). Declare host and amend rule 7. |
| **3. ArcGIS Location Platform (authenticated)** ([pricing](https://developers.arcgis.com/pricing/), [terms](https://developers.arcgis.com/documentation/terms-of-use/)) | Dark (`World_Dark_Gray_Base`), Standard (`ArcGIS:Streets`), Satellite (`World_Imagery`) | Global | **Free (USD 0/mo):** 2,000,000 basemap tiles/month (commercial allowed); USD 0.15 / 1,000 tiles after (stops at cap without pay-as-you-go). | Drop-in raster `TileLayer` (`ibasemaps-api.arcgis.com/...?token=...`), zero new packages. Requires `--dart-define` API key and reviewing disk cache against Esri offline rules. | Fits #127 exception, but sends device IP and viewed area to a US provider (`*.arcgis.com`), which is weaker for privacy optics than Swiss/EU or self-hosted options. |
| **4. CARTO Basemaps or Stadia Maps** ([CARTO legal](https://carto.com/legal/), [CARTO styles](https://github.com/CartoDB/basemap-styles), [Stadia pricing](https://stadiamaps.com/pricing/), [Stadia terms](https://stadiamaps.com/terms-of-service/)) | Dark + Standard (OSM-derived). **No free satellite** (CARTO has none; Stadia requires Standard at USD 80/mo). | Global | **CARTO:** USD 0 up to 5M req/mo non-commercial (1M commercial), API key required. **Stadia:** USD 0 up to 200k credits/mo non-commercial; Starter USD 20/mo commercial (no satellite). | Drop-in raster `TileLayer`, zero new packages. Satellite must be dropped or sourced from a second provider (such as swisstopo). | Fits #127 exception. Declare host and amend rule 7. |
| **5. Self-hosted on Campus Motion infrastructure** ([Protomaps docs](https://docs.protomaps.com/), [Protomaps basemaps](https://github.com/protomaps/basemaps)) | **5a. Raster container** (`tileserver-gl` or `martin` + OpenMapTiles/Protomaps Switzerland/Alps extract): Dark + Standard.<br>**5b. Static PMTiles** (single ~1-2 GB regional `.pmtiles` file over HTTP Range requests): Dark + Standard.<br>Global satellite is impractical to self-host; Swiss orthophotos (`SWISSIMAGE`) are OGD if needed. | Regional (Switzerland / Alps / Europe) or global with larger disk | **CHF 0 licence fee** (OSM ODbL + BSD/CC0 styles). Hosting: CHF 0 on existing EPFL/campus server with ~2-5 GB free storage, or ~CHF 5-20/mo on a VPS/object bucket. | **5a:** drop-in `TileLayer`, zero new Flutter packages, requires Docker service in `Back_End_App`.<br>**5b:** minimal server load, but requires adding vector tile Flutter packages (needs team approval per `AGENTS.md`). | **Only option that satisfies `AGENTS.md` section 8 rule 7 literally.** Zero third-party tile requests; no IP address or viewed map area leaves Campus Motion servers. |

## 4. Required attribution text by option

Whichever option the owners select, `_buildAttributionBadge` in `mobile_app/lib/widgets/route_map.dart` must display legible attribution (with a tap target opening a dialog or legal link where required) and match the chosen provider's rules:

| Option | Required on-map attribution | Link / logo / extra requirement |
|---|---|---|
| **MapTiler Cloud** | `© MapTiler © OpenStreetMap contributors` | Clickable links (or info dialog/Settings notice) to `https://www.maptiler.com/copyright/` and `https://www.openstreetmap.org/copyright`. MapTiler logo required on the Free plan. |
| **swisstopo WMTS** | `© swisstopo` (or `Federal Office of Topography swisstopo`) | Must remain clearly visible on every map view. No logo or account required. |
| **ArcGIS Location Platform** | `Powered by Esri` plus layer credits (`Esri, HERE, Garmin, © OpenStreetMap contributors, and the GIS User Community` for Dark Gray; `Esri, Maxar, Earthstar Geographics, and the GIS User Community` for Imagery) | Must not be obscured; credits should be reachable in full (e.g. expandable badge or tap-to-view dialog). |
| **CARTO Basemaps** | `© CARTO © OpenStreetMap contributors` | Visible on every map (not hidden behind a click) with links to CARTO and `https://www.openstreetmap.org/copyright`. |
| **Stadia Maps** | `© Stadia Maps © OpenMapTiles © OpenStreetMap contributors` | Links to Stadia Maps, OpenMapTiles and `https://www.openstreetmap.org/copyright`. |
| **Self-hosted OSM / Protomaps** | `© OpenStreetMap contributors` (plus `© swisstopo` if Swiss orthophotos are served) | Link or accessible Legal/Settings notice pointing to `https://www.openstreetmap.org/copyright` (ODbL). |

## 5. Recommendation, owner decision and follow-up

### Recommendation

1. **For the first public release (v1.0.0, epic #133):**
   - **Recommended Option A — MapTiler Cloud (Free non-commercial tier, moving to Flex USD 30/mo if commercial or above 100k req/mo):** Keeps all three existing styles (**Dark**, **Standard**, **Satellite**) with global coverage, requires zero new Flutter packages, uses a Swiss GDPR-compliant provider (`api.maptiler.com`), and fits the #127 third-party decision. Confirm that Campus Motion qualifies as non-commercial (free student/university app with no ads or paid plans) and inject the key via `--dart-define=MAPTILER_API_KEY`.
   - **Recommended Option B — swisstopo WMTS (`wmts.geo.admin.ch`):** Best zero-cost, zero-API-key option if the owners accept **Switzerland-only** tile coverage for v1.0.0 and either drop the Dark style (keeping Standard, Light Grey and Satellite) or apply a client-side dark colour filter on `ch.swisstopo.pixelkarte-grau`.
2. **Post-v1.0.0 (when navigation services are evaluated):**
   - Revisit **self-hosted raster tiles (`tileserver-gl` / `martin`) or Protomaps `.pmtiles`** on Campus Motion's own server if the team decides to enforce `AGENTS.md` section 8 rule 7 without third-party exceptions.

### Owner decision

- **Status:** Decided (2026-12-09, superseding the 2026-12-03 MapTiler Cloud decision from #155/#164).
- **Chosen option:** **Option 5a (Self-hosted Campus Motion raster tiles) + Option 2 (swisstopo WMTS for optional Satellite)**:
  - **Dark (default):** `https://tiles.campusmotion.ch/styles/dark/{z}/{x}/{y}.png` (OpenMapTiles Dark Matter v1.9 served by Campus Motion `tileserver-gl` + `nginx` cache over the merged Switzerland + Alps OpenStreetMap extract; `maxNativeZoom: 19`).
  - **Standard:** `https://tiles.campusmotion.ch/styles/standard/{z}/{x}/{y}.png` (OpenMapTiles OSM Bright v1.11 over the same Switzerland + Alps extract; `maxNativeZoom: 19`).
  - **Satellite (CH, optional):** `https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.swissimage/default/current/3857/{z}/{x}/{y}.jpeg` (Swiss Federal Office of Topography `swisstopo` `SWISSIMAGE`, Switzerland coverage; `maxNativeZoom: 18`).
- **Configuration:** Zero API key required; every local run and release build loads map tiles out of the box. The self-hosted base URL defaults to `https://tiles.campusmotion.ch` and can be overridden at build time with `--dart-define=TILES_BASE_URL=https://tiles.staging.campusmotion.ch` (or a local URL).
- **Required attribution and coverage notices:**
  - Dark and Standard: `© OpenStreetMap contributors`. Tapping the attribution badge opens an attribution dialog linking to `https://www.openstreetmap.org/copyright` (ODbL).
  - Satellite (CH): `© swisstopo`. Tapping the attribution badge opens an attribution dialog noting the Federal Office of Topography swisstopo (Switzerland coverage) and linking to `https://www.swisstopo.admin.ch/en/terms-of-use-free-geodata-and-geoservices`.
  - When a route's centre lies outside the active style's coverage bounds (Switzerland and Alps for Dark/Standard, Switzerland for Satellite), `RouteMap` displays a discreet coverage notice pill while still drawing the GPS track.
- **Third-party alignment and GDPR:**
  - Default styles (**Dark** and **Standard**) send zero requests to third parties: all traffic stays on Campus Motion servers (`tiles.campusmotion.ch`).
  - The optional **Satellite (CH)** view sends tile requests (IP address and viewed area only, no account or route data) to `wmts.geo.admin.ch` (Swiss federal government OGD service, EU GDPR adequacy). `PrivacyPolicyDialog` discloses Campus Motion's self-hosted default tiles and optional swisstopo Satellite imagery. Before store submission, keep `docs/RELEASE.md` (#127), store privacy answers (#157) and `AGENTS.md` section 8 rule 7 aligned with this setup.

### Follow-up work

- **Backend (`Campus-Motion/Back_End_App#29`, PR #30):** Self-hosted `tileserver-gl` + `nginx` cache deployed on staging (`tiles.staging.campusmotion.ch`) and production (`tiles.campusmotion.ch`) with the merged Switzerland + Alps `.mbtiles` extract and documented 3-6 month refresh workflow in `Back_End_App/tiles/README.md`.
- **Frontend (`#173`):** Switched `RouteMap` from MapTiler Cloud to self-hosted Dark/Standard tiles + optional swisstopo Satellite (CH), removed `MAPTILER_API_KEY` and `tileCacheKey`, added out-of-coverage notices, updated `PrivacyPolicyDialog`, widget tests, `docs/DESIGN.md` and `docs/MAPS.md`.
