# Agentic Flow — Reference Architecture View

Same diagram shape as the generic "agent architecture" reference: Users, a frontend,
an agent runtime (agent + its framework), memory, a communication protocol, a tools
layer, and a model runtime. Two versions below: the overview (one box per role), then
a detailed version that expands every box into the real services behind it.

## 1. Overview

```mermaid
graph TB
    Users(["👥<br/>Users"])
    AIDev(["👥<br/>AI developers"])

    FEFramework["Frontend<br/>framework"]
    FEApp["Frontend<br/>application"]

    subgraph Runtime["Agent runtime"]
        direction TB
        Agent["◆◇<br/>Agent"]
        Framework["Agent development framework"]
        Agent --- Framework
    end

    subgraph Mem["Memory"]
        direction LR
        ShortTerm["Short-term<br/>memory"]
        LongTerm["Long-term<br/>memory"]
    end

    CommProto["Communication<br/>Protocol"]

    subgraph ToolsBox["Tools"]
        direction LR
        DB["🗄<br/>Databases"]
        APIs["⟨ ⟩<br/>APIs"]
        Svc["⬡<br/>Services"]
        Files["📄<br/>Files"]
    end

    subgraph ModelRT["Model runtime"]
        Model["◆<br/>AI model"]
    end

    Users <--> FEApp
    FEFramework <--> FEApp
    FEApp <--> Runtime
    AIDev --- Runtime

    Runtime <--> Mem
    Runtime -- "Inference<br/>requests" --> Model
    Model -- "Inference<br/>responses" --> Runtime
    CommProto <--> Runtime
    CommProto <--> ToolsBox

    style Runtime fill:#d9ead3,stroke:#6aa06f
    style Mem fill:#f4d9d9,stroke:#b06a6a
    style ToolsBox fill:#d3e0f0,stroke:#5f80ad
    style ModelRT fill:#f5e6c8,stroke:#b3944f
```

### What each box actually is

| Diagram box | In Mountaineer |
|---|---|
| Users | Someone planning a hike |
| Frontend framework | SwiftUI |
| Frontend application | `AssistantChatView` (in-app chat) **and** Siri, via "Hey Siri, Ask Mountaineer ..." — two surfaces, one agent behind both |
| AI developers | Whoever adds a new `Tool` conformance |
| Agent | `HikeAssistantService` |
| Agent development framework | Apple's **FoundationModels** framework (`LanguageModelSession`, the `Tool` protocol) |
| Short-term memory | The current chat's message history, held in one `LanguageModelSession` |
| Long-term memory | Persisted app data the agent reads back every time — `HikeStore`, `PendingHikeStore`, Health history — not conversation memory, but it gives the agent continuity across sessions |
| Communication Protocol | Native Swift `Tool` protocol conformance — no network hop, no MCP; the model calls a Swift function in-process |
| Databases | `MountainDatabase` (~60 curated peaks + ~13.8k-entry Indonesia gazetteer) |
| APIs | HealthKit (`HealthService`), CoreLocation (`LocationService`) |
| Services | `ReadinessCalculator`, `DurationEstimator`, `ChecklistService` |
| Files | `HikeStore`/`PendingHikeStore`'s JSON on disk, `ShoppingSource` links |
| Model runtime | Apple Intelligence's on-device model |
| AI model | `SystemLanguageModel.default` |

---

## 2. Detailed view — every service, same shape

The overview's "Tools" box is one color because from the agent's point of view it's
one undifferentiated layer. But most of those tools — and most of the app — exist
independent of the agent entirely: four tabs full of features that call these same
services directly, never going anywhere near `HikeAssistantService`. This version
keeps the identical zones (frontend / agent runtime / memory / tools / model runtime)
but expands each one to what it actually takes to deliver the whole app, and draws
the dotted lines showing which tab uses which service. Nodes marked 🤖 are the subset
also exposed to the agent as one of its 8 tools — everything else in the Tools zone is
frontend-only, never touched by the model.

