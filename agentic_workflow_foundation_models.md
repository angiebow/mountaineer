# Agentic Workflow — Foundation Models Orchestration

Companion doc to `hiking_companion_project_summary.md` §12–13 ("Foundation Models" /
"Tool-Calling Concept"). That doc laid out the vision; this one maps it onto the
codebase as it actually exists today, and diagrams the proposed orchestration layer
concretely enough to build from.

---

## 1. Why this matters now

This session's work on Siri/App Intents surfaced exactly the brittleness the original
vision doc's tool-calling idea was meant to avoid:

- Apple's App Shortcuts phrase grammar needed a real verb, or the live intent
  classifier silently refused to recognize the phrase at all.
- `"...to $mountain with mountaineer"` (parameter sandwiched mid-phrase) failed to
  extract the mountain name; only a trailing slot worked reliably.
- The word **"schedule"** got hijacked by the system Calendar domain outright — the
  utterance never reached our app's intent.

Each of these is a symptom of the same root cause: **App Intents' declarative phrase
matching is a fixed grammar, not language understanding.** A Foundation Models
orchestrator sidesteps this — the model reads the transcribed sentence as free text and
decides what to do, rather than the OS trying to pattern-match it against a rigid
template ahead of time.

---

## 2. Architecture: today vs. proposed

```mermaid
graph TB
    subgraph Today["Today — declarative App Intents"]
        U1[User speech] --> S1[Siri speech-to-text]
        S1 --> G1["Fixed phrase grammar<br/>('Schedule a hike with mountaineer to $mountain')"]
        G1 -->|"pattern matches"| P1[ScheduleHikeIntent.perform]
        G1 -->|"pattern doesn't match"| F1["Falls through to a system domain<br/>(e.g. Calendar) or 'not supported'"]
        P1 --> R1[Single deterministic action]
    end
```

```mermaid
graph TB
    subgraph Proposed["Proposed — Foundation Models orchestrator"]
        U2[User speech or typed text] --> S2[Siri speech-to-text]
        S2 --> M2["LanguageModelSession<br/>(on-device Foundation Model)"]
        M2 -->|"reasons over free text,<br/>selects 1+ tools"| T2{Tool calls}
        T2 --> T2a[findMountain]
        T2 --> T2b[scheduleHike]
        T2 --> T2c[getHealthSummary]
        T2 --> T2d[checkReadiness]
        T2 --> T2e[generatePackingList]
        T2 --> T2f[getRoute]
        T2a & T2b & T2c & T2d & T2e & T2f --> M2
        M2 --> Resp["Natural-language response,<br/>grounded in tool results"]
    end
```

The key structural difference: today, **recognition and action are one fused step**
gated by phrase grammar. In the proposed design, **recognition (Siri dictation) and
orchestration (Foundation Model) are separated** — the model receives plain text and
decides which of our existing Swift services to call, in what order, and how many.

---

## 3. Tool catalog — mapping vision to real code

The original doc proposed tool names in the abstract (§13). Here's each one mapped to
the Swift it would actually wrap:

| Tool | Backing code | Input | Output |
|---|---|---|---|
| `findMountain` | `MountainDatabase.rankedMatches(for:)` | free-text mountain name (possibly garbled) | ranked `ScoredMountain` candidates (name, region, elevation, coordinates, confidence) |
| `scheduleHike` | `HikeStore.savePlan(_:)` | resolved mountain + date | saved `HikePlan`, confirmation text |
| `getHealthSummary` | `HealthService.fetchRecentActivity()` / `.activitySummary` | (none — reads current Health authorization state) | steps, active energy, distance, resting HR, recent workouts |
| `checkReadiness` | `ReadinessCalculator.difficulty` / `.heartRateRecovery` / `.naismithHours` | a `HikePlan` (+ manual HR test values, if doing the cardio check) | difficulty rating, HRR verdict, endurance verdict |
| `generatePackingList` | `HikePlan.generatePackingList(weather:)` via `ChecklistService.generateChecklist` | a `HikePlan` + `WeatherForecast` | categorized `[PackingItem]`, merged with any existing customizations |
| `getRoute` | `HikeNavigationView` geocode logic / stored `latitude`/`longitude` | a `HikePlan` | summit coordinates, distance/ETA from current location |
| `getHikingProgress` | `HikeStore.nextPlan()` + plan fields | (none) | days until, elevation gain, duration |
| `findProduct` *(not yet built)* | would wrap a shopping API, similar to `EcommerceNavigationView`'s existing per-item links | missing packing item | purchase links/options |

Everything except `findProduct` already exists as deterministic Swift — the Foundation
Model's job is purely **deciding which of these to call and in what order**, not
reimplementing their logic. This keeps the on-device model's job scoped to what a small
(~3B parameter) model is actually good at: intent classification and argument
extraction, not open-ended reasoning.

---

## 4. Concrete example — single-tool call

> "Schedule a hike to Merbabu this Friday"

