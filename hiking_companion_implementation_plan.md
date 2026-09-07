# Hiking Companion iOS Implementation Plan (Updated to match Lo-Fi Prototype)

## 1. Product Goal

Turn the concept in `hiking_companion_project_summary.md` into a practical SwiftUI app that supports the hiking lifecycle through four tabs, matching the lo-fi prototype exactly:

- **Hikes**: mountain overview, journey stats, add/select a hike
- **Readiness** (Several days before): HealthKit-retrieved data + a rule-based workout schedule counting down to D-Day
- **Inventory** (1 day before): pre-defined, rule-based packing checklist with e-commerce navigation for missing items
- **Navigation** (D-Day): MapKit route + WeatherKit-informed progress stats, with an optional social post on completion

System Experience (Apple ecosystem, wraps around all four tabs):
- Siri natural-language hike scheduling
- Apple Widget summarizing workout plan + things to bring
- Live Activity for hike-day progress (navigation, elevation, time to summit)
- Action Button to pause/resume hike tracking on D-Day

The prototype deliberately does **not** call for a Strava/trail-data integration or offline map tiles — those were in an earlier draft of this plan but are out of scope until the four core tabs and System Experience features above are solid.

---

## 2. Current App Status (verified against code, 2026-09-07)

**Tab shell — ✅ Complete, matches prototype 1:1**
- [ContentView](mountaineer/mountaineer/ContentView.swift) — 4-tab `TabView`: Hikes, Readiness, Inventory, Navigation
- [HikeStore](mountaineer/mountaineer/Services/HikeStore.swift) — shared-container-backed persistence (`UserDefaults` app group), used by both the app and Siri intents

**Hikes tab — ✅ Complete**
- [HikesView](mountaineer/mountaineer/Views/HikesView.swift) — mountain card, journey stats (elevation/duration), other-journeys list, "Add a New Hike" button (not yet wired to a creation flow)

**Readiness tab — 🟡 Partial**
- [TrainingView](mountaineer/mountaineer/Views/TrainingView.swift) + [TrainingRecommendation](mountaineer/mountaineer/Models/TrainingRecommendation.swift) — rule-based recommendations (endurance/legs/recovery/climbing-if-elevation≥1500m)
- [HealthService](mountaineer/mountaineer/Services/HealthService.swift) — HealthKit authorization flow only; no data is retrieved/displayed yet, so the "Retrieved Health Data" sticky note is not satisfied
- **Missing:** the prototype's "Suggested workout schedule till D-Day" — a Calendar-tied schedule of dated workouts, not a flat list. No `EventKit` usage exists yet.

**Inventory tab — ✅ Complete, matches prototype**
- [ChecklistService](mountaineer/mountaineer/Services/ChecklistService.swift) + [PackingItem](mountaineer/mountaineer/Models/PackingItem.swift) — pre-defined items by category, rule-based weather additions
- [InventoryView](mountaineer/mountaineer/Views/InventoryView.swift) — "My Backpack List" with category grouping and progress bar
- [EcommerceNavigationView](mountaineer/mountaineer/Views/EcommerceNavigationView.swift) — shopping links (Amazon/REI/Backcountry search URLs) for missing items

**Navigation tab — 🔴 Stub only**
- [HikeNavigationView](mountaineer/mountaineer/Views/HikeNavigationView.swift) — static placeholder rectangle labeled "MapKit route," hardcoded progress stats ("Not started"/"0 m"/"--"), non-functional snapshot button
- No `MapKit`, `CoreLocation`, or `WeatherKit` code exists anywhere in the project yet
- **Missing entirely:** the "Socmed API to post" sticky note — no social-sharing feature exists

**System Experience — 🟡 Partial**
- [HikeIntents](mountaineer/mountaineer/AppIntents/HikeIntents.swift) — ✅ Siri/Shortcuts: schedule a hike, check packing, check progress. Matches the prototype's example phrase almost verbatim.
- Apple Widget — 🔴 not started (no widget extension target)
- Live Activity — 🔴 not started (no `ActivityKit` usage)
- Action Button — 🔴 not started (no `AppIntent` with `.action` intent, no pause/resume state)

**Dead code to remove:**
- [HomeView.swift](mountaineer/mountaineer/Views/HomeView.swift) and [PlanView.swift](mountaineer/mountaineer/Views/PlanView.swift) are leftover from before the pivot to the 4-tab layout — neither is referenced by `ContentView` or anything else outside their own `#Preview`.

---

## 3. What Changed From the Previous Plan

The previous version of this document was written before the lo-fi prototype and drifted from it in three ways, now corrected:

1. **Dropped Strava/trail-data phase.** The prototype's Navigation tab only calls for MapKit (route/position) and WeatherKit (progress stats' weather context). Strava segments, community pace data, and full offline map-tile snapshots are not in the prototype — moved to a "Future / v2" backlog.
2. **Added Social Media API.** The prototype's D-Day sticky note explicitly says "MapKit & Socmed API to post" — a feature for sharing a hike update/completion. This was entirely absent from the old plan.
3. **Split "training recommendations" into two features.** The old plan treated Readiness as one flat recommendation list. The prototype draws two distinct boxes: "Retrieved Health Data" (HealthKit) and "Suggested workout schedule till D-Day" (Calendar + a rule-based definition of *which* workout to suggest on *which* day). The scheduling piece needs its own model and view.
4. **Reprioritized Apple ecosystem features.** The prototype's "System Experience" column puts Siri, Widget, Live Activity, and Action Button on equal footing — they are not deferred polish, they're core to the pitch. Sprint order below moves Widget/Live Activity/Action Button up, ahead of weather/navigation polish.

