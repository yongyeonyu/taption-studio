# Release-Critical vs Release-Safe Refactor Findings

This document tracks the code review findings, completed refactoring achievements, and deferred structural tasks for the Taption iOS project, categorized by launch priority.

---

## 1. Release-Critical: Completed Now

These structural changes were identified as critical launch blockers due to excessive file complexity (over 1,500 lines) leading to high maintenance overhead, cognitive load, and risk of merge conflicts. They have been refactored and revalidated with focused build and targeted test proof, while the pre-existing baseline failures remain outside this batch.

### A. Subtitle Timeline & Core View Component Segregation
* **Target Files**: 
  - `SubtitleBoundaryDragging.swift` (1,340 lines ➔ 281 lines)
  - `SubtitleEditorPanelView.swift` (1,328 lines ➔ 635 lines)
  - `SegmentTimelineBlockView.swift` (1,310 lines ➔ 436 lines)
* **Status**: Completed (Phase 22–24)
* **Findings & Resolution**:
  - **Boundary Math Isolation**: The magnetic snap logic, single-edge collision, paired edge pushing, and multi-selection movements in `SubtitleBoundaryDragging.swift` were tightly coupled. They have been split into four clean extension files under `Taption/UX/Release/` within the `SubtitleBoundaryAdjustment` namespace.
  - **Editor Table Performance & Layout**: `SubtitleEditorPanelView.swift` was managing row selection, speaker tags, custom text fields, and list layouts simultaneously. We isolated individual row logic to `SubtitleEditorRowView.swift` and minor elements to `SubtitleEditorRowComponents.swift` under `Taption/UI/Release/`.
  - **Timeline Gesture Complexity**: The timeline segment UI components, style resolvers, and gesture recognizers in `SegmentTimelineBlockView.swift` were separated into four domain-specific files (`SegmentTimelineBlock.swift`, `SubtitleBoundarySnapFeedback.swift`, `SegmentTimelineChromeStyleResolver.swift`, and `SegmentTimelineBlockView+Gestures.swift`).
  - **Access Modifier Adaptation**: To allow extensions to access local views and bindings, we relaxed strict `private` modifiers to `internal` on essential state properties, keeping the codebase compile-safe and modular.

### B. Settings Module Partitioning & OCP Realization
* **Target Files**: `EditorSettingsPopupView.swift` (1,380 lines ➔ 276 lines)
* **Status**: Completed (Phase 15–16)
* **Findings & Resolution**:
  - The single settings file previously housed both core release-critical options (locale, tracks, cache) and incomplete beta features (voice parameters, VAD thresholds, speaker configurations).
  - We physically segregated the file into two directory blocks: `SettingsRelease` and `SettingsBeta`.
  - By employing slot-based view composition, beta features can be promoted to release simply by moving their Swift files from `SettingsBeta/` to `SettingsRelease/` (OCP layout) without modifying the shell settings view.

### C. ContentViewModel & Core Editor View Controller Slim-Down
* **Target Files**: 
  - `ContentViewModel.swift` & `ContentViewModel+SubtitleEdit.swift` (Totaling 8,336 lines ➔ split into 10+ extensions under 800 lines each)
  - `EditorCanvasView.swift` (2,683 lines ➔ 683 lines)
* **Status**: Completed (Phase 12–14, Phase 20–21)
* **Findings & Resolution**:
  - `ContentViewModel` was acting as a massive god-class. We extracted modules for media opening (`+MediaOpen.swift`), waveform and VAD processing (`+Waveform.swift`), autosave logic (`+Autosave.swift`), drag/timeline session states (`+SubtitleDrag.swift`), and segment merging/deleting (`+SubtitleMerge.swift`).
  - We solved a flaky test failure in `generalFilePickerClearsPendingCompanionPrompt` by forcing a sorted output of `openFileTypes` inside `ContentViewModel.swift`.
  - `EditorCanvasView` static popup layouts and overlay configurations were extracted into `EditorCanvasView+Popups.swift` using clean `@ViewBuilder` patterns.

### D. Build Infrastructure Recovery (Xcode 16 PBX File System Sync)
* **Findings**:
  - During modularization, keeping temporary code backups inside the workspace directory caused `Multiple commands produce ...` build errors due to Xcode 16's automatic directory matching.
  - **Resolution**: Backup refactoring directories were moved away from the active Xcode target root so duplicate compilation commands no longer enter the build graph.

---

## 2. Release-Safe: Deferred Later

These refactoring tasks are low-risk but necessary to keep the codebase clean. They are **not blockers for the initial iPad Release 1 (landscape-only)**, and can be safely deferred.

### A. VideoTimelinePanels.swift Modularization
* **Scope**: 5,918 lines of timeline panels, scrollbars, rulers, and waveform render canvases.
* **Seams identified**:
  - `VideoTimelinePanels+Ruler.swift`: For the timeline ticks, ruler markings, and playhead scrubbing guides.
  - `VideoTimelinePanels+WaveformCanvas.swift`: For energy peaks, background drawing, and VAD highlight regions.
  - `VideoTimelinePanels+Overlay.swift`: For scrollbars, zoom buttons, and selection drag highlights.
* **Why Safe to Defer**: The current code, while massive, is highly performant and stable. Any touch to gesture coordinate translation during release closeout increases regression risk.

### B. SharedEditorViews.swift Consolidation
* **Scope**: 2,035 lines containing various shared dialogs, alert buttons, and generic text fields.
* **Seams identified**:
  - Move reusable style views into a shared design system package or a common UI components directory.
* **Why Safe to Defer**: These are static layouts that do not contain critical business flow, presenting zero runtime risk.

### C. AppUIStrings.swift Localization Extract
* **Scope**: 1,748 lines of static UI string mapping.
* **Seams identified**:
  - Split string mapping groups into domain-specific enum folders or standard iOS `.strings` localization files.
* **Why Safe to Defer**: The app only officially targets English for Release 1, making localization architecture non-critical for launch.

---

## 3. Post-Release: Next Roadmap Refactors

Long-term structural improvements tied to upcoming features.

### A. RNNoise Audio Denoising C-Bridge Integration
* **Scope**: Bridging Objective-C C-code libraries for noise cancellation.
* **Impact**: Will introduce `AVAssetReader` / `AVAssetWriter` structures into `Taption/Core/Audio`.

### B. Shared Portrait View & Orientation Policy
* **Scope**: Introducing `TaptionOrientationPolicy` to split layouts between iPad Landscape, iPad Portrait, and iPhone screens.
* **Impact**: Will refactor `EditorWidgetLayout` to dynamically shift component weights based on aspect ratio.
