# Hiking Companion iOS Implementation Plan (Updated)

## 1. Product Goal

Turn the concept in `hiking_companion_project_summary.md` into a practical SwiftUI app that supports the hiking lifecycle through three distinct phases:

**Readiness** (Several days before): HealthKit-informed training recommendations and calendar-based workout scheduling
**Inventory** (1 day before): Packing checklist with e-commerce navigation for missing items
**Navigation** (D-Day): MapKit, real-time trail data (Strava API), weather, progress metrics, and offline snapshot support

Integrated Apple ecosystem features:
- Siri natural-language hike scheduling
- WidgetKit at-a-glance readiness and inventory status
- Live Activity for hike-day progress
- Action Button for pause/resume on D-day

The prototype prioritizes these three phases with rule-based recommendations that degrade gracefully when APIs are unavailable or permissions are denied.

---

## 2. Current App Status

**Phase 1 ✅ Complete:**
- App shell with tab navigation
- [HikePlan](mountaineer/mountaineer/Models/HikePlan.swift) model with sample data
- [ContentView](mountaineer/mountaineer/ContentView.swift) with TabView
- [HomeView](mountaineer/mountaineer/Views/HomeView.swift) with hike summary

**Phase 2 ✅ In Progress:**
- [TrainingRecommendation](mountaineer/mountaineer/Models/TrainingRecommendation.swift) model with hike-aware logic
- [HealthService](mountaineer/mountaineer/Services/HealthService.swift) with graceful permission handling
- [TrainingView](mountaineer/mountaineer/Views/TrainingView.swift) with readiness summary and HealthKit auth
- [mountaineer.entitlements](mountaineer/mountaineer/mountaineer/mountaineer.entitlements) configured

---

## 3. App Architecture

### Directory Structure

```
mountaineer/mountaineer/
├── Models/
│   ├── HikePlan.swift                    ✅
│   ├── TrainingRecommendation.swift      ✅
│   ├── ChecklistItem.swift               (Phase 1)
│   ├── WorkoutSchedule.swift             (Phase 2)
│   ├── RouteProgress.swift               (Phase 4)
│   ├── WeatherCondition.swift            (Phase 3/4)
│   ├── TrailDataPoint.swift              (Phase 4)
│   └── OfflineSnapshot.swift             (Phase 4)
├── Services/
│   ├── HealthService.swift               ✅
│   ├── WeatherService.swift              (Phase 3)
│   ├── ChecklistService.swift            (Phase 3)
│   ├── StravaService.swift               (Phase 4)
│   ├── EcommerceService.swift            (Phase 3)
│   ├── MapService.swift                  (Phase 4)
│   ├── OfflineSnapshotService.swift      (Phase 4)
│   └── PersistenceService.swift          (Phase 3+)
├── ViewModels/
│   ├── ReadinessViewModel.swift          (Phase 2+)
│   ├── InventoryViewModel.swift          (Phase 3)
│   ├── NavigationViewModel.swift         (Phase 4)
│   └── SettingsViewModel.swift           (Phase 6)
├── Views/
│   ├── HomeView.swift                    ✅
│   ├── PlanView.swift                    ✅
│   ├── TrainingView.swift                ✅
│   ├── WorkoutScheduleView.swift         (Phase 2+)
│   ├── InventoryView.swift               (Phase 3)
│   ├── PackingChecklistView.swift        (Phase 3)
│   ├── EcommerceNavigationView.swift     (Phase 3)
│   ├── NavigationView.swift              (Phase 4)
│   ├── MapViewContainer.swift            (Phase 4)
│   ├── ProgressStatsView.swift           (Phase 4)
│   ├── WeatherForecastView.swift         (Phase 4)
│   ├── TrailDataView.swift               (Phase 4)
│   ├── OfflineSnapshotView.swift         (Phase 4)
│   ├── ContentView.swift                 ✅
│   ├── TabContainer.swift                (Phase 6)
│   └── SettingsView.swift                (Phase 6)
├── Utilities/
│   ├── Constants.swift                   (shared colors, strings)
│   ├── Extensions.swift                  (Array, Date, etc.)
│   └── Modifiers.swift                   (custom UI modifiers)
└── Resources/
    ├── mountaineerApp.swift              ✅
    ├── mountaineer.entitlements          ✅
    ├── Assets.xcassets                   (app icons, images)
    └── Localizable.strings               (i18n, future)
```

---

## 4. Three-Phase Architecture

### Phase 1: Foundation ✅ DONE

**Goal:** App shell and domain models

**Deliverables:**
- App entry point with TabView
- HikePlan model with sample data
- Basic navigation structure
- HomeView showing hike summary

---

### Phase 2: Readiness (Several days before)

**Goal:** Build the "several days before the hike" experience with training recommendations and calendar-based workout scheduling.

**Features**

**Training Recommendations**
- Personalized workout suggestions based on:
  - hike elevation gain
  - hike duration
  - difficulty level
  - days until hike
- Categories: cardio, leg strength, hiking-specific conditioning, recovery
- Rule-based logic for recommendation types