```mermaid
graph TB
    Users(["👥 Users"])
    AIDev(["👥 AI developers"])

    subgraph FE["Frontend application (SwiftUI)"]
        direction LR
        Hikes["Hikes tab"]
        Readiness["Readiness tab"]
        Inventory["Inventory tab"]
        Nav["Navigation tab"]
        ChatUI["Assistant chat sheet"]
        Widget["Home Screen widget"]
    end

    subgraph SiriZone["Siri"]
        direction LR
        Agentic["'Ask Mountaineer ...'<br/>(agentic)"]
        LegacySiri["Schedule / Packing / Progress<br/>phrases (fixed grammar, no model)"]
    end

    subgraph Runtime["Agent runtime"]
        direction TB
        Agent["Agent<br/>HikeAssistantService"]
        Framework["Agent development framework<br/>Apple FoundationModels"]
        Agent --- Framework
    end

    subgraph ModelRT["Model runtime"]
        Model["AI model<br/>SystemLanguageModel"]
    end

    subgraph Mem["Memory"]
        direction TB
        ShortTerm["Short-term<br/>chat session history"]
        subgraph LongTerm["Long-term (persisted on disk)"]
            direction LR
            HikeStoreDB["HikeStore 🤖"]
            PendingDB["PendingHikeStore 🤖"]
            PhotoDB["HikePhotoStore"]
            SnapDB["HikeSnapshotStore"]
            CacheDB["TrailRouteCacheStore /<br/>TrailFetchStore"]
        end
    end

    CommProto["Communication Protocol<br/>Swift Tool conformance (agent) +<br/>HealthKit / EventKit / WeatherKit /<br/>CoreLocation / URLSession / UIKit (frontend)"]

    subgraph ToolsBox["Tools & services"]
        direction TB
        subgraph DataTools["Data & lookup"]
            direction LR
            MountainDB["MountainDatabase 🤖"]
        end
        subgraph DeviceTools["Device APIs"]
            direction LR
            HealthSvc["HealthService 🤖<br/>(HealthKit)"]
            LocSvc["LocationService 🤖<br/>(CoreLocation)"]
            CalSvc["CalendarService<br/>(EventKit)"]
            CamSvc["CameraCaptureView<br/>(UIImagePicker)"]
        end
        subgraph WebTools["Web services"]
            direction LR
            WeatherSvc["WeatherService<br/>(WeatherKit)"]
            ClimateSvc["ClimateNormalsService<br/>(Open-Meteo)"]
            TrailSvc["TrailRouteService<br/>(OSM/Overpass)"]
            ElevSvc["ElevationService<br/>(Open-Topo-Data)"]
            PhotoSvc["HikePhotoService<br/>(Wikipedia/Commons)"]
        end
        subgraph CalcTools["Calculators"]
            direction LR
            ReadiCalc["ReadinessCalculator 🤖"]
            DurCalc["DurationEstimator"]
            CheckSvc["ChecklistService 🤖"]
        end
        subgraph CommerceTools["Commerce"]
            direction LR
            ShopSvc["ShoppingSource 🤖<br/>(Tokopedia/Amazon/REI/Backcountry)"]
        end
    end

    Users <--> Hikes & Readiness & Inventory & Nav & ChatUI
    Users --> Widget
    Users <--> Agentic

    ChatUI <--> Runtime
    Agentic <--> Runtime
    LegacySiri -.->|"pattern match only"| HikeStoreDB

    AIDev --- Runtime

    Runtime <--> Mem
    Runtime -- "Inference requests" --> Model
    Model -- "Inference responses" --> Runtime
    Runtime <--> CommProto
    CommProto <--> ToolsBox

    Hikes -.-> WeatherSvc & ClimateSvc & TrailSvc & ElevSvc & PhotoSvc & CalSvc & DurCalc & HikeStoreDB
    Readiness -.-> ReadiCalc & HealthSvc
    Inventory -.-> CheckSvc & ShopSvc
    Nav -.-> LocSvc & CamSvc & TrailSvc & SnapDB
    Widget -.-> HikeStoreDB

    style Runtime fill:#d9ead3,stroke:#6aa06f
    style Mem fill:#f4d9d9,stroke:#b06a6a
    style ToolsBox fill:#d3e0f0,stroke:#5f80ad
    style ModelRT fill:#f5e6c8,stroke:#b3944f
    style SiriZone fill:#3a1f1f,stroke:#a55
```

### Reading the dotted lines

Solid arrows are the agent's path (frontend → agent runtime → model / memory /
tools). Dotted arrows are the frontend calling a service **directly**, with no agent,
no model, no tool-calling involved — this is most of the app:

| Tab | Calls directly (dotted) | Why |
|---|---|---|
| Hikes | Weather, climate normals, trail route, elevation, photo, calendar, duration estimator, HikeStore | Auto-fetches trail data/photo/weather on load, estimates duration, tracks calendar status — none of this waits for the user to ask an agent |
| Readiness | ReadinessCalculator, HealthService | Difficulty/cardio/endurance checks read Health and compute directly |
| Inventory | ChecklistService, ShoppingSource | Packing list generation and shopping links, no chat needed |
| Navigation | LocationService, camera, trail route, snapshot store | Live position, route line, photo capture |
| Widget | HikeStore | Reads the next plan for the Home Screen, on WidgetKit's own timeline — no agent, no chat, no view even loaded |

Eight of these services (🤖) are *also* wrapped as agent tools, so the same
`ReadinessCalculator` or `HealthService` gets called two ways depending on entry
point: directly by a tab's view code, or indirectly through the agent when the user
asks in free text ("am I ready for my next hike?"). The calculation itself never
duplicates — both paths call the same Swift function.

---

## The honest caveat

Everything from "Agent runtime" down (both versions) only exists at runtime with
Apple Intelligence available on real hardware. In the Simulator,
`SystemLanguageModel.default.availability` reports unavailable, so the agent, its
memory, and the model runtime never actually instantiate there. The frontend tabs and
their direct service calls (the dotted-line side of the detailed diagram) are the
parts that *are* verified — unit-tested at the service layer, and simulator-checked
at the UI layer throughout this project. The agent side is built and unit-tested at
the tool layer only; nothing about the model's own tool selection has been observed
running.
