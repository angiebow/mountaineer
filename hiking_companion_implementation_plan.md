# Hiking Companion iOS Implementation Plan

## 1. Product Goal

Turn the concept in `hiking_companion_project_summary.md` into a practical SwiftUI app that supports the hiking lifecycle:

- several days before the hike: training and readiness guidance
- one day before the hike: packing checklist and shopping support
- on hike day: map navigation, progress tracking, and live updates

The initial app should focus on an MVP that is realistic for a student or prototype project while leaving room for future Siri, widget, and Apple ecosystem integrations.

---

## 2. Current App Status

The current project is a minimal SwiftUI app with:

- [mountaineer/mountaineer/mountaineerApp.swift](mountaineer/mountaineer/mountaineerApp.swift)
- [mountaineer/mountaineer/ContentView.swift](mountaineer/mountaineer/ContentView.swift)

At this stage, the app has no data model, no navigation flow, and no platform integrations. The plan below fills that gap.

---

## 3. Recommended App Structure

### Core app architecture

Use a simple SwiftUI + ViewModel architecture.

- `Models/`
  - `HikePlan`
  - `ChecklistItem`
  - `TrainingRecommendation`
  - `RouteProgress`
  - `WeatherCondition`
  - `ShoppingSuggestion`
- `Services/`
  - `HealthService` (HealthKit)
  - `WeatherService`
  - `MapService`
  - `ShoppingService`
  - `PersistenceService`
- `ViewModels/`
  - `HikePlannerViewModel`
  - `PackingViewModel`
  - `HikeProgressViewModel`
- `Views/`
  - `HomeView`
  - `PlanView`
  - `TrainingView`
  - `PackingView`
  - `MapView`
  - `ProgressView`

### Data persistence

For the MVP, use `@AppStorage` for simple preferences and `SwiftData` for hike records, packing items, and route data.

This allows the user to:

- save multiple hikes
- store an upcoming hike plan
- persist checklist state
- keep route and progress information across app launches

---

## 4. Implementation Phases

### Phase 1: App foundation and data modeling

#### Goal
Build the basic app shell and data model so every later feature has a stable foundation.

#### Tasks

1. Replace the default `ContentView` with a tab-based or navigation-based home screen.
2. Define the primary domain models:
   - `HikePlan`
   - `TrailInfo`
   - `ChecklistItem`
   - `TrainingPlan`
   - `HikeProgress`
3. Add mock seed data for sample hikes.
4. Set up persistence layer.
5. Create navigation structure for:
   - Home
   - Training
   - Packing
   - Hike Day

#### Suggested screen flow

- Home screen: next hike summary, progress state, CTA buttons
- Plan screen: hike title, location, date, difficulty, terrain info
- Training screen: preparation tasks and health readiness tips
- Packing screen: checklist items + missing item suggestions
- Progress screen: map, elevation, route progress, ETA

---

### Phase 2: Pre-hike planning and training guidance

#### Goal
Add the “several days before the hike” experience.

#### Features

- Create hike plan from manual input
- Display date, location, difficulty, and duration
- Suggest a workout plan:
  - cardio
  - leg strength
  - hiking-specific conditioning
  - recovery
- Optionally use HealthKit data if authorized:
  - activity history
  - workouts
  - heart-rate metrics
  - fitness trend data

#### UI implementation

- `TrainingView` with cards for each workout category
- `ReadinessSummary` showing whether conditions are adequate
- Optional `HealthKit` integration toggle for user permission

#### MVP decision
For version 1, use rule-based recommendation logic instead of advanced ML. For example:

- long hike + high elevation => more endurance and leg-strength recommendations
- rainy weather => add warm layers and weatherproof gear

---

### Phase 3: Packing checklist and shopping support

#### Goal
Support the “one day before the hike” experience.

#### Features

- Generate a personalized packing checklist based on:
  - hike duration
  - weather conditions
  - difficulty level
  - season
  - user preferences