```mermaid
sequenceDiagram
    actor User
    participant Siri
    participant FM as Foundation Model
    participant MD as MountainDatabase
    participant HS as HikeStore

    User->>Siri: "Schedule a hike to Merbabu this Friday"
    Siri->>FM: transcribed text
    FM->>FM: extract intent = schedule_hike,<br/>mountain = "Merbabu", date = next Friday
    FM->>MD: findMountain("Merbabu")
    MD-->>FM: Mount Merbabu (3145m, Central Java,<br/>confidence 1.0)
    FM->>User: "Schedule Mount Merbabu (3145m)<br/>in Central Java on Sep 12?"
    User->>FM: "Yes"
    FM->>HS: scheduleHike(mountain, date)
    HS-->>FM: saved
    FM->>User: "Done — added to your Hikes tab."
```

This is the same confirmation-before-save pattern `ScheduleHikeIntent.perform()`
already uses today — the difference is *how the mountain name and date get extracted
from the sentence* (model reasoning vs. phrase-grammar slot matching), not the
underlying safety behavior.

---

## 5. Concrete example — multi-tool orchestration

> "Am I ready for my next hike?"

This is the kind of request App Intents' declarative model can't express at all today
— it doesn't map onto one fixed phrase. A Foundation Models orchestrator can chain
several tools and synthesize a single answer:

```mermaid
sequenceDiagram
    actor User
    participant FM as Foundation Model
    participant HS as HikeStore
    participant Health as HealthService
    participant RC as ReadinessCalculator

    User->>FM: "Am I ready for my next hike?"
    FM->>HS: getHikingProgress()
    HS-->>FM: next plan = Mount Rinjani,<br/>11km, 2000m gain, in 6 days
    FM->>Health: getHealthSummary()
    Health-->>FM: longest recent walk = 2.5h,<br/>resting HR = 58bpm
    FM->>RC: checkReadiness(plan, healthData)
    RC-->>FM: Naismith estimate = 4.2h,<br/>longest walk (2.5h) < estimate → Not Ready
    FM->>User: "Your Rinjani hike needs about 4.2 hours<br/>of continuous effort, but your longest<br/>training walk so far is 2.5 hours.<br/>Consider a longer training walk this week."
    User->>FM: "Add a 4-hour training walk reminder for Saturday"
    Note over FM: (future tool: schedule_reminder)
```

The last turn illustrates the extensibility this design buys: adding a new capability
means adding a new `Tool`, not inventing a new App Shortcut phrase and hoping Siri's
classifier accepts it.

---

## 6. What actually changes in the codebase

| Layer | Today | Proposed |
|---|---|---|
| Entry point | `ScheduleHikeIntent`, `PackingStatusIntent`, `HikeProgressIntent` (fixed `AppIntent`s, one per phrase family) | A single intent (or in-app chat surface) that opens a `LanguageModelSession` and forwards the transcribed/typed text |
| Parameter extraction | Declarative `@Parameter` + `AppShortcut` phrase grammar | Model-driven extraction via `@Generable` structured output or tool-call arguments |
| Mountain matching | `MountainEntityQuery.entities(matching:)` called by the OS during phrase resolution | `findMountain` tool called by the model, same underlying `MountainDatabase` logic |
| Business logic (`HikeStore`, `ReadinessCalculator`, `ChecklistService`, `HealthService`) | Unchanged | Unchanged — wrapped as `Tool` conformances, not rewritten |
| Confirmation-before-save | `requestConfirmation` in `perform()` | Model asks for confirmation in natural language before calling the mutating tool |

The service layer built this session (`MountainDatabase`, `ReadinessCalculator`,
`HealthService`, `ChecklistService`, `HikeStore`) was already written as small, focused,
pure-ish functions — that shape is exactly what makes it easy to expose as
`Tool`-conforming types later without a rewrite.

---

## 7. Open questions (carried over from the vision doc's RQ1)

- **Where does the session live?** A dedicated in-app assistant surface (chat-style)
  gives the richest experience; wiring Foundation Models *inside* an `AppIntent.perform()`
  keeps the existing Siri entry points but is more constrained.
- **Structured output vs. free tool calling** — Apple's `@Generable` guided generation
  can force the model to return a typed struct (e.g. `{mountain: String, date: Date}`)
  which may be more reliable than open-ended tool-call reasoning for simple cases like
  `scheduleHike`, reserving full tool-calling for multi-step requests like the
  readiness example above.
- **Confirmation UX** — today's `requestConfirmation` is a system-provided dialog;
  a model-driven flow needs to reproduce that same "never mutate without the user
  seeing exactly what will happen" guarantee explicitly, since the model generates the
  confirmation text itself rather than the OS enforcing a fixed template.
- **On-device model limits** — good for intent classification, argument extraction, and
  orchestration over a small fixed tool set (this app's actual shape); not a
  replacement for the deterministic calculators (`ReadinessCalculator` etc.), which
  should stay as exact math the model merely calls, not something the model computes
  itself.
