# Plan vs. Implementation — Gap Analysis

Companion to `agentic_workflow_foundation_models.md`. Compares the FigJam findings
boards (data-source research, readiness formulas, agentic architecture diagrams) against
the current state of the codebase.

---

## 1. Agentic orchestrator — 5 of 6 planned tools, and no Siri path

- `HikeAssistantService.swift:39-46` registers `findMountain`, `scheduleHike`,
  `getHikingProgress`, `checkReadiness`, `generatePackingList`, `getHealthSummary` — but
  **`getRoute`** (in the plan's tool catalog and sequence diagram) was never implemented
  or wired in.
- **`findProduct`** is explicitly flagged "not yet built" in the doc itself —
  `EcommerceNavigationView.swift` only generates static shopping search-links, it's not
  exposed as a callable tool or backed by a real product API.
- Both of the plan's headline sequence diagrams start with **Siri speech-to-text →
  Foundation Model**. What's actually built is an in-app **text** chat inside
  `HikesView.swift` (lines 125-196). Siri today still only talks to the old fixed-phrase
  `AppIntents` in `HikeIntents.swift` — a completely separate, unconnected path. So
  "Schedule a hike to Merbabu this Friday" spoken to Siri doesn't run through
  `findMountain`/`scheduleHike` as diagrammed.
- The doc's own open question #3 (hard confirmation gate before mutating) is still
  open — `HikeAssistantTools.swift:40-46` explicitly comments that "confirm before
  scheduling" is only a prompt convention, not an enforced gate like the AppIntent's
  `requestConfirmation`.
- `schedule_reminder` (marked "future tool" in the diagram) — correctly not built yet.

## 2. Trail geometry data source (Board 1 findings) — not implemented at all

- The research weighed OpenStreetMap/Overpass API for real trail geometry ("sum the
  segment distances for an actual computed length") vs. Google Places. None of that
  made it into the app: `MountainDatabase.swift` is a static hardcoded list of summit
  points only (name, region, elevation, one lat/long) — no route/track data.
- Trail length and elevation gain are still plain manual text fields in
  `EditHikePlanView.swift:74-75`. Since `ReadinessCalculator` and `checkReadiness`
  consume exactly those two numbers, readiness math is only as good as what the user
  types in — there's no real-data backing yet.

## 3. Navigation tab

- Summit point + user location on the map — done (`HikeNavigationView.swift`),
  matching the plan.
- No actual trail route polyline drawn (just two markers, no path) — since there's no
  route geometry source (see §2).
- "Add Snapshot" button is a stub with a TODO comment
  (`HikeNavigationView.swift:161-168`).

## 4. Readiness — mostly complete, one omission

- Steps/difficulty, Cardio/HRR, and Endurance/Naismith formulas are all correctly
  implemented in `ReadinessCalculator.swift`.
- But `CheckReadinessTool` (the one the assistant calls) only reports difficulty +
  Naismith — it deliberately skips the cardio/HRR check because that needs a live
  manual heart-rate test input. So asking the assistant "Am I ready?" gives 2 of the 3
  signals, not the full picture the Readiness tab shows.

---

## Priority

Biggest gaps to close next: wire Siri into the Foundation Model session (or accept
text-chat as the actual entry point and update the doc), add `getRoute`, and decide on
a real trail-geometry data source (OSM/Overpass) instead of manual length/elevation
entry — that last one is what the whole Readiness tab's accuracy depends on.

---

## Point 1 — executed (see AppIntents/AskAssistantIntent.swift, Services/PendingHikeStore.swift)

- Added `getRoute` as a Tool (`HikeAssistantTools.swift`), wrapping the same
  summit-coordinate/distance logic `HikeNavigationView` uses.
- Added a hard confirmation gate: `scheduleHike` now only stages a hike via
  `PendingHikeStore` (file-backed); `HikeStore.savePlan` is only ever called from a
  native SwiftUI Confirm button in `HikesView`, which the model can't trigger itself.
  This closes doc §7's open question for both entry points below.
- Added `AskAssistantIntent` as a Siri/Shortcuts entry point into the same
  Foundation Model session the in-app chat uses (shared via
  `HikeAssistantService.tools`/`.instructions`).
  - **Real SDK constraint hit during build:** App Shortcut phrases can only
    interpolate `AppEntity`/`AppEnum` parameters — a free-text `String` (`query`)
    can't be a phrase slot at all (hard compile error: "Invalid parameter type.
    AppEntity and AppEnum are the only allowed types for query"). Siri's on-device
    phrase parser needs a closed, enumerable domain to bind a speech span to; open
    dictation has no such domain.
  - So `AskAssistantIntent` is **not** registered in `MountaineerShortcuts` — it has
    no custom trigger phrase. It's still reachable via Siri/Shortcuts through the
    generic "[Intent title] with [App]" invocation every `AppIntent` gets for free,
    with `requestValueDialog` prompting for `query` if unspoken — just less natural
    than the other three intents' custom phrases.
  - Net effect: the plan's "Schedule a hike to Merbabu this Friday" via a natural
    single Siri phrase still isn't achievable through this intent as designed. A
    real fix needs a different shape — e.g. an `AppEnum` of common intents/mountains,
    or accepting the generic invocation phrasing as the actual UX.

## Point 2 — executed (see Services/TrailRouteService.swift)

- Added `TrailRouteService`, the app's first real outbound network call: queries the
  Overpass API for `route=hiking` relations within 15km of a summit's coordinates,
  concatenates member-way geometry, and computes real trail distance from it (summing
  `CLLocation.distance(from:)` across consecutive points) instead of trusting a
  hand-typed length field.
- `EditHikePlanView` gained a "Fetch from OpenStreetMap" button (in the Length
  section, gated on the plan already having summit coordinates) that calls this,
  auto-applies the result when there's exactly one match, and offers a picker when a
  summit has multiple named trailheads (e.g. Rinjani's Sembalun vs. Senaru routes).
  Falls back to a plain inline message when OSM has no mapped route nearby — manual
  entry still works.
- `HikePlan` gained `routeCoordinates: [RouteCoordinate]` (decoded with the same
  backward-compatible `decodeIfPresent ?? []` pattern as its other optional fields),
  and `HikeNavigationView` now draws an actual `MapPolyline` from it when present,
  instead of just two disconnected markers.
- **Deliberately out of scope this pass:** elevation gain is still a manual field.
  Overpass returns trail geometry but not elevation — getting real elevation gain
  needs a second DEM/elevation API sampled at every route node, which is a separate
  network dependency and failure surface. `ReadinessCalculator`/`CheckReadinessTool`
  still take elevation gain as given, and the manual field's accuracy still bounds
  Readiness accuracy on that axis (distance is now real; elevation gain isn't yet).
- Route-relation stitching is a known simplification: member ways are concatenated in
  the order Overpass returns them, without re-stitching shared endpoints or fixing
  direction mismatches. Good enough for a first real-data pass on typically simple,
  single-direction OSM hiking routes; a mis-ordered or multi-branch relation could
  still produce a distance that's off.

## Point 3 — executed (see Services/HikeAssistantTools.swift: FindProductTool)

- Added `FindProductTool`, registered alongside the other six tools in
  `HikeAssistantService.tools(...)`. Closes the "not exposed as a callable tool" half
  of §1's `findProduct` gap: the assistant can now answer "where can I buy hiking
  boots?" for any gear the user names, not just items already on a generated packing
  list.
- Deliberately still not backed by a real product API (the other half of that gap) —
  a real product-search API (Amazon Product Advertising API, Google Shopping, etc.)
  needs registered developer credentials the app doesn't have; scope decision made
  explicitly rather than silently punted. The tool wraps the same
  `ShoppingSource.buildURL` search-link logic `EcommerceNavigationView` already used
  for packing-list items — no product/price data, just search links (Amazon, REI,
  Backcountry).
- Refactored the three-retailer default list out of a private `HikePlan` extension
  property into `ShoppingSource.general`, so `generatePackingList` and
  `FindProductTool` share one definition instead of two copies drifting apart.

## Point 4 — executed (see Services/HikeAssistantTools.swift: CheckReadinessTool)

- Closed §4's `checkReadiness` gap: it now reports cardio recovery alongside
  difficulty and endurance, matching all 3 signals the Readiness tab shows — not just
  2 of 3.
- `TrainingView`'s step-test inputs (`activeHeartRateText`/`recoveryHeartRateText`)
  are ephemeral `@State`, never persisted anywhere, which is exactly why the tool
  skipped this before. Rather than add a fourth data store to persist a stale-prone
  reading, `CheckReadinessTool.Arguments` gained two optional `Double` fields
  (`activeHeartRate`, `oneMinuteRestHeartRate`) — the model asks the user for a live
  step-test reading in conversation and passes it straight through, same spirit as
  the test itself (a reading taken when asked, not a stored fact). Confirmed
  `@Generable` structs support `Optional<Double>` fields via a real build.
- Updated `HikeAssistantService.instructions` so the model knows to prompt for both
  numbers when a user asks about readiness without having given them.

## Point 5 — executed (see Views/HikeNavigationView.swift: snapshotButton)

- Closed §3's "Add Snapshot" stub — it was a placeholder comment left over from
  before the map itself existed. Now captures an offline picture of the map (summit
  marker and trail route drawn on top, matching what's on screen) so it's viewable
  with no signal at all, which is the actual point of the feature for hikers deep in
  the mountains this app targets.
- New `MapSnapshotService` (`MKMapSnapshotter` + `UIGraphicsImageRenderer` compositing)
  and `HikeSnapshotStore` (file-based, mirrors `HikeStore`/`PendingHikeStore`'s
  pattern — Application Support storage, no App Group needed).
- Each tap adds to a small per-hike gallery (not a single replaceable snapshot),
  viewable full-screen, deletable via context menu. Snapshots are plain local PNG
  files — by design, never synced anywhere off-device.
- Confirmed via a real build that `MKMapSnapshotter`'s async `start()` API and
  `UIGraphicsImageRenderer`-based marker/polyline compositing both compile and the
  app launches cleanly with the new services wired in.

## Point 6 — executed (see Services/ElevationService.swift)

- Closes the last open item from the original analysis: elevation gain is no longer
  purely manual. New `ElevationService` samples elevation along the route coordinates
  `TrailRouteService` already fetches, via Open-Topo-Data's free public SRTM endpoint
  (no API key) — one request, downsampled to ≤100 points to stay within that free
  instance's per-request cap and avoid multiple rate-limited round trips.
- Gain is computed as a net figure (only counting a step once its rise clears a
  3-meter noise floor), since SRTM's ~90m resolution has real vertical noise that
  would otherwise overstate gain on flat/gently-sloped ground.
- Wired into `EditHikePlanView`'s existing "Fetch from OpenStreetMap" flow rather
  than a separate button — one tap now fills real distance AND real elevation gain
  together. Elevation fetch failure degrades gracefully: distance/route still apply,
  elevation gain is simply left for manual entry.
- No `HikePlan`/`ReadinessCalculator`/`CheckReadinessTool` changes needed — they
  already just consume whatever `elevationGain: Int` is stored, real or manual.

## Point 7 — executed (see Views/AddHikePlanView.swift)

- Not part of the original 6-point analysis, but turned up along the way: `HikesView`'s
  "Add a New Hike" button was its own unconnected stub — the assistant's `scheduleHike`
  flow was the *only* way to create a plan.
- New `AddHikePlanView`: mountain search (reusing `MountainDatabase.fuzzyMatches`, same
  matching `FindMountainTool` uses) + date picker, with a fallback to add a typed name
  verbatim when nothing in the ~13.8k-entry database matches (mirrors
  `MountainEntityQuery`'s same fallback for the Siri path).
- Calls `HikeStore.savePlan` directly, with no `PendingHikeStore` staging gate — that
  gate exists specifically to stop the *model* from saving silently; a user tapping
  through their own native form is already the confirmation.
- Produces a plan in the same "bare" shape `HikesView.confirmPendingHike` already
  creates (name/location/coordinates set; difficulty, length, and elevation gain left
  at defaults) — the user fills those in afterward via the same "Edit Hike Details" →
  "Fetch from OpenStreetMap" flow every other plan already uses, so this needed no new
  plumbing beyond the creation form itself.

## Point 8 — executed (see Services/WeatherService.swift)

- Not part of the original analysis: `WeatherService` returned a hardcoded stub
  forecast. It's now a real Apple WeatherKit call using the hike's summit coordinates
  and date (requires the paid Developer Program — see setup below). Temperature is the
  daily *low*, since the packing list uses it to decide on insulation and the cold end
  of the day is what a hiker has to be prepared for.
- Only consumer is `InventoryView`'s packing list (`weatherSpecificItems`: rain gear
  above 60% precipitation chance, insulated jacket below 10°C). The forecast is not
  displayed anywhere in the UI, so Apple's attribution requirement (Apple Weather mark
  and legal link wherever weather data is shown) doesn't apply yet — it will the moment
  a forecast is displayed.
- **Limit:** WeatherKit's daily forecast covers about 10 days. A day is matched by
  nearest instant with a 12-hour tolerance, so a hike past the window is rejected
  instead of being silently matched to the last day returned. Outside the window (or
  with no summit coordinates, or on failure) the service returns nil and the packing
  list simply gets no weather-dependent items — deliberately not a fallback guess.
  Nothing in the UI currently tells the user why.
- **Setup required (not yet done):** `com.apple.developer.weatherkit` is in
  `mountaineer.entitlements`, but the App ID `com.angiebow.tldw.mountaineer` must also
  have WeatherKit enabled (Xcode → Signing & Capabilities → + Capability → WeatherKit,
  and/or developer.apple.com → Identifiers → App Services), and the provisioning profile
  refreshed; propagation can take up to ~30 minutes. Until then every request fails —
  confirmed on the simulator with `WDSJWTAuthenticatorServiceListener.Errors error 2`,
  which `WeatherService` logs under the `com.angiebow.tldw.mountaineer` subsystem so it
  can't be mistaken for "date out of range".
- **Unverified:** no real forecast has been received yet, so it's not confirmed that
  WeatherKit returns summit-appropriate temperatures for summit coordinates (the packing
  rule is `< 10°C`; a valley-floor temperature would rarely trigger it). Check this
  first once the capability is enabled.
- Fixed two latent bugs in the stub's plumbing rather than carrying them over: the stub
  assigned `forecast` 0.5s *after* returning, so `loadChecklist` always read nil on
  first load (weather items were never really generated); and the shared `forecast`
  property was never cleared between plans, and could be read by the wrong overlapping
  load. `WeatherService` is now a stateless `enum` (like `TrailRouteService`/
  `ElevationService`) whose `fetchForecast` returns the forecast directly.
- **Known, pre-existing:** `ChecklistService` merges newly generated template items
  into the saved checklist and never removes them, so a weather item added by one day's
  forecast stays even if a later forecast no longer calls for it. Harmless with the
  stub, more visible now that forecasts change.

## Point 9 — live-API verification of Points 2 and 6, and the bugs it found

Points 2 (OSM route) and 6 (elevation gain) shipped after build-and-launch checks only.
Running `TrailRouteService`/`ElevationService` against the real Overpass and Open-Topo-Data
APIs (macOS harness) confirmed the Overpass assumption (`out geom;` returns member-way
geometry for relations) but showed the numbers were materially wrong, contradicting the
"good enough approximation" claim made in Point 2:

- **Distance overstated up to 2x.** Ways are stored in arbitrary direction; joining one
  way's last point to the next's first added a straight "jump" as long as the whole next
  way whenever it was reversed, and a way listed twice was counted twice. Semeru measured
  42.2 km against 20.8 km of actual trail. Distance is now the sum of each unique way's own
  length, and the polyline is chained head-to-tail so it no longer draws those jumps.
- **Elevation gain overstated.** It summed rises in whatever direction the chain ran, so
  it depended on which end happened to be first and counted the way back down on
  there-and-back routes (Semeru 3,334 m). Gain is now the climb from the route's lower end
  to its highest point. Re-measured: Semeru 1,999 m, Rinjani/Senaru 3,750 m, Merbabu/Selo
  1,275 m (reference net climbs ~1,600 / ~3,100 / ~1,250 m; the first two run higher
  because the routes include intermediate dips, Merbabu matches closely).
- **Neighboring peaks' routes** (the search radius catches them, e.g. Timbanuh for
  Rinjani, Merapi for Merbabu) appeared as equal candidates, and a lone wrong route was
  auto-applied. Routes are now keyed by OSM relation id, ranked by closest approach to the
  summit, labelled "N km from summit" in the picker when over 1 km, and never auto-applied
  unless they reach the summit. A hard filter was tried and rejected: Andong's own routes
  sit 5-6.6 km from its gazetteer coordinate, overlapping the wrong-peak routes.
- **Transient failures were reported as "no route found."** Overpass throttles bursts of
  requests (observed: one failed query, one non-JSON response). The UI now says "Couldn't
  reach OpenStreetMap — try again" for request failures and keeps "no route found" for a
  genuinely empty answer.

**Curated coordinate audit (follow-up):** every one of the 60 hand-curated entries in
`MountainDatabase` was checked against OSM `natural=peak|volcano` nodes of the same name
within 40 km. 45 sit within 1.5 km of the OSM node; 6 were off by more:
- **Corrected** (OSM node carries the identical elevation, or is independently confirmed):
  Nanda Devi (6.7 km off), Mount Andong (6.8 km), Mount Binaiya (3.3 km), Mount Sibayak
  (2.6 km). Confirmed for Andong: its routes now pass 13 m and 164 m from the summit,
  where before they were 5.0 and 6.65 km away.
- **Left alone:** Mount Guntur (1.9 km) and Mount Prau (1.6 km) — their OSM nodes have no
  elevation to corroborate, and both have sub-peaks/plateaus that could explain a small
  offset.
- **Unverifiable by name match (9):** Latimojong, Fansipan, Huangshan, Annapurna, Katahdin,
  Kilimanjaro, Table Mountain, Mont Blanc, Aoraki Mount Cook — no same-named peak node
  found (naming/tagging differences), which is not evidence they're wrong.
- Not audited: the ~13.8k-entry GeoNames gazetteer (`world_mountains.txt`).

Still unverified against real data: WeatherKit (capability not yet enabled), and every UI
flow on a device.

## Point 10 — unit tests for the route/elevation/weather/readiness logic

- The project had no test target, and the route and elevation logic had already been wrong
  once (Point 9). Added a `mountaineerTests` unit-test target (Swift Testing, hosted in the
  app) with 28 tests: way chaining, distance, duplicate ways, gaps, closest approach to the
  summit; elevation gain (direction independence, there-and-back, noise floor) and
  downsampling; forecast-day matching (timezone offset, out-of-window rejection); and the
  existing `ReadinessCalculator` formulas and verdict boundaries.
- To make the logic testable it was pulled out of the network functions into `internal`
  pure functions: `TrailRouteService.buildRoute`, `ElevationService.climbGain`/`downsample`,
  `WeatherService.nearestDayIndex`. Behavior is unchanged.
- The tests were checked against the bugs they exist for: with the Point 9 bugs (and the
  forecast-window tolerance) temporarily reintroduced, five tests fail, one per bug.
- The target was added by editing `project.pbxproj` directly (validated with `plutil`,
  recognized by `xcodebuild -list`, and used by the existing `mountaineer` scheme).
- Run: `xcodebuild test -project mountaineer.xcodeproj -scheme mountaineer -destination
  'platform=iOS Simulator,name=iPhone 17 Pro'` (with `DEVELOPER_DIR` pointing at Xcode.app),
  or Cmd-U in Xcode.
- **Not covered:** the Overpass/Open-Topo-Data/WeatherKit network layers and response
  decoding, every SwiftUI view, and the Foundation Models tools. Those still rely on live
  checks and on-device testing.

## Point 11 — real home-screen widget (next hike)

- Not on the original list: `MountaineerWidget` was still Xcode's unmodified template ("My
  Widget", "This is an example widget", showing the time and a 😀), embedded in the app, and
  unable to read hike data at all — `HikeStore` wrote to the app's own Application Support, which
  a widget extension can't see.
- Now a "Next Hike" widget (small and medium): mountain name, days to go, date, and (medium)
  location, trail length, elevation gain and height, each shown only when known; an empty state
  when no hike is upcoming. Its timeline emits an entry now and one per midnight for 7 days, each
  picking its own upcoming hike, so it stays right without the app running.
- Storage moved into the App Group container (`group.com.angiebow.tldw.mountaineer`).
  `HikeStore` copies (never moves) an existing `hikePlans.json` across the first time the group
  is available, never overwrites a group file, and falls back to the old location if the group
  or the copy is unavailable, so existing hikes are never lost. Checked on the simulator: a
  seeded legacy file was copied byte-for-byte, the legacy copy stayed, and the app still listed
  the plan. Saving a plan now reloads the widget's timelines.
- Shared code lives in a new `Shared/` folder that is a member of both the app and widget
  targets (`HikePlan`, `HikeStore`, `Theme`; `RouteCoordinate` moved next to `HikePlan`, its
  CoreLocation accessor stayed in the app). Widget gained `MountaineerWidget.entitlements`.
- Found and fixed along the way: `HikesView` and `TrainingView` counted elapsed 24-hour periods
  from now, so a hike dated tomorrow but earlier in the day than the current time showed "Today"
  (seeded 9-day hike showed 8). Both now use `HikeStore.daysUntil` (calendar days), matching the
  widget and `WeatherService`.
- 10 new tests (migration and fallbacks, upcoming-hike selection, day counting); temporarily
  breaking the copy, the no-overwrite guard and the today-counts rule makes three of them fail.
- **Needs you, not done:** add the App Groups capability to the **MountaineerWidgetExtension**
  target in Xcode (Signing & Capabilities) so its App ID is registered and profiled; until then a
  device build of the widget fails signing (the simulator is fine). **Not verified:** I can't add
  a widget to a home screen or see it render from the CLI, so its layout, and that it updates
  after adding a hike, are unchecked.
- (The app/widget "primary hike" inconsistency noted here was fixed in Point 12.)

## Point 12 — one definition of "next hike" everywhere

- The app treated the earliest stored plan as the current hike in the Hikes, Inventory, Readiness
  and Navigation tabs, the four assistant tools and two Siri intents, so once a hike's date passed
  it stayed on top with a "Today" countdown, and the widget (Point 11) disagreed with the app.
- `HikeStore` now has two rules, both tested: `upcomingPlan` (soonest hike not yet past; a hike
  today counts; nil if none) and `primaryPlan` (the upcoming one, else the most recent, so a
  screen never goes blank). The four tabs use `primaryPlan`; "Other journeys" lists every other
  plan, past ones included, so nothing is hidden. The assistant tools and Siri use `upcomingPlan`
  and now say there's no upcoming hike instead of presenting a finished one as "next".
- Also fixes a fabricated Siri answer: with no plans at all, `PackingStatusIntent` and
  `HikeProgressIntent` read `nextPlan()`, which falls back to the hardcoded sample Rinjani plan, so
  Siri would list items "still to pack" for a hike that was never scheduled.
- Checked on the simulator: with a hike from 10 days ago stored alongside an upcoming one, the
  Hikes tab leads with the upcoming hike. 41 tests pass (3 new for the rule).
- Unchanged by design: `ContentView` still passes `nextPlan()`, which falls back to the sample plan
  when the user has no plans at all, so a brand-new install shows the sample hike as a demo.

## Point 13 — `getRoute` answers from the plan's real trail data

- `getRoute` gave summit coordinates plus "straight-line distance from the user's current
  location, roughly N hours of hiking at an average pace" (distance / 3.5 km/h). Hiking pace
  applies to the trail, not to reaching the trailhead, so someone in another city asking about
  a hike ~500 km away was told to expect ~140 hours. It also ignored the trail length and
  elevation gain the plan now stores (Points 2 and 6).
- It now reports the planned trail length and elevation gain with a Naismith's Rule time when
  both are known (says what's missing when only one is), the summit coordinates, and the
  distance from the user's current location as a straight-line figure explicitly labelled as not
  a trail distance or hiking time. Wording lives in `GetRouteTool.summary(for:straightLineKilometers:)`
  so it is testable; the tool uses the upcoming hike (Point 12).
- 6 tests (47 total); putting the old ETA back fails the regression test.
- Not changed: the Navigation tab's "ETA to Destination" tile still divides straight-line
  distance by 3.5 km/h. It's a live on-trail readout rather than an answer about a distant hike,
  but it has the same flaw when the user is far from the summit.

## Point 14 — Hikes/Readiness/Inventory UI changes (requested)

- **Assistant is a floating button on the Hikes tab.** The full-width assistant card at the top
  (Hikes tab) is replaced by a round button at the bottom right that opens the conversation as a
  half/full-height sheet (`AssistantChatView`); the button shows a spinner while a reply is being
  generated, so an answer that lands after the sheet is closed isn't invisible. The conversation and
  the half-typed draft are kept when the sheet is closed and reopened. Because the sheet would
  otherwise cover the "Confirm Hike" card that actually saves an assistant-staged hike, that card
  was extracted into `PendingHikeCard` and is shown both on the Hikes tab and inside the sheet;
  confirming is still a native button the model can't trigger.
- **Hero header removed from the Readiness and Inventory tabs** (kept on Hikes and Navigation). Their
  stat bars were positioned with a negative offset to overlap the hero, so that offset went too. The
  hero subtitles (difficulty and elevation gain on Readiness; hours and gain on Inventory) are no
  longer shown at the top of those tabs.
- **Readiness explainer.** An info button in the Readiness navigation bar, plus a "How it works" link
  at the Readiness Checks heading (which is below the fold), opens `ReadinessMethodsView`: one short
  card per method (SoCalHiker difficulty score and energy miles; the heart-rate-recovery step test;
  Naismith's Rule against the longest walk in Apple Health) with its thresholds, and a
  guidance-not-medical-advice note. Later trimmed at the user's request: the intro paragraph (which
  also said the three checks aren't combined into one score) was removed and each card cut to two
  short lines. The quoted numbers mirror `ReadinessCalculator` and must be changed together.
- Checked on the simulator (screenshots); not exercised by tapping, and the assistant itself needs a
  device with Apple Intelligence. Noticed, not changed: the Difficulty stat tile wraps a long value
  mid-word ("Moderat / e").

## Point 15 — real mountain photos on the Hikes tab

- The Hikes header can now show a real picture of the mountain. Priority: the user's own photo, then
  a Wikipedia article's lead photo, then a satellite image of the summit, then the old icon.
- **Wikipedia** (`HikePhotoService`): finds the article near the summit whose name *equals* the
  mountain's (or a known alias, e.g. "Hallasan" for "Halla Mountain"), requires a permissive licence
  (CC0, public domain, CC BY, CC BY-SA; NonCommercial and NoDerivatives rejected because the header
  crops and darkens the photo), and shows "Photo: author · licence" linking to the file page.
  Measured beforehand: an article with a lead photo exists for 55/60 curated peaks (91%) and 0/30
  obscure peaks; photos geotagged near a summit on Commons were not used, since they are often of
  something else (Rinjani near "Gunung Kondo", birds near "Tubu Halin"). Missing for the curated set:
  Prau, Andong, Latimojong, Sibayak, Yotei. Wikipedia throttles bursts (HTTP 429 seen), so it is one
  lookup per hike.
- **Satellite fallback:** `MKMapSnapshotter` with imagery configuration, downscaled to ~300 KB and
  captioned "Imagery © Apple Maps" (the snapshot also carries the Apple Maps mark in a corner, but the
  header crops it). Apple's attribution rules for snapshot imagery were not verified.
- **User photo:** `PhotosPicker` in Edit Hike (no photo-library permission needed), staged until Save,
  downscaled to 1600 px. Photo state lives in `HikePhotoStore` files, not on `HikePlan`, so a background
  fetch and the edit sheet's whole-plan Save can't overwrite each other and the widget is unaffected.
- **Bugs found by running it end to end (unit tests and a service-level probe had both passed):**
  (1) the photo task's key didn't change when saved plans loaded, so the lookup never started;
  (2) `ContentView` rebuilds the whole tab view on every scene activation and plan change, which
  cancelled the lookup 35 ms after it began, and the "already in flight" guard then blocked the
  rebuilt view from retrying. A lookup is now its own task that later callers join. Neither has a
  unit test (they need the view lifecycle); they were verified by launching the app and seeing photos
  appear unaided.
- Verified on the simulator: a Wikipedia photo (Merbabu) fetched with no seeding, the satellite fallback
  (Andong), and a user photo overriding a downloaded one with the credit dropped. 20 new tests (67 total).
- **Not verified:** the photo picker itself (can't be driven from the CLI), and behaviour offline.
- **Known limits:** obscure peaks get the top-down satellite image rather than a photo; the first view
  of a hike needs network, then the image is cached on disk. CC BY-SA credit is shown and linked;
  ShareAlike applies to adaptations, and cropping/darkening for display is a grey area to be comfortable
  with. Photos are not on the widget, the Navigation tab or "Other journeys" rows.

## Point 16 — Difficulty tile uses the calculation

- **Bug:** the Readiness tab's Difficulty tile displayed `HikePlan.difficulty`, a stored text field that
  is "To be assessed" for every hike created in the app (assistant confirm, Add a New Hike, the Siri
  intent), while the Trail Difficulty card below it showed the calculated result. They could disagree on
  one screen (tile "Moderate", card "210 Very Strenuous"), and long labels wrapped mid-word in the tile
  ("Moderat / e").
- **Fix:** `ReadinessCalculator.difficultySummary` gives the tile the same label and score the card shows
  (or "--" with "add length & gain" / "add trail length" / "add elevation gain" for what's missing).
  `StatTile` now shrinks long values to fit instead of breaking words and makes paired tiles the same
  height; a first version added a `Spacer` that made every tile on the Hikes, Inventory and Navigation
  tabs ~24 pt taller, so the bottom row is pinned by the value text absorbing spare height instead.
  Checked on the simulator across "Very Strenuous", "Moderately Strenuous" (longest), "Moderate", and the
  missing-data state; Hikes, Inventory and Navigation tiles measured back at their original height.
  3 new tests (70 total), including one that pins tile and card to each other.
- **Left as it was:** `HikePlan.difficulty` is still stored and still written as "To be assessed", but
  nothing displays it any more. Removing it means changing the saved-plan format that the widget also
  reads, so it was left alone.
- **Found, not changed (the user chose to fix only the tile):**
  1. *The scale runs out at 200.* Bands are the Shenandoah/SoCalHiker ones with an open top band, so real
     mountains all read "Very Strenuous": Andong ~72 (Moderate), Merbabu 210, Semeru 412, Rinjani via
     Senaru 552. Finer labels above 200 would be our own, not from the source.
  2. *One-way vs round trip.* The formula expects the whole distance walked. Route lengths are effectively
     one-way while elevation gain is the single climb, so treating length as a round trip would raise
     every score ~41% (Andong 72 -> 102, Moderate -> Moderately Strenuous). It needs a per-hike choice.

## Point 17 — trail length and elevation gain are fetched automatically

- Until now a hike's Length showed "--" until the user opened Edit Hike and tapped "Fetch from
  OpenStreetMap". Now the Hikes tab fills in the length itself: the **shortest OpenStreetMap route that
  reaches the summit** (within 1 km), then the **elevation gain** along it. The route name is kept
  (`HikePlan.routeName`, a new optional field; older saved plans still load) and shown on the Length tile
  ("5.8 / km via Grenden BC"). Tapping the tile's arrow opens `RouteChooserView` to switch to another route;
  choosing one replaces the length and recomputes the gain.
- "Reaches the summit" is a hard requirement for the automatic choice, not a tie-break: the search covers a
  radius, so Merbabu's results include Andong's 3.2 km route, which is shorter than any Merbabu route but is
  9.8 km from Merbabu's summit. If no route reaches the summit nothing is filled in.
- Safety rules (all unit-tested): a length or elevation gain the user typed is never overwritten by the
  automatic fetch; a completed "no route" answer is trusted for 30 days, a failed lookup is retried after
  10 minutes, a failed elevation lookup after an hour, a resolved one never (`TrailFetchStore`). Editing the
  length by hand in Edit Hike clears the route name, since the number no longer describes that route.
- Built the way `HikePhotoService` was after its bug: the lookup is its own task that later callers join,
  because `ContentView` rebuilds the tabs on every scene activation and plan change, which cancels anything
  tied to the view that started it.
- **Verified on the simulator** (fresh hike with length 0, gain 0, no route, launched with no hooks): about
  15 s later the plan held 5.8 km, 1564 m gain, "Gunung Merbabu (Grenden BC)" and 606 route points, and the
  tile read "5.8 / km via Grenden BC". The switch path was run through the same code the rows call:
  Thekelan BC, 6.1 km, 1494 m, 746 points. The chooser's layout was rendered with Merbabu's real route list
  injected (shortest first, checkmark on the current route, the far Merapi route excluded).
- **Not verified:** tapping the arrow or a row (can't be driven from the CLI); the chooser loading its list
  over the live network (two attempts were hidden behind the simulator's iCloud alert or not loaded within
  ~11 s, so it may be slow or be cancelled by a tab rebuild); behaviour offline.
- **Caveat with the chosen rule:** "shortest" can be a trailhead that few people use, and elevation gain differs
  by trailhead (Grenden 1564 m against Selo 1275 m), so it moves the difficulty score too. That is why the
  route is named on the tile and switchable.

## Point 18 — "Couldn't reach OpenStreetMap" in the route chooser

- **Report:** the route chooser (Point 17) showed "Couldn't reach OpenStreetMap. Try again in a moment."
- **Two causes, both found in the simulator log** (every Overpass failure used to collapse into that one
  message with nothing logged, so `TrailRouteService` now logs the real cause under its own category):
  1. *Cancellation.* The chooser's lookup was tied to its own task, and `ContentView` rebuilds the tab
     view on every scene activation and plan change, so the request was cancelled (`NSURLErrorCancelled`,
     -999) a moment after it started. The same lifecycle problem already fixed for photos and the
     automatic fetch, missed here.
  2. *Overpass timing out.* The first attempt returned HTTP 504 (its own 25 s timeout) and a retry then
     succeeded; the whole lookup took 30 s. With one attempt and no retry that was a failure.
- **Fixes:**
  - The search is its own task shared by the chooser and the automatic fetch (`routeCandidates`), so a
    cancelled caller no longer kills it, a second caller joins it, and the chooser never fires a second
    concurrent Overpass request.
  - Throttled or overloaded answers (HTTP 429/502/503/504, timeouts) are retried twice, after 3 s and 8 s.
  - The last good route list is kept on disk (`TrailRouteCacheStore`, keyed to the summit coordinates,
    30 days), so reopening the chooser after a relaunch is instant and works offline.
  - Messages say what happened (offline / OpenStreetMap busy / no route / couldn't reach) and the failure
    state has a "Try again" button instead of being a dead end. A view being torn down is no longer
    reported as a failure.
- **Verified in the simulator:** a lookup whose first caller is cancelled 50 ms in still delivers all
  10 routes to the second caller; 1 Overpass query; a third caller is served from memory; in a fresh
  process the same call took 0.0 s with 0 queries, from a 209 KB cache file. 10 new tests (97 total),
  including the previously untested Overpass response parsing and the status classification.
- **Not verified:** the sheet itself against the live network. The "open the sheet at launch" test hook is
  unreliable (the app rebuilds itself right after launch and SwiftUI doesn't always re-present a sheet that
  starts open), so the lookup was tested directly instead. Not exercised: the offline and busy messages, and
  tapping "Try again". If it still fails on a device, the log line under category `TrailRouteService`
  (Xcode console, or Console.app) now says why.

## Point 19 — hiking duration is estimated, and personalized from Health

- **Report:** "can't we calculate the hiking duration based on user HealthKit data". A new hike's Duration tile
  was always 0: nothing computed `HikePlan.durationHours` and Edit Hike has no duration field.
- **Decided with the user:** duration means total time on the trail, up and back; personalization scales the
  standard estimate by the user's own pace from past hikes.
- **How it works** (`DurationEstimator`, pure and tested):
  - Standard estimate = Naismith's Rule (the one the Readiness tab already uses) over the whole day: the trail
    length walked twice, the elevation gain climbed once. This assumes an out-and-back hike; a loop or a
    traverse would be shorter than it says.
  - Personalizing: for each of the user's walking and hiking workouts from the last year, Naismith's Rule
    predicts a time from the distance and ascent the workout recorded; actual time divided by that is how much
    slower or faster than the rule they are. The median ratio scales the estimate (median, so one odd workout
    doesn't move it; capped to 0.6x-2.0x).
  - Which workouts count: at least 3 km, 45 minutes and 100 m of recorded ascent, and a ratio between 0.4 and
    3.0 (outside that is a glitched or mislabelled workout). Workouts without distance or ascent are skipped.
    Fewer than 3 usable ones, or no Health access, gives the standard estimate and the tile says so.
- **UI:** the Duration tile shows whole hours with "hours · your pace" or "hours · standard pace", or "--" with
  what's missing ("add length & gain"). Tapping it explains the number, and offers "Connect Health" when Health
  hasn't been authorized (until now access was only requested from the Readiness tab).
- **Consistency:** the whole-hour figure is saved to `HikePlan.durationHours`, so the packing list, training
  text, assistant and Siri progress answer use the same number. It is saved only after Health has been read
  (otherwise the empty list would flip the stored value back and forth on every tab rebuild) and only when it
  differs, so the plan-changed rebuild it triggers ends there.
- **Verified:** 12 new tests (109 total): the standard formula, both median cases, outlier resistance, each
  exclusion rule, the cap, the 3-hike minimum, rounding. Simulator: the tile shows the standard estimate with
  Health unauthorized.
- **Not verified:** the HealthKit read itself. The simulator can't be authorized from the command line and has
  no workouts, so the query (distance from workout statistics, ascent from `HKMetadataKeyElevationAscended`) is
  compile-checked only. Real Apple Watch hiking workouts should carry both, but a workout logged another way
  may not and would be skipped. Also not exercised: tapping the tile and the Connect Health button.
- **Not changed:** the Readiness Endurance check still compares against one-way Naismith time, so its number
  differs from this tile's total time.

## Point 20 — the Hikes tab's Navigation tile opens the Navigation tab, framed on you and the summit

- **Report:** the Navigation tile on the Hikes tab did nothing when tapped (its arrow button had no action),
  and it should take the user to the Navigation tab with their current location and the mountain's summit.
- **Changes:**
  - `ContentView` now tracks the selected tab; the Navigation tile switches to the Navigation tab, which
    already opens on the same hike (both use the soonest upcoming hike). The selection lives outside the
    view that is rebuilt on every scene activation and plan change, so a rebuild no longer sends the user
    back to Hikes.
  - Tapping the tile asks for location access if it hasn't been asked yet (previously only an
    "Enable Location" button on the Navigation tab did).
  - The Navigation tab's map used to frame only the summit, with a 0.3° span, so the user's position was
    usually off screen. Once there is a location fix and a summit it now frames both (`MapFraming`, with
    padding and a 2 km minimum), once per hike so later location updates don't yank the camera while the
    user is looking around. A dashed straight line joins the user to the summit; the trail is still the
    solid line.
- **Verified:** 3 new tests (112 total) for the framing (both points inside with room around them, order
  doesn't matter, nearby points don't zoom to street level). In the simulator, with a simulated position in
  Jakarta and Merbabu as the hike, the Navigation tab framed both and the Distance tile read 420.4 km.
- **Not verified:** tapping the tile (the simulator can't tap from the command line, so the tab was opened
  with a temporary launch hook that has been removed); the location prompt appearing from the tile; and the
  dashed line and summit marker, which were below the visible part of the screen in my screenshot. The route
  is a straight line, not turn-by-turn directions.

## Point 21 — a slider at the top of the Hikes tab switches between hike plans

- **Report:** "make the hiking plans into slider at the top for user to switch between hike plans".
- **Change:** a horizontal row of chips (name + date) now sits at the top of the Hikes tab, shown whenever
  there's more than one hike. Tapping a chip makes everything below it — hero photo, title, Days Until
  Summit, all four stat tiles, Edit Hike Details — follow that hike instead. This also means switching
  triggers the same automatic trail-length/elevation and photo lookups as opening the app on that hike would.
  The existing "Other journeys" list further down (tap to jump straight to Edit) is unchanged and still there.
- **Under the hood:** `HikesView` already had a `primaryPlan` computed from `HikeStore` (soonest upcoming,
  else most recent); a new `selectedPlanID` plus `displayedPlan` (falls back to `primaryPlan` when nothing's
  picked, or the picked hike was deleted) replaced every other use of `primaryPlan` in the view, so the slider
  drives the whole tab rather than just a label.
- **Verified in the simulator:** with a second hike (Rinjani) added directly to the plans file, the chips
  showed both hikes with the current one highlighted; tapping the second chip switched the hero photo, title,
  location, Days Until Summit (7 → 27), Height (3145 → 3726) and Length (8.5 km trail → 19.9 km via Senaru,
  fetched live). Full suite still green (112 tests; this change added none, being pure view wiring).
- **Not verified:** the picker's own tap targets and scroll behavior, since the simulator can't be driven from
  the command line — a temporary launch hook stood in for the tap and was removed afterward.

## Point 22 — the plan switcher moved to the very top of every tab

- **Report:** "put the plan switcher at the most top pages for each tab".
- **Before:** the Hikes tab's slider (added in Point 21) was already the first thing on its page, but the
  equivalent picker on Readiness, Inventory and Navigation (which already existed independently on each —
  see Points about per-tab plan pickers) sat below that tab's hero/stat bar.
- **Change:** on Readiness, Inventory and Navigation, the picker now comes before everything else — above
  the hero header on Navigation, above the days/packed/ETA stat bar on the other two — matching the Hikes
  tab. Each tab still tracks its own selection independently (switching plans on Hikes doesn't change what
  Readiness or Inventory show); the user hasn't asked for that to be shared yet.
- **Verified:** full suite still green (112 tests; pure reordering, no logic changed). Simulator, with a
  second hike seeded directly into the plans file: screenshotted all four tabs (via a temporary launch hook
  to switch tabs, since the simulator can't tap) and confirmed the switcher sits at the top of each, above
  the hero/stat bar, with the current hike highlighted and both hikes named correctly.
- **Not changed:** the four tabs still don't share one selection — picking a hike on one tab doesn't carry
  over to the others. Say if that's wanted.

## Point 23 — the Navigation tab's hero is the live map, not a grey placeholder

- **Report:** "fill the wide section display under plan switcher with the map instead of current grey area".
- **Change:** the Navigation tab's top hero used to be the same decorative gradient-and-watermark-icon block
  every other tab has (with a generic mountain icon, unused since this tab has a real map). It's now the
  live, interactive map itself — same content that used to sit lower on the page (user position, the route
  or dashed straight line to the summit, the summit marker) — with the hike's name and location overlaid at
  the bottom the same way a real photo would be elsewhere. The separate, smaller map further down the page
  is gone; there's one map now, not two.
  - Found and fixed while checking this: Apple's map tiles carry their own required legal-attribution link
    (bottom-left), and it was getting covered by the ETA stat bar, which — like on the other tabs — overlapped
    the hero's bottom edge by design. That overlap is removed for this tab only; the stat bar now sits fully
    below the map so the attribution stays visible and tappable.
- **Verified in the simulator:** with a simulated position near the summit, the hero showed the real terrain,
  the blue user dot, a dashed line to the summit marker, and "D-Day Navigation / Central Java, Indonesia"
  overlaid — matching the Distance tile (2.0 km) and ETA (34 min). Re-checked with the fix applied that "Apple
  Maps Legal" is no longer clipped by the stat bar. Full suite still green (112 tests; no new ones — this is
  view restructuring, and the map's own logic was already covered).

## Point 24 — Other Journeys removed; Add a New Hike is now a floating button next to the assistant

- **Report:** "since we already got the plan switcher at the top of the Hikes tab, get rid of the Other
  Journey list at the bottom" and (mid-turn) "Put the add a new hike button next to the Chat Bot button".
- **Other Journeys:** removed. It listed every hike besides the displayed one, each tappable straight to
  Edit — now redundant with the top slider (Point 21), which already switches between hikes; getting to any
  hike's Edit sheet is a tap on the slider chip plus a tap on "Edit Hike Details" instead of one tap, in
  exchange for one less section on the page.
- **Add a New Hike:** was a full-width button at the bottom of the scrollable content, easy to lose track of
  once there's enough on the page to scroll past it. It's now a floating circular "+" button that sits next
  to the assistant's sparkle button, both pinned above the tab bar regardless of scroll position — same
  treatment, so it's reachable from anywhere on the page.
- **Verified:** full suite still green (112 tests; no logic changed, just which views are on screen).
  Simulator: Other Journeys confirmed gone with a second hike present (the slider is the only way to see it
  now); the "+" button sits beside the sparkle button above the tab bar and opens Add Hike.

## Point 25 — Tokopedia shopping links for items not yet acquired

- **Report:** "add Tokopedia e-commerce link to display related products for each item not yet acquired on
  the Inventory tab".
- **Found already in place:** tapping a missing item in "Items to acquire" already opened a "Find Item"
  screen with a "Where to buy" list of search links (`EcommerceNavigationView`), built from
  `ShoppingSource.general` — a list shared by every packing item and by the assistant's `findProduct` tool.
  It only had Amazon, REI and Backcountry, none local to Indonesia (where every hike in the app is).
- **Change:** added Tokopedia to `ShoppingSource.general`, first in the list (ahead of the international
  retailers), since it's the most likely place a user actually buys gear from. Being shared, it appears
  everywhere a missing item's shopping links show up — the Inventory tab's item list and the assistant's
  "where can I buy X" tool — with no separate wiring needed.
- **Verified:** 5 new tests (117 total): Tokopedia is present and first in the list; its link is
  `tokopedia.com/search` with the item name as the `q` parameter; it still builds a valid URL for an item
  name with punctuation ("Socks (multiple pairs)"); every generated packing item carries the same source list
  in the same order. Simulator: opened a missing item's "Find Item" screen and confirmed Tokopedia is listed
  first, above Amazon/REI/Backcountry, each reading "Search for '<item>'".
- **Not verified:** the link was not actually opened in Safari (no live network fetch performed), only its
  construction checked against Tokopedia's real search URL shape (`?q=<query>`).

- **Follow-up:** "i still cannot see the product. it should've been displayed under each product name on the
  inventory item list" — Point 25 as first built only put the Tokopedia link behind a tap-through to the
  separate "Find Item" screen, reached either from "Items to acquire" further down or by drilling in; it
  wasn't visible on the item itself. Each unpacked item in "Items by category" — the main checklist, where
  the item names actually are — now shows a "Find on Tokopedia" link directly under its name, no navigation
  required. Tapping the checkbox still toggles packed; the new link is its own tap target, not nested inside
  that toggle. Custom items the user adds (which start with no shopping sources of their own) now also get
  this link, falling back to the same shared Tokopedia source. The "Items to acquire" section and its
  multi-retailer "Find Item" screen are unchanged and still there for the fuller list of stores.
- **Re-verified:** same 117 tests (no new ones — this only changed how the existing link renders, not how
  it's built). Simulator: every item under "Items by category" (Hiking boots, Moisture-wicking shirt, Hiking
  pants or shorts, Socks, Warm layers, Hat and gloves, …) shows "Find on Tokopedia" directly beneath its name.

## Point 26 — "Add to Calendar" button on the Hikes tab's days-until-summit card

- **Report:** "for the counting down number in days on the Hikes tab, provide a button for user to have the
  option to add that agenda into Apple calendar".
- **Change:** the "Days Until Summit" card's icon is now a button (`calendar.badge.plus`). Tapping it asks
  for calendar access if not yet granted, then opens Apple's own event-edit screen
  (`EKEventEditViewController`, wrapped for SwiftUI) pre-filled for the hike — title "Hike: <name>", an
  all-day event on the hike's date (the date picker that sets it never collects a time, so the event
  doesn't invent one), location, and notes with whatever the plan knows (summit height, trail length,
  estimated duration). Nothing is saved until the user taps Save on that native screen, so they can edit
  or cancel first, and it ends up on whichever calendar/app (Apple Calendar, or another the user has set
  as default) they'd normally use. Declining access shows an alert with a straight line to Settings. Not
  offered for the unsaved demo plan shown when there are no real hikes yet.
- **Under the hood:** `CalendarService` (requests access, builds the unsaved `EKEvent`) and
  `CalendarEventEditView` (a thin `UIViewControllerRepresentable` around Apple's controller).
  `GlassStatBar` — shared by all four tabs' top stat card — gained an optional `onTap` that turns its icon
  into a button; every other tab leaves it nil and is unaffected.
  - Hit and fixed while wiring this: a ternary (`condition ? functionReference : nil`) passed inline as the
    `onTap` argument made the type-checker crash outright ("failed to produce diagnostic for expression").
    Rewritten as an explicit closure (`{ addToCalendar() }`) returned from a plain `guard`, which compiles
    cleanly — a Swift compiler limitation, not a logic bug.
  - Needed `INFOPLIST_KEY_NSCalendarsFullAccessUsageDescription` added to the app target's build settings
    (both Debug and Release) — iOS refuses calendar access without it.
- **Verified:** 2 new tests (119 total) for the one pure piece of this — the notes text includes only what
  the plan actually knows and omits the rest. Full build and suite green. In the simulator (with calendar
  access granted via `simctl privacy`), the system log confirms the access request completes successfully
  each time ("Access request result: 3", "completion handler with result: YES").
- **Not verified:** what the native event-edit screen actually looks like on screen. Screenshotting it hit
  two problems in turn: first, the same "`ContentView` rebuilds the whole tab view" issue documented for
  other features raced with my test trigger, tearing down the sheet mid-presentation; retried with a longer
  delay past that rebuild. Second, once past that, the simulator's recurring "Apple Account Verification"
  system alert (unrelated to this app, already a known nuisance in this environment) started covering the
  whole screen at every attempt and couldn't be dismissed from the command line. The event-edit screen
  itself is Apple's own, unmodified controller, so what's actually unverified is narrow: that it receives
  the right event and presents at all, which the flow leading up to it (access granted, sheet requested)
  does support.

## Point 27 — "already planned" calendar statement, and a Weather card

- **Report:** "also add statement whether that plan is already planned or not. also add new card to display
  weather on that hiking time." Clarified with the user: "planned" means already added to Apple Calendar
  (the Point 26 feature), not whether the hike's own details are filled in.
- **Calendar statement:** a line under the Days Until Summit card — "✓ Already in your calendar" (accent,
  filled checkmark) or "Not yet added to your calendar" (muted, empty circle). Checked without ever
  prompting for calendar access on its own: an undetermined/declined status just reads as not-yet-added.
  Re-checked when the calendar sheet closes (save, cancel, or delete all count, since any of them can
  change the answer) and when the app returns to the foreground (the user may have edited or deleted the
  event from the Calendar app itself).
- **Weather card:** new card between the calendar statement and the Height/Length tiles, showing the
  summit's forecast for the hike's date — temperature, conditions, rain chance, wind — from the WeatherKit
  lookup `InventoryView` already used for the packing list, now also read here. Three states: loading, a
  forecast, or a plain-language reason there isn't one (no summit coordinates yet, the date's passed, more
  than ~10 days out — WeatherKit's window — or just unavailable right now), never a blank space or an
  invented number.
- **Under the hood:** `CalendarService.isAlreadyAdded(_:)` checks the calendar for an event with the same
  title `makeEvent` would have given it (now a shared `CalendarService.title(for:)`, so the two can't drift
  apart and fail to recognize each other). `WeatherService.unavailableReason(forDate:hasCoordinates:)` is a
  new pure function so the card's message is exactly `WeatherService`'s own reasoning, not a second guess
  at it — its window constant (`maxDaysAheadToRequest`) was made internal instead of private so both read
  the same number.
- **Verified:** 5 new tests (124 total) — the unavailable-reason ordering (coordinates checked before the
  date window, past/too-far-out/in-window cases) and that `title(for:)` is what both `makeEvent` and
  `isAlreadyAdded` agree on. Simulator: the statement read "Not yet added…"; saved a real event directly via
  `EKEventStore` (bypassing the native edit screen, which the same environment issue from Point 26 still
  blocks screenshotting) and the statement flipped to "Already in your calendar" without restarting the app.
  The weather card showed "Forecast unavailable right now." for a hike with valid coordinates and a date in
  range — expected, since the WeatherKit capability still isn't enabled on the App ID (flagged since Point
  and unrelated to this card's own logic).
- **Left over:** a test event saved directly into the simulator's local calendar during verification
  couldn't be removed by the same route (a follow-up `EKEventStore.remove` call ran but didn't take) —
  harmless simulator-only data, not the user's real calendar and not part of the repo, so not chased further.

## Point 28 — typical conditions beyond WeatherKit's 10-day window (Open-Meteo climate normals)

- **Report:** "let's use that [WeatherKit]. is it possible to predict weather far in the future? if not
  let's look for other options?" then "use Apple WeatherKit for time close range, beyond that look for
  Open-Meteo?" — confirmed with research: no weather service can give a real forecast much past ~10-16
  days (WeatherKit's own window matches the app's existing `maxDaysAheadToRequest = 10`); WeatherKit does
  have an iOS 18+ climatology corner but it's thin on documentation and unverified, so — per the user's
  choice — Open-Meteo's free, no-key historical archive is used instead for the far-future case.
- **Change:** the Weather card now falls back, only once a live WeatherKit forecast has been ruled out
  specifically for being too far out (never for missing coordinates or a past date), to a "typical
  conditions" block: average high/low, how often it rained, and average wind, computed from the actual
  weather on that calendar date (± 3 days) across the last 15 years at the summit. Clearly distinguished
  from a real forecast — its own caption ("Typical for this time of year") and a line spelling out exactly
  what it is ("Average of the last 15 years on this date — not a forecast"), never just a bare number that
  could be mistaken for one.
- **Under the hood:** `ClimateNormalsService` queries Open-Meteo's `archive-api.open-meteo.com/v1/archive`
  (ERA5 reanalysis, 1940 onward, no API key) for 15 full calendar years in one request, then averages
  client-side over whichever sampled days fall within 3 days of the hike's month/day — a day-of-year
  distance that wraps correctly around the New Year (late December counts as close to early January).
  `WeatherService` gained a shared `daysAhead(of:)` helper so the "is this too far out" question is
  answered identically everywhere it's asked.
- **Verified:** 8 new tests (132 total) — the window matching (near, far, wraps around New Year), averaging
  only in-window days, the rainy-day percentage, missing/null values skipped rather than crashing, a missing
  wind array degrading gracefully. Simulator, against the real network: a hike 27 days out (Rinjani) showed
  "10°/3°, 48% rain, 8 km/h, Typical for this time of year, Average of the last 15 years…" — genuine
  Open-Meteo data. A hike 7 days out (Merbabu, within WeatherKit's window) correctly did *not* fall back to
  a climate normal, and still read "Forecast unavailable right now." (WeatherKit itself still isn't enabled).
- **Not changed:** WeatherKit itself still needs its capability turned on for the near-term forecast to ever
  return real data; nothing here works around that, and doesn't need to — Open-Meteo's archive needs no
  capability or key at all, so the far-future case already works today.

## Point 29 — WeatherKit is live

- **Resolved:** the JWT auth failure blocking every WeatherKit request (`WDSJWTAuthenticatorServiceListener.Errors`
  code 2, noted in Point 28) turned out to be exactly the common gotcha: WeatherKit was enabled under
  **Capabilities** on the App ID but not separately under **App Services** on developer.apple.com — both
  have to be on. Once the user enabled it there and refreshed the provisioning profile, the error was gone.
- **Verified:** simulator log shows a clean request/response (`Successfully built daily forecast`) and the
  Hikes tab's Weather card now shows a real forecast for Merbabu — 11°, Drizzle, 41% rain, 4 km/h — instead
  of "Forecast unavailable right now." No code changes were needed; `WeatherService` was already correct.
  This also means the packing list's weather-dependent items (rain jacket, insulated layers) now get real
  data to work from, not just the Weather card.

## Point 30 — Tokopedia links no longer leave the sort on the ad-influenced default

- **Report:** "the search on Tokopedia shouldn't be using 'Teratas' filter."
- **Investigated live** (Chrome, against tokopedia.com directly) rather than guessed from scraper blog
  posts: Tokopedia's sort dropdown only offers **Paling Sesuai** (default), **Ulasan**, **Terbaru**,
  **Harga Tertinggi**, **Harga Terendah** — there's no "Terlaris" (best-selling) option, and "Teratas"
  isn't a selectable filter at all. Tokopedia's own seller help center uses "Teratas" ("appearing at the
  top") to describe the effect of paid "TopAds" placement within the default Paling Sesuai sort — there's
  no query parameter that turns that off, only sorting by something else instead. Asked the user, who
  picked "Terlaris"; since that option doesn't actually exist on the live site, used **Ulasan**
  (most-reviewed, confirmed live to be `ob=5` by clicking it and reading the resulting URL) as the closest
  real proxy to "best-selling, not just paid placement."
- **Change:** `ShoppingSource` gained an optional extra query parameter (`extraQueryItemName`/`Value`,
  `nil` for everything else); Tokopedia's entry sets `ob=5`. Every Tokopedia link the app builds — the
  Inventory tab's inline "Find on Tokopedia" links and the "Find Item" screen — now opens already sorted
  by Ulasan instead of the default.
- **Verified:** 2 new tests (134 total) — Tokopedia's link carries `ob=5`; Amazon/REI/Backcountry links
  carry no extra parameter at all (locks in that the override is Tokopedia-only). Opened the app's exact
  generated URL live in Chrome and confirmed the sort dropdown reads "Ulasan", not "Paling Sesuai".

## Point 31 — edit button moved next to the hike name; remove a hike from Calendar

- **Report:** "put the edit button on Hikes tab to be on the right side of that hike plan name" and (mid-turn)
  "also provide a button to un-add a certain hiking plan from calendar."
- **Edit button:** was a full-width "Edit Hike Details" button below all the stat tiles. It's now a small
  pencil button directly beside the hike's name in the hero photo — `HeroHeader` gained an optional `onEdit`
  closure (nil everywhere else, so this doesn't affect any other use of the component, and there's only the
  one other use — none currently, since Navigation switched to its own live-map hero).
- **Remove from calendar:** the "already/not yet in your calendar" statement (Point 27) gets a "Remove" link
  next to it, shown only when the hike is actually in the calendar. Tapping it confirms first ("This removes
  the hike from your calendar. You can add it again anytime.") before deleting — `CalendarService` gained
  `removeEvents(for:)`, sharing the same event-matching logic `isAlreadyAdded` already used so the two can't
  disagree about what "the" event is. Deletes directly rather than reopening the native edit screen to
  delete it there, since confirmation already happened in the alert.
- **Verified:** full suite still green (134 tests; no new pure logic to test — this is UI wiring plus a thin
  EventKit call already exercised in Point 26/27's verification). Simulator: the pencil button now sits
  beside "Mount Merbabu" and opens Edit Hike; triggered the remove flow directly (bypassing the confirm
  alert, same reasoning as Point 26 — the native calendar UI still isn't screenshottable in this simulator)
  and confirmed the statement flipped from "Already in your calendar" back to "Not yet added" — this also
  cleaned up the leftover test event from Point 27's verification.

## Point 32 — Navigation tab snapshots now take a real photo, not a map render

- **Report:** "For snapshots feature on Navigation tab, it should've been for camera capture instead of map
  capture as it is now." The button was labeled "Add Snapshot" with a camera icon, but tapping it actually
  rendered the current map view (route + summit marker) into a flat image via `MapSnapshotService` —
  never opened the camera.
- **Change:** "Add Snapshot" is now **"Take a Photo"**, opens the device camera directly
  (`CameraCaptureView`, a `UIImagePickerController` wrapper — SwiftUI has no native camera-capture view),
  and saves whatever the user actually photographs. No longer depends on the map being loaded (the button
  was previously disabled until `currentRegion` was set; the camera doesn't need that at all, so the gate
  and the now-dead `currentRegion` state were removed along with it).
- **Under the hood:** `MapSnapshotService.swift` deleted outright (nothing else used it).
  `HikeSnapshotStore.save` now downscales and re-encodes via the same `HikePhotoService.normalizedJPEG`
  helper the hike-hero-photo feature uses, storing `.jpg` instead of a full-resolution `.png` — a real
  camera photo is much larger than a rendered map tile was. Guards `UIImagePickerController
  .isSourceTypeAvailable(.camera)` before presenting, so a device with no camera gets a plain message
  instead of a broken picker. Added `NSCameraUsageDescription` to the app target.
- **Verified:** full suite still green (134 tests; no new pure logic — this is a capture-mechanism swap,
  not new business logic). Simulator: confirmed the button is labeled "Take a Photo" and no longer disabled
  before the map loads; tapping it opens a real camera UI — this particular Simulator's Xcode version
  supports a simulated camera feed, so the picker actually appeared rather than being guarded off (the
  code comment assuming Simulators always report no camera was corrected once this was seen firsthand).
- **Not verified:** completing an actual capture and confirming the saved JPEG end-to-end — the simulated
  camera's shutter isn't something this session's tooling can tap. Worth a quick check on a device or by
  hand in the Simulator.

## Point 33 — fixed a real UI freeze while the far-future weather fallback loads

- **Report:** "user should be able to explore other menu buttons or tabs while weather forecast loading its
  content. not freezing it, as it is now." My first response to a similarly-worded question earlier
  attributed this to the simulator's unrelated "Apple Account Verification" popup — that popup is real and
  does happen, but the user was right that there was *also* a genuine freeze, and this correction tracks
  down and fixes the real one.
- **Root cause:** the project defaults every type to `@MainActor` (`SWIFT_DEFAULT_ACTOR_ISOLATION`). Point
  28's `ClimateNormalsService` (the "typical conditions" fallback for hikes more than ~10 days out — the
  common case, since hikes are often planned weeks ahead) was never marked otherwise, so its JSON decode of
  15 years of daily archive data, and `summarize`'s several-thousand `Calendar` computations over it, both
  ran synchronously on the main thread right after the network `await` returned — blocking every button and
  tab, not just the weather card, for however long that took.
- **Fix:** marked `ClimateNormalsService` `nonisolated`, so its network fetch, decode and summarizing all
  run off the main actor; only the final, tiny `ClimateNormal` result crosses back to the main-actor view.
  Alongside that: `isWithinWindow`/`dayOfYear` now reuse one passed-in `Calendar` instead of each
  constructing a fresh one (was happening thousands of times per fetch); the shared `DateFormatter` became
  a per-call local instance instead of a `static let`, since a formatter shared across concurrent
  background calls (now genuinely possible, unlike when everything serialized through the main actor)
  isn't documented as safe for that.
- **Verified:** full suite still green (134 tests; the fix is an isolation/threading change, not new logic,
  so no new tests needed — `summarize`'s existing tests call it directly and are unaffected by which thread
  it runs on). Simulator, with real timing instrumentation: `summarize` itself took 82 ms for a genuine
  15-year fetch (105 matching days) — a real, measurable amount of main-thread work it used to do, now
  done in the background instead. Separately confirmed a tab switch triggered while a climate-normal fetch
  was in flight completed immediately rather than queuing behind it.

## Point 34 — delete a saved trail photo

- **Report:** "give user option to delete snapshotted picture." There already was one — a long-press context
  menu on the gallery thumbnail — but it wasn't very discoverable, and deleted immediately with no
  confirmation.
- **Change:** the full-screen photo viewer now has a trash button next to the close button — the more
  obvious place to look for it once a photo is actually open. Both that and the existing long-press menu
  now go through one shared confirmation ("This can't be undone.") before anything is actually deleted,
  rather than the long-press path deleting instantly.
- **Verified:** full suite still green (134 tests; UI wiring, no new pure logic). Simulator, with a seeded
  test photo (real capture can't be scripted, same as Point 32): confirmed the trash button appears next to
  close in the full-screen viewer; confirmed the confirmation alert's trigger state gets set correctly, but
  screenshotting the alert itself was blocked by the same recurring simulator system popup as elsewhere this
  session — so instead verified the actual deletion directly (calling the same `deleteSnapshot` the
  confirmed alert calls): snapshot count went from 1 to 0, and the file was confirmed gone from disk.

## Point 35 — Siri kept showing a generic mountain list instead of resolving the one you named

- **Report:** "using siri command 'Schedule a hike with Mountaineer' still only offer limited amount of
  mountain," then, naming a specific peak: "Schedule a hike with Mountaineer to Semeru still only return to
  the same offer of limited mountain names," and — the direction to fix it in — "improve the siri speech
  recognition, only display mountains that similar to what user said" (rather than a fixed generic list).
- **Found a real, testable bug, not just a guess:** `MountainDatabase`'s fuzzy matching only treats a query
  as a confident, no-disambiguation-needed match above a 0.85 score. Normalizing "to Semeru" (rather than
  bare "Semeru") only scored ≈0.83 — a substring match, not the exact one it really is — because the
  leading connector word from the app's own Siri phrase (`"...to \(\.$mountain)"`) wasn't stripped the way
  "Mount "/"Gunung " already were. That's just under the confidence bar, which is exactly the
  "always shows a list instead of just using the mountain I said" symptom described. Confirmed directly:
  `MountainDatabase.bestMatch(for: "to Semeru")` scored 0.83 before this fix, 1.0 (exact) after.
- **Fix:** `normalize()` now strips leading "to "/"up "/"toward "/"towards " the same way it already strips
  mountain-name prefixes, so a connector word Siri hands back attached to the parameter doesn't drag an
  exact match's score down into fuzzy-match territory.
- **Also addressed** (from the "short pick-list" clarification): the AppShortcut phrases had the bare,
  parameter-less form ("Schedule a hike with Mountaineer") listed *first*, ahead of the versions with
  `\(\.$mountain)` — since the bare phrase is a valid prefix of the parameterized ones, a report of Siri
  falling back to a generic list even with a mountain named is consistent with the shorter phrase winning
  that prefix match. Reordered so the parameterized phrases come first and outnumber the bare ones, and
  added one more natural phrasing ("Schedule a hike to \(\.$mountain) with Mountaineer"). Separately,
  `popular` (what Siri offers when *nothing* was said to match against at all, so there's genuinely nothing
  to score "similar to what the user said" — that part of the request only applies once speech reaches
  `entities(matching:)`, which was already query-dependent) used to be the curated list's first 8 entries,
  which all happen to be Central Java — replaced with a hand-picked, geographically spread set so that
  fallback doesn't itself read as a narrow database.
- **Verified:** 6 new tests (140 total) — the connector-stripping fix confirmed directly for both "to" and
  "up" phrasings (score 1.0, not ≈0.83), a bare connector word alone still matches nothing, and `popular`
  now spans more than one region.
- **Not verified, and can't be from here:** whether Siri actually was the one attaching that connector word,
  and whether the phrase reordering changes what Siri's own classifier prefers — both are Apple's opaque,
  on-device NL layer, invisible to the Simulator and this environment's tooling entirely. The `normalize()`
  fix is real and tested regardless of the exact mechanism; the phrase changes are a well-motivated but
  unverified mitigation. Please test "Schedule a hike with Mountaineer to Semeru" again on your device —
  new App Shortcuts phrases sometimes take a moment (or a restart) to be picked up — and let me know if it
  still falls back to a list.

## Point 36 — show what Siri actually heard for the mountain name

- **Report:** "while the user speaking for Mountaineer app. display what speech is being recorded" —
  clarified: specifically what Siri heard for the mountain name in "Schedule a hike with Mountaineer",
  to help tell a recognition miss from a genuinely wrong match (following on from Point 35).
- **Change:** a hike created by Siri now shows a small "Heard: "..."" caption on the Hikes tab, under the
  calendar-status line — the raw text Siri resolved the mountain against, not just the name it matched to.
  Nothing shown for hikes created any other way.
- **Under the hood:** `MountainEntity` gained `heardAs`, set from the actual query string in
  `MountainEntityQuery.entities(matching:)` (nil for `suggestedEntities()`/re-resolving by id, where
  there's genuinely nothing said to report). `ScheduleHikeIntent` carries it onto the saved `HikePlan` as
  a new `siriHeardText` field, decoded the same backward-compatible way every other field added after this
  struct's first release is (`decodeIfPresent`, defaults to nil).
- **Found and fixed a real, separate, pre-existing bug while testing this:** two of the new tests failed
  intermittently — not because of anything new, but because `rankedMatches` sorted ties (two mountains
  scoring exactly the same) by `Dictionary` iteration order, which is randomized per process launch. A
  real case exists in the data: "Gunung Semen" (an unrelated 2945m peak) lists "Gunung Semeru" as one of
  its own gazetteer-sourced aliases, so "Semeru" scores an exact 1.0 tie against it *and* the real,
  curated Mount Semeru — correct about half the time, silently wrong the other half, entirely independent
  of Point 35's connector-word fix. Now broken deterministically: curated entries win ties over gazetteer
  ones, with alphabetical order as a final tiebreak so the result never depends on process state again.
- **Verified:** 3 new tests for this feature (`heardAs` plumbing) plus the tie-break fix, for 143 total.
  The tie-break fix specifically was run across 4 separate fresh `xcodebuild test` processes (each with
  its own random hash seed) to confirm it's genuinely deterministic now, not just lucky. Simulator: seeded
  a plan with `siriHeardText` set directly (real Siri voice can't be exercised outside a device) and
  confirmed "Heard: "to Semeru"" renders correctly under the calendar status line.

- **Follow-up fix:** while re-checking this after the user reported it was still happening, found the
  previous edit had itself added a phrase with the mountain name sandwiched between two required words
  ("Schedule a hike to \(\.$mountain) with Mountaineer") — the exact shape this same file's own comment
  already documented as tested and failing on-device ("...to $mountain with mountaineer... failed to
  extract unfamiliar/foreign mountain names at all"). Removed it; the phrase list now only has the
  trailing-parameter shapes already confirmed to work. Full suite still green (143 tests).
- **Still open:** the user reports the same symptom persists even after these fixes. `MountainDatabase`'s
  matching is now verified correct and deterministic by extensive testing — if Siri is still showing a
  generic list for "Semeru" or "Merbabu", the most likely explanations are (a) the device hasn't been
  rebuilt with this code yet, or (b) Siri's own speech-to-parameter binding isn't reaching
  `entities(matching:)` at all, which needs a live Console.app capture on-device to diagnose further —
  nothing else here is checkable from this environment.

## Point 37 — Cardio Recovery Test reads from Apple Health first

- **Report:** "for cardio recovery test, try retrieve from Apple health first, if not then prompt user to
  input it manually."
- **Change:** Apple Watch already runs this exact measurement automatically after many workouts —
  `HKQuantityTypeIdentifier.heartRateRecoveryOneMinute`, the drop in bpm one minute after exertion, which
  is precisely what this card's step test measures by hand. The Cardio Recovery Test card now checks for a
  reading from the last 30 days first; if there's one, it shows that directly ("From a workout in Apple
  Health, \<date>. \<n> bpm recovered · \<verdict>") with an "Enter a test manually instead" link for a
  fresh test. Only when there's nothing recent does it fall back to today's manual two-field entry — which
  also gained a "Use my Apple Health reading instead" link back, when applicable.
- **Under the hood:** `HealthService` reads the new type and fetches the most recent sample the same way
  it already fetches resting heart rate. `ReadinessCalculator.recoveryVerdict(forHRR:)` factors the
  existing verdict bands out of `heartRateRecovery(activeHeartRate:oneMinuteRestHeartRate:)` so a
  Health-sourced value (already the recovery number itself, no active/rest split to derive it from) reads
  into the same Ready/Borderline/Not Ready bands without duplicating the thresholds.
- **Verified:** 144 tests pass (1 new, for the extracted verdict bands). Simulator: HealthKit access can't
  be granted from the CLI (a standing limitation this session already hit for other Health features), so
  checked both branches concretely — confirmed the fallback renders the unchanged manual-entry form
  exactly as before when Health has nothing, then injected a fake 28bpm/2-days-ago reading directly and
  confirmed the Health-sourced view renders correctly ("28 bpm recovered · Borderline", dated, with the
  manual-entry escape hatch).
- **Not verified:** an actual live HealthKit read of `heartRateRecoveryOneMinute` end-to-end, and Apple
  Watch's own behavior recording it (not every workout gets one — it depends on the workout type and
  whether the user kept the watch on and stayed still for that minute). Worth a check on a real device
  with a qualifying recent workout.

## Point 38 — "no data yet" statement above the Cardio Recovery form

- **Report:** "if there are no data required for Cardio Recovery Test calculation, display that statement
  and on top of the form."
- **Change:** when neither Health nor a manual entry has a usable reading, the manual-entry card now leads
  with "No cardio recovery data yet — take the test below to get a result." above the instructions and the
  input fields, instead of just showing empty fields with no explanation. It disappears the moment there's
  a result to show (both fields filled in) — this only ever applies to the no-data state, not the
  Health-sourced card, which always has a value by the time it's shown.
- **Verified:** full suite still green (144 tests; pure UI wiring, no new logic to test — the condition is
  just the same optional check the result row already used). Simulator: confirmed the statement appears
  at the top of the card before anything is entered, above the step-test instructions.
