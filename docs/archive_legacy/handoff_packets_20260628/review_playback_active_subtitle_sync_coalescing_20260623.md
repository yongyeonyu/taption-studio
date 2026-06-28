# DEX_REVIEW_READY: Playback Active Subtitle Sync Coalescing Design & QA Review (2026-06-23)

This document outlines the architectural QA review of the proposed selection/active subtitle sync coalescing design for `syncPlaybackActiveSubtitleIfNeeded` (part of optimize.md Phase 1/7). The goal is to skip duplicate calculations and redundant automation logging during playback ticks.

---

## 🔍 Coalescing Conditions & Cache Key Design
To avoid redundant range checks and repetitive logging (`playback_active_subtitle_synced`), we define a state cache key inside `ContentViewModel.swift`:
```swift
struct PlaybackActiveSubtitleSyncCache: Equatable {
    let frame: Int
    let renderFingerprint: Int
    let selectedSubtitleID: UUID?
}
```

Inside `ContentViewModel`, keep a tracking variable:
```swift
var lastPlaybackActiveSubtitleSyncCache: PlaybackActiveSubtitleSyncCache? = nil
```

---

## ⚠️ Critical Regression Risks & Countermeasures

### 1. `pendingPlaybackSelectionOverride` Expiration Bypass (High Risk)
- **Risk**: The selection override expires based on real-time uptime (`systemUptime > expiresUptime`), which passes independently of video frames. If the playhead remains on the same frame (or low FPS ticks) and we coalesce, the override timer might expire in real-time but we fail to detect it, leaving the selection stuck on the overridden segment.
- **Countermeasure**: **Never coalesce if `pendingPlaybackSelectionOverride != nil`**. If an override is active, bypass the coalescing cache entirely and execute the full sync pipeline. Once the override expires and is set to `nil`, normal coalescing can resume.

### 2. External Selection Synchronization (Normal/Edit Mode Selection Sync)
- **Risk**: While playing on frame `X`, the user (or text editor input focus) changes the selection to segment `Y` externally. If the coalescing key only checks `frame` and `fingerprint`, it would assume the sync is a duplicate and fail to sync the timeline selection back to the current playhead segment.
- **Countermeasure**: Include `selectedSubtitleID` in the cache key. Any external change to `selectedSubtitleID` will trigger a key mismatch (`lastKey.selectedSubtitleID != currentSelectedSubtitleID`), forcing the sync to execute and restore selection alignment.

### 3. Timeline Cache Invalidation
- **Risk**: If the user edits a subtitle text or changes timeline geometry, `timelineSubtitles` changes. If we don't invalidate the coalescing cache, it might use stale range indices.
- **Countermeasure**: Include `timelineRenderFingerprint` in the cache key. When the timeline model changes, the fingerprint changes, invalidating the coalescing cache. Additionally, clear the cache (`lastPlaybackActiveSubtitleSyncCache = nil`) when resetting the project or starting playback.

---

## 🛠 Proposed Code Slice

Inside `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` of `ContentViewModel+Playback.swift`:
```swift
@discardableResult
func syncPlaybackActiveSubtitleIfNeeded(currentFrame: Int) -> Bool {
    let fingerprint = timelineRenderFingerprint
    let currentSelectedID = selectedSubtitleID

    // Check coalescing cache - ONLY if no pending override is active
    if pendingPlaybackSelectionOverride == nil,
       let cached = lastPlaybackActiveSubtitleSyncCache,
       cached.frame == currentFrame,
       cached.renderFingerprint == fingerprint,
       cached.selectedSubtitleID == currentSelectedID {
        return false // Skip duplicate calculations and logging
    }

    let selectionRows = timelineSubtitles
    let rangeIndex = playbackSubtitleRangeIndex
    let indexedEntry = rangeIndex.activeEntry(currentFrame: currentFrame)
    let nextID = rangeIndex.activeSubtitleID(
        currentFrame: currentFrame,
        fallbackSubtitles: selectionRows,
        fps: videoState.fps
    )
    let selectionID = selectionIDForPlaybackSync(nextID: nextID, currentFrame: currentFrame)
    if selectedSubtitleID != selectionID {
        selectedSubtitleID = selectionID
    }

    // Update coalescing cache (after resolving new selectedSubtitleID)
    lastPlaybackActiveSubtitleSyncCache = PlaybackActiveSubtitleSyncCache(
        frame: currentFrame,
        renderFingerprint: fingerprint,
        selectedSubtitleID: selectedSubtitleID
    )

    guard nextID != lastPlaybackActiveSubtitleSubtitleID else {
        return false
    }
    lastPlaybackActiveSubtitleSubtitleID = nextID

    // ... rest of logging and return true ...
}
```

---

## 🧪 Focused Test Cases (TaptionTests)

1. **`testActiveSubtitleSyncCoalescingPreventsDuplicateLogging`**:
   - Play at 120 FPS. Verify that calling `syncPlaybackActiveSubtitleIfNeeded` multiple times on the same frame only logs `playback_active_subtitle_synced` once.
2. **`testOverrideExpirationBypassesCoalescing`**:
   - Arm a playback selection override.
   - Call sync on frame `X` (override is respected).
   - Fast forward system uptime by 1.0s.
   - Call sync on the same frame `X`. Verify that it bypasses coalescing, detects expiration, clears the override, and reverts selected ID.
3. **`testExternalSelectionMismatchesCoalescingCache`**:
   - Call sync on frame `X`.
   - Mutate `selectedSubtitleID` externally.
   - Call sync on the same frame `X`. Verify it bypasses coalescing and restores the correct active playhead segment selection.
