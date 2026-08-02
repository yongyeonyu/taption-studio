# Taption Architecture Guide

*Official Architecture and Refactoring Guide*

## Document Set

Read only the document needed for the current task.

- [01_ARCHITECTURE.md](01_ARCHITECTURE.md): system architecture and engine
  boundaries
- [02_FEATURE_SPEC.md](02_FEATURE_SPEC.md): feature ownership and development
  rules
- `03_SWIFT_PACKAGE_GUIDE.md`: planned engine packaging rules
- `04_AI_PIPELINE.md`: planned Whisper, Apple Intelligence, and Chatterbox
  pipeline
- `05_STORYBOARD_SPEC.md`: planned storyboard design
- `06_PUBLISHING_SPEC.md`: planned translation, YouTube, and export design

Planned documents are created only when their scope is approved. Current source
owners and focused tests remain in
[CODEMAP.md](docs/project_reference/CODEMAP.md), and repository-wide workflow
rules remain in [AGENTS.md](AGENTS.md).

## Purpose

Define the long-term architecture so future features can be added without
increasing coupling.

## Core Principles

- Preserve frame accuracy and subtitle timing.
- Separate ownership, not just files.
- UI depends on Feature Stores.
- Feature Stores depend on Engine.
- Engine never depends on UI.
- Stable engines become Swift Packages.
- Only stable APIs may eventually become XCFrameworks.

## Target Architecture

```text
TaptionApp
 └─ AppCoordinator
     └─ EditorSession
         ├─ PlaybackFeature
         ├─ TimelineFeature
         ├─ SubtitleFeature
         ├─ ScriptFeature
         ├─ RecordingFeature
         ├─ VoiceGenerationFeature
         ├─ VoiceTimingFeature
         ├─ StoryboardFeature
         ├─ TranslationFeature
         ├─ PublishingFeature
         └─ ProjectFeature
              ↓
         TaptionCoreEngine
              ↓
         EditorDocument
```

Detailed feature ownership belongs in
[02_FEATURE_SPEC.md](02_FEATURE_SPEC.md). `ContentViewModel` should become an
assembler/orchestrator rather than the owner of all runtime state.

## Swift Package Strategy

### Phase 1

- Extract the stable UI-free engine into a local Swift Package
  (`TaptionCoreEngine`).
- The first extracted surfaces are the waveform peak kernel and playback
  refresh-rate policy at `ios/Packages/TaptionCoreEngine`. The package owns
  peak reduction, normalization, display downsampling, persistence-cap and
  refresh-cadence calculations; extraction, caching, logging, AVPlayer,
  platform display reads, CoreMedia time values, and presentation remain with
  their current feature owners.
- `Core/Engine/Waveform/WaveformPeaks.swift` and
  `Core/Engine/Frame/PlaybackRefreshClock.swift` are temporary
  source-compatible adapters to that package. New package work must stay
  UI-free and move only in the declared migration order.

### Phase 2

- Stabilize the public API.
- The package contract is documented in
  `ios/Packages/TaptionCoreEngine/API_CONTRACT.md`. Its client-facing surface
  is covered by tests that import `TaptionCoreEngine` without `@testable`.
- `TaptionCoreEngineVersion.current` is the package contract version and
  `engine-v<version>` is the only package tag form. It is independent from
  `AppVersion` and the installable app release number.
- Version using Git tags only after the package API and focused tests land on
  the integration branch.

### Phase 3

- Optionally provide an XCFramework binary for frozen engine modules. This is
  deliberately deferred until a package consumer requires a frozen binary;
  the source package remains the canonical integration surface for now.

## Protected Engine Boundary

The package contains:

- Frame calculation
- Subtitle timing
- Playback synchronization
- Timeline policy
- Pure algorithms

The package must not contain:

- SwiftUI
- UIKit
- Feature Stores
- AI
- Storyboard
- Translation
- Voice generation
- Publishing

## Migration Order

1. Waveform
2. Playback
3. Speech
4. Export
5. Project
6. Subtitle
7. Timeline

Do not refactor Timeline or Subtitle first.

## Development Workflow

Before changing a feature boundary, follow [AGENTS.md](AGENTS.md), use
[CODEMAP.md](docs/project_reference/CODEMAP.md) to locate the current owner and
focused tests, and preserve existing behavior. Feature-specific constraints
belong in [02_FEATURE_SPEC.md](02_FEATURE_SPEC.md).

## Success Criteria

- Smaller Codex working set
- Stable engine boundary
- Independent feature development
- Future AI features added without touching the core engine