**HealthKit Integration**
- Request workout history and fitness data access (with graceful fallback)
- Show user's recent activity history as context
- Display activity trends (optional visualization)

**Workout Schedule**
- Calendar view showing suggested workout dates
- Visual indicators for completed vs. pending workouts
- Sync with device calendar (if authorized)

**UI implementation**

- `ReadinessView`: summary card + recommended training sections
- `WorkoutScheduleView`: calendar with upcoming workouts
- `HealthDataSummary`: activity history cards
- `TrainingRecommendation`: individual recommendation cards with icons and descriptions

**MVP decision**
Start with rule-based recommendations (no ML). If elevation >= 1500m, add climbing-specific prep. If hike > 6 hours, emphasize endurance. Days remaining adjust frequency suggestions (e.g., 2-3 sessions/week if 7+ days away, daily if < 3 days).

**Status:** In progress (training view works, needs calendar and HealthKit data display)

---

### Phase 3: Inventory (1 day before)

**Goal:** Support the "one day before the hike" experience with packing checklist and e-commerce navigation.

**Features**

**Packing Checklist**
- Generate personalized checklist based on:
  - hike duration
  - weather forecast (API-driven)
  - difficulty level
  - season
  - user-stored preferences
- Grouped by category:
  - navigation gear
  - safety gear
  - clothing
  - food and water
  - personal essentials
  - emergency items
  - weather-specific items
- Mark items as packed or missing
- Progress bar showing completion state

**E-commerce Navigation**
- For missing items, show:
  - category (backpack, shoes, jacket, etc.)
  - pre-defined suggested products
  - external links to shopping providers (e.g., Amazon, REI URLs)
- "Find item" feature that navigates to e-commerce results
- No direct checkout in MVP—app opens external links

**UI implementation**

- `InventoryView`: main tab with checklist sections
- `PackingChecklistView`: grouped checklist with checkmarks and progress
- `EcommerceNavigationView`: show missing items with shopping links
- `MissingItemCard`: display item category and where to buy

**MVP decision**
Use a pre-defined item database and simple rules (e.g., if forecast.precipitationChance > 60%, add rain jacket; if elevation > 2000m, add layers). For e-commerce, link to searchable URLs rather than implementing a full shopping API. Store user's previous checklists for faster setup on future hikes.

**Status:** Not started

---

### Phase 4: Navigation (D-Day)

**Goal:** Build the day-of-hike experience with live map, trail data, weather, and progress tracking.

**Features**

**Map and Navigation**
- MapKit display with preloaded route
- Current location tracking (with user permission)
- Route visualization and waypoints
- Distance markers and elevation profile

**Trail Data (Strava API)**
- Strava segment data for the route
- Elevation profile overlay
- Community activity on segments (optional)
- Pace trends for similar segments

**Weather Integration**
- Current conditions at trailhead
- Forecast for hike duration
- Alerts for hazardous weather
- Temperature and wind updates

**Progress Metrics**
- Current distance traveled
- Total distance and % complete
- Current elevation and elevation gain
- Estimated time to summit / finish
- Current pace and speed
- Time elapsed and time remaining

**Offline Snapshot**
- Download map tiles before hike
- Save trail data and weather snapshot
- Allows navigation without cellular/data

**UI implementation**

- `NavigationView`: main tab with map and stats
- `MapViewContainer`: MapKit with route overlay and current location
- `ProgressStatsView`: card showing distance, elevation, ETA, pace
- `WeatherForecastView`: current conditions and alerts
- `TrailDataView`: Strava segments and elevation
- `OfflineSnapshotView`: download button and status indicator

**MVP decision**
Start with a preloaded route and simulated location for testing. Real GPS tracking can use `CLLocationManager` for production. For offline snapshots, use MapKit snapshots and local cache. Strava data can be stubbed initially with example data; integrate Strava API later if authenticated.

**Status:** Not started

---

### Phase 5: Apple Ecosystem Integrations

**Goal:** Add native Apple platform features for seamless hike scheduling, quick status checks, and live progress tracking.

**5.1 Siri and Shortcuts**

Add Siri intents for common actions:

- "Schedule a hike to Rinjani on September 18" → creates new HikePlan with date
- "What should I bring tomorrow?" → shows today's packing status
- "How far am I from the summit?" → reads current progress stats
- "Start my hike" → begins live activity and location tracking

Integrate with Shortcuts app so users can build custom workflows.

**5.2 WidgetKit**

Build multiple widget sizes showing readiness and inventory status:

**Readiness Widget:**
- upcoming hike name and date
- training completion % (visual progress bar)
- next suggested workout

**Inventory Widget:**
- packing completion % (visual progress bar)
- number of missing items
- "Shop now" quick link

**Navigation Widget (lock screen):**
- current progress % and distance
- elevation and ETA
- weather alert (if applicable)

**5.3 Live Activity**

Implement live hike progress displayed on lock screen and dynamic island:

- real-time progress percentage (visual bar)
- current elevation and elevation gain
- estimated time to summit
- current pace and time elapsed
- weather alert icon (if applicable)
- Action buttons: "Pause" and "Resume" (pause stops location tracking)