---

## 4. Phase Plan (aligned to prototype)

### Phase 1: Hikes tab — ✅ DONE
Mountain card, journey stats, hike list. Remaining: wire "Add a New Hike" to a real creation form (currently a no-op button; Siri's `ScheduleHikeIntent` is the only way to add a hike today).

### Phase 2: Readiness tab — 🟡 IN PROGRESS

**Done:** rule-based recommendation cards, HealthKit permission request.

**Remaining, to match the prototype's two boxes:**

*Retrieved Health Data*
- Extend `HealthService` to actually query `HKWorkoutType` / activity summaries after authorization, not just request permission
- Surface a small summary (recent workout count, last activity date) in `TrainingView`

*Suggested workout schedule till D-Day*
- New `WorkoutScheduleItem` model: a dated, typed workout (cardio/legs/recovery/climbing) between today and the hike date
- Rule-based schedule generator (the prototype's open question — "Rules to decide which workout to suggest?"): e.g. 7+ days out → 2-3 sessions/week mixed cardio+strength; 3-6 days out → daily light sessions; final 1-2 days → rest/taper only
- `EventKit` integration to optionally write these as calendar events (prototype explicitly labels this box "Calendar")
- New schedule view (list or calendar strip) replacing the flat recommendation list, showing dates counting down to D-Day

### Phase 3: Inventory tab — ✅ DONE
No changes needed; already matches the prototype's "My Backpack List" + "Pre-defined Suggested Items" + e-commerce navigation.

### Phase 4: Navigation tab — 🔴 NOT STARTED (re-scoped, Strava removed)

**MapKit**
- Replace `mapPlaceholder` with a real `Map` view (MapKit + `CoreLocation`), showing route and current position
- Distance/elevation progress markers

**WeatherKit** (replaces the old generic "Weather API" stub decision)
- Replace `WeatherService`'s hardcoded stub with real `WeatherKit` calls
- Feed conditions into both the Inventory weather-dependent items *and* the Navigation progress stats, per the prototype's WeatherKit label on this tab

**Progress Stats**
- Replace hardcoded "Not started"/"0 m"/"--" with live values derived from location + elevation + time elapsed

**Social sharing (new — from the "Socmed API to post" sticky note)**
- After a hike (or on the existing "Add Snapshot" action), offer an explicit, user-confirmed share of a progress summary via a social API or `UIActivityViewController` share sheet as an MVP substitute
- Per the project's own privacy principles: never auto-post, always require confirmation

### Phase 5: System Experience (Apple ecosystem) — reprioritized

- **Siri — ✅ DONE.** `ScheduleHikeIntent`, `PackingStatusIntent`, `HikeProgressIntent` all exist and are exposed via `MountaineerShortcuts`.
- **Apple Widget — next up.** Per the prototype: organize the workout plan + things-to-bring into a widget. Needs a new Widget Extension target; can reuse `HikeStore`'s app-group `UserDefaults` for data sharing (already configured in `mountaineer.entitlements`).
- **Live Activity — after Widget.** Needs Navigation tab's progress stats to be real first (Phase 4), since the prototype's Live Activity mock shows progress %, elevation, and ETA to summit.
- **Action Button — after Live Activity.** Pause/resume needs a live hike-tracking state to pause/resume; blocked on Phase 4's location tracking.

### Cleanup (do anytime, low risk)
- Delete `HomeView.swift` and `PlanView.swift` (dead code, unreferenced outside their own previews)

---

## 5. Feature Priority (revised)

| Priority | Feature | Reason |
|---|---|---|
| P0 | Real MapKit route + location on Navigation tab | Currently a static placeholder; this is the whole D-Day tab |
| P0 | WeatherKit integration | Prototype explicitly labels Navigation tab with WeatherKit; also unblocks real weather-dependent packing items |
| P0 | Workout schedule + Calendar (Readiness) | Prototype draws this as a distinct box, not implemented at all today |
| P1 | Retrieved Health Data display | HealthKit auth exists but nothing is shown to the user yet |
| P1 | Apple Widget | Called out as core System Experience, not deferred polish |
| P1 | "Add a New Hike" creation flow | Currently only Siri can create a hike; the in-app button is a no-op |
| P2 | Live Activity | Depends on real Navigation progress data first |
| P2 | Action Button (pause/resume) | Depends on live hike-tracking state first |
| P2 | Social Media sharing on D-Day | New requirement from the prototype; needs confirmation-gated UX per privacy principles |
| Backlog / v2 | Strava trail-data integration | Not present in the prototype; removed from active scope |
| Backlog / v2 | Offline map-tile snapshots | Not present in the prototype; "Add Snapshot" button can stay a simple photo/point capture instead |

---

## 6. Next Immediate Steps

1. Delete `HomeView.swift` / `PlanView.swift` (dead code)
2. Build the Readiness workout schedule: `WorkoutScheduleItem` model + rule-based generator + schedule view, replacing the flat recommendation list
3. Wire `HealthService` to actually fetch and display recent activity, not just request permission
4. Replace the Navigation tab's map placeholder with real MapKit + CoreLocation
5. Replace `WeatherService`'s stub with real WeatherKit, and reuse it for both Inventory and Navigation
6. Prototype an Apple Widget (workout + backpack summary) once the app-group data it reads is stable
