# Architecture (Archived)

## Entry points

At the repo root, the main application lives inside the `iPadSubtitleEditor/`
subdirectory.

Confirmed entry flow:

1. `iPadSubtitleEditor/iPadSubtitleEditor/iPadSubtitleEditorApp.swift`
2. `iPadSubtitleEditor/iPadSubtitleEditor/ContentView.swift`
3. `iPadSubtitleEditor/iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
4. `iPadSubtitleEditor/iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`

The app is SwiftUI based and is built through `iPadSubtitleEditor.xcodeproj`.
No Python or PyQt runtime entrypoints are visible in this repo.

## Top-level layout

Repo root:

- `docs/`: repo-level AI router, validation, and handoff docs
- `iPadSubtitleEditor/`: actual app workspace
- `.gitignore`: repo-level ignored artifact/scratch rules

Inside `iPadSubtitleEditor/`:

- `iPadSubtitleEditor/`: application source
- `iPadSubtitleEditorTests/`: unit and integration-style tests
- `iPadSubtitleEditorUITests/`: simulator UI tests
- `Docs/`: product, roadmap, policy, and release-prep docs
- `Scripts/`: validation, build, snapshot, and delivery helpers
- `Reports/`: generated logs, snapshots, and morning reports
- `Config/`: fixture and export-related configuration

## Core layer

Core logic lives under `iPadSubtitleEditor/iPadSubtitleEditor/Core/` and is
split into narrow domains:

- `Models/`: subtitle, project, and style data models
- `SRT/`: parsing, formatting, export helpers
- `Files/`: open/pairing helpers such as same-basename resolution
- `Project/`: desktop `.aissproj` compatibility surface
- `Media/`: waveform extraction, video metadata, playback presentation state
- `Export/`: export feasibility and export state models
- `Help/`: Help-content source of truth
- `Monetization/`: Remove Ads state, ad adapter boundary, StoreKit client
- `Privacy/`: permission/privacy copy
- `Diagnostics/`: automation logging and lightweight playback resource sampling
- `Speech/`: Apple Speech planning, temporary Voice placeholder fill,
  live-microphone capture, VAD-to-subtitle mapping, the current
  `WebRTC VAD (BSD)` backend, and vendored `ThirdParty/libfvad/`
- `Utilities/` and `Subtitles/`: text-policy and low-level helpers

This is the main place for logic that should remain testable outside SwiftUI.

## UI layer

UI code lives under `iPadSubtitleEditor/iPadSubtitleEditor/UI/`.

The heaviest current surface is `UI/Editor/`, which owns:

- editor composition and widget layout
- subtitle list panel
- video player panel
- waveform/timeline/trackpad views
- popup layers and style panel
- global canvas and layout handle overlays

Supporting UI areas:

- `UI/Components/Help/`: Help screens
- `UI/Components/Monetization/`: monetization UI support
- `UI/Screens/`: higher-level screen grouping

The UI layer is expected to render state and dispatch interactions, not to own
parsing, file formats, or policy-heavy timeline logic.

## Data/project layer

The main project-data boundary is:

- `Core/Project/`: `.aissproj` read/map/save helpers and recent-project store
- `Core/Files/PairedFileResolver.swift`: same-name subtitle/video pairing
- `ContentViewModel.swift`: current orchestrator that translates file/project
  state into app UI state

This means project/file logic is mostly centralized in Core, but the main
ViewModel still acts as a large integration point.

## LLM/provider boundary

No dedicated OpenAI client, LLM provider abstraction, or mobile subtitle
correction/splitting provider layer is clearly visible in this repo.

What is visible instead:

- desktop compatibility/reference docs under `iPadSubtitleEditor/Docs/`
- Apple Speech planning under `Core/Speech/` and roadmap docs

Future sessions should not assume the desktop app's LLM behavior exists in the
mobile repo unless new owner files are added.

## STT/subtitle boundary

Subtitle editing itself is well defined:

- subtitle row model: `Core/Models/SubtitleSegment.swift`
- subtitle text policy: `Core/Subtitles/SubtitleTextPolicy.swift`
- SRT parsing/formatting: `Core/SRT/`
- timing/playback/timeline policy: `UX/Editor/`

Speech/STT is now a real but still bounded feature area:

- Apple Speech auto-caption planning/mapping in `Core/Speech/`
- temporary Voice boundary drafting in `UX/Editor/VoiceInputBoundaryDraftState.swift`
- placeholder speech fill and commit flow through `VoiceSegmentSpeechInput.swift`
  and `ContentViewModel.swift`
- live microphone capture/VAD segmentation in `VoiceInputLiveVADCapture.swift`,
  `VoiceInputVADSegmentMapper.swift`, and `VoiceInputWebRTCVAD.swift`

The repo still shows no completed Whisper pipeline, and the VAD stack is
currently scoped to the Voice capture flow rather than a general background
subtitle-segmentation service.

## Roughcut boundary

There is no standalone `roughcut/` module in this repo.

The only visible roughcut/PHASE2-adjacent surface is desktop-project
compatibility:

- `.aissproj` reader and mapping code
- desktop reopen checklist docs
- tests that include `PHASE2` values in sample project payloads

Treat this as a compatibility boundary rather than an independent mobile
feature package.

## Config/settings boundary

Configuration is spread across three main places:

- `Config/`: fixture and export-related files
- `Scripts/validate_version.sh`: version consistency checks
- code-level environment/tuning helpers such as
  `Core/Utilities/TimelineRenderPerformanceTuning.swift`

There is no single standalone app settings module visible in the repo. User
configuration is currently embedded into feature-specific models and UI flows,
such as subtitle style settings and editor layout preference storage.

## Import boundaries

Expected dependency direction from the current repo layout:

- `UI` should depend on `UX`, `Core`, and ViewModel/state surfaces
- `UX` should depend on `Core`, but should stay UI-free when possible
- `Core` should not depend on SwiftUI views
- scripts/docs/reports should remain outside the runtime app target

Current practical boundary:

- `ContentViewModel.swift` is the main integration seam between UI and the
  rest of the app
- `EditorCanvasView.swift` routes a large number of closures into UI widgets
- many feature changes will touch UI + UX + Core together, so edits must stay
  narrowly scoped and validated

## Known coupling and risks

Visible risks from the current structure:

- `ContentViewModel.swift` is a large owner that coordinates file state,
  playback, editing, export, monetization, diagnostics, and now Voice/VAD flow
- `VideoTimelinePanels.swift` remains a large UI owner for timeline/player
  behavior
- the Voice stack crosses `UI`, `UX`, `Core/Speech`, permissions, and
  automation logging, so small changes can ripple across several layers
- many operational rules live in docs plus scripts, so behavior and workflow
  changes must update docs in the same batch
- desktop parity is a real constraint, but the desktop implementation is not in
  this repo; future sessions must re-check the desktop reference before changing
  matching UX contracts