**5.4 Action Button Integration**

On devices with Action Button (iPhone 16+):

- Hold Action Button to pause hike tracking
- Single press to log a photo/snapshot at current location
- Visual feedback confirms action

**Status:** Not started

---

### Phase 6: UX Polish and Testing

**Goal:** Make the app feel like a usable hiking assistant rather than just a prototype.

**Tasks**

- Finalize color system and mountain-themed branding
- Create reusable cards, list rows, and status chips
- Implement onboarding for first-time users
- Test with sample hikes and edge cases
- Validate automatic fallback when users deny HealthKit or location access
- Refactor for performance and accessibility

**Status:** Not started

---

## 5. API and Service Integrations

### Phase 2 (Readiness)
- **HealthKit**: read workouts, activity history (iOS 16+)
- Optional: Calendar API to sync suggested workouts

### Phase 3 (Inventory)
- **Weather API**: fetch forecast for hike location/date (e.g., OpenWeatherMap, WeatherKit)
- E-commerce links: pre-built URLs to Amazon, REI, or other retailers

### Phase 4 (Navigation)
- **MapKit**: native iOS maps, location tracking, route visualization
- **Strava API**: trail segments, elevation data, community activity (requires auth)
- **Weather API**: real-time updates during hike

### Offline Support
- **MapKit snapshots**: pre-download map tiles
- **Local cache**: store trail data, weather snapshot, previous hikes

---

## 6. Implementation Roadmap

### Sprint 1 ✅ DONE

- App shell + tab navigation
- HikePlan model and sample data
- HomeView with hike summary
- PlanView for hike details

### Sprint 2 ✅ DONE

- TrainingRecommendation model with hike-aware rules
- HealthService with permission flow
- TrainingView with readiness summary and HealthKit auth
- mountaineer.entitlements configuration

### Sprint 3 (NEXT)

- ChecklistService with predefined items by category
- InventoryViewModel
- InventoryView with packing checklist
- EcommerceNavigationView with shopping links
- Add weather forecast stub/API integration

### Sprint 4

- MapService and MapViewContainer (MapKit)
- RouteProgress model and NavigationViewModel
- ProgressStatsView with live metrics
- Simulated location tracking for testing
- OfflineSnapshotService and UI

### Sprint 5

- Strava API integration (trail data and segments)
- Weather forecast API
- Full offline snapshot (map tiles + data)
- Weather alerts and integration into Navigation view

### Sprint 6

- WidgetKit: Readiness and Inventory widgets
- Live Activity for hike-day progress
- Action Button support (iPhone 16+)
- Siri Shortcuts for common queries
- Settings view for user preferences

### Sprint 7

- Onboarding flow
- UX polish and theming
- Accessibility audit
- Performance optimization
- Testing and bug fixes

---

## 7. Recommended Technical Priorities

### Foundation (Phases 1–2)
- SwiftUI with MVVM structure ✅
- `HikePlan` and domain models ✅
- `HealthService` and HealthKit permission flow ✅

### Phase 3 (Inventory)
- `ChecklistService` with pre-defined items
- Weather forecast API (stub or real)
- E-commerce URL builder
- SwiftData for persistence

### Phase 4 (Navigation)
- `MapKit` with route overlay
- `CLLocationManager` for GPS
- Progress metrics and ETA calculation
- Offline snapshot download and storage

### Phase 5 (Apple Ecosystem)
- `WidgetKit` for readiness and inventory
- `Live Activity` for hike-day updates
- `Siri.Intents` for voice commands
- Action Button integration

### Lower priority for v2+
- Advanced ML-based recommendations
- Full Strava API integration
- Complex e-commerce search
- Detailed elevation gain/loss graphs
- Social sharing and post-hike reviews

---

## 8. Prototype Architecture Summary

The lo-fi prototype shows a three-phase linear journey that repeats for each hike:

```
[Several days before] → [1 day before] → [D-Day] → [Post-hike review]
    READINESS              INVENTORY        NAVIGATION
       ↓                      ↓                  ↓
  Train, prepare      Pack, acquire      Navigate, track
  (HealthKit)         (E-commerce)       (MapKit, Strava, Weather)
       ↓                      ↓                  ↓
  Calendar view       Checklist view     Map view + metrics
  HealthData cards    Shopping links     Trail data + weather
  Recommendations     Progress bar       Offline snapshot
```

Each phase has a dedicated tab, and Apple ecosystem features (Siri, Widgets, Live Activity, Action Button) enhance without replacing the core UI.

---

## 9. Next Immediate Steps

1. **Complete Phase 2 (Readiness)**: Add `WorkoutScheduleView` and calendar integration
2. **Implement Phase 3 (Inventory)**: Build `InventoryView` and `PackingChecklistView`
3. **Add weather API stub**: Integrate forecast into inventory and navigation views
4. **Implement Phase 4 (Navigation)**: Build map view and progress metrics
5. **Test full three-phase flow**: Create a sample hike and navigate from Readiness → Inventory → Navigation