- Mark items as packed / missing
- Suggest items to buy when missing
- Show product/source suggestions from a shopping API or stubbed provider

#### Example checklist categories

- navigation gear
- safety gear
- clothing
- food and water
- personal essentials
- emergency items

#### UI implementation

- `PackingView` with grouped sections
- `ChecklistItemRow` with toggle states
- `MissingItemCard` for recommended purchases

#### MVP decision
Do not build a full e-commerce checkout flow in v1. Instead, use a simple “find item” feature that shows product categories or external links.

---

### Phase 4: Navigation and hike-day live progress

#### Goal
Build the day-of-hike experience.

#### Features

- display a map view using `MapKit`
- show route progress and current position
- display distance remaining and elevation data
- show ETA to summit and estimated time to finish
- show trail status summaries

#### Data model

- `RouteProgress`
  - currentDistance
  - totalDistance
  - elevationGain
  - currentElevation
  - timeRemaining
  - etaToSummit

#### UI implementation

- `MapView` with route overlay
- `ProgressHeader` card with status summary
- `MetricsGrid` for distance/elevation/pace
- `LiveActivity`-style compact summary view for app glanceability

#### MVP decision
The map can show a user’s current location and a preloaded route. Real-time GPS and full route tracking can be added after the core flow works.

---

### Phase 5: Apple ecosystem integrations

#### Goal
Bring the app closer to the concept document without requiring a full production system.

#### 5.1 Siri integration

Add a lightweight Siri Intent/Shortcut layer for common actions such as:

- “Schedule a hike to Rinjani on September 18”
- “What should I bring tomorrow?”
- “How far am I from the summit?”

This should be treated as a future-facing feature and not the foundation of v1.

#### 5.2 WidgetKit

Build an upcoming hike widget that shows:

- hike title
- date
- training completion state
- packing completion state

#### 5.3 Live Activity

Implement a live hike progress summary showing:

- progress percent
- elevation
- ETA
- status text

This is ideal for the D-Day experience and fits the concept document well.

---

### Phase 6: UX polish and testing

#### Goal
Make the app feel like a usable hiking assistant rather than just a prototype.

#### Tasks

- finalize color system and mountain-themed branding
- create reusable cards, list rows, and status chips
- implement onboarding for first-time users
- test with sample hikes and edge cases
- validate automatic fallback when users deny HealthKit or location access

---

## 5. Suggested MVP Scope

If the goal is to deliver a realistic first release, the MVP should include:

1. Create and save a hike plan
2. Show a training recommendations view
3. Generate a packing checklist
4. Mark items as packed or missing
5. Add a map and route progress screen
6. Display a compact live progress card

The full Siri, widget, and shopping integration can be deferred to a second iteration.

---

## 6. Example Implementation Sequence

### Sprint 1

- app shell + tab view
- hike model and seed data
- Home screen

### Sprint 2

- training recommendations
- HealthKit access flow
- packing checklist

### Sprint 3

- MapKit route view
- progress card and ETA logic
- persistence for hike state

### Sprint 4

- widget + live activity prototype
- Siri shortcut prototype
- UX polish

---

## 7. Recommended Technical Priorities

### Highest priority

- SwiftUI architecture
- `MapKit`
- `HealthKit`
- `SwiftData`
- `WidgetKit` and `Live Activity` after core screens are stable

### Lower priority for later

- AI-generated recommendations
- advanced e-commerce search
- social media integration
- complex voice command orchestration

---

## 8. Practical Recommendation

The strongest path is to build the app in layers:

1. first, the hike planning and checklist flow
2. next, the hike-day progress experience
3. then, HealthKit, widgets, and Siri

This approach keeps the app usable early while staying faithful to the concept document.

---

## 9. Next Step

Implement the first milestone in code:

- a `HomeView`
- a `HikePlan` model
- a `TrainingView`
- a `PackingView`
- a `ProgressView`

Then connect these screens to a small set of mock data and persist the user’s next hike.
