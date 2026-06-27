# DEX_REVIEW_READY: SRT Save Original File Update Diagnostics & Review (2026-06-23)

This document provides a technical diagnostic analysis and code review of why the "Save" action does not update the original subtitle file (`.srt`) in place on the user's local system, and instead forces copy-saving, project final.srt writes, or fileExporter fallback sheets.

---

## 🔍 Root Cause Analysis

Based on the static review of [ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift), [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift), and [ContentViewModel+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Import.swift):

### 1. The Project-Mode Override (`final.srt` Redirection)
- In `performConfirmedSRTSave(_:saveFormat:)` (line 120 of `ContentViewModel+Export.swift`), the pipeline executes `saveLoadedAISSProjectFinalTrackIfNeeded()` first.
- If an AISS Project (`.aissproj`) is active (`loadedAISSProjectURL != nil` or `projectEditableFinalTrackURL != nil`), it resolves the saving target via:
  ```swift
  let trackURL = projectEditableFinalTrackURL ?? selectedSrtURL
  ```
- Because `projectEditableFinalTrackURL` is pointing to the internal sandbox sub-asset (`TaptionTemporaryWorkspace/project/final.srt`), the app writes the subtitle updates **only to the internal project package**, leaving the user's external original file completely untouched.

### 2. Sandbox Security Scope Expiration (Direct Write Failures)
- For raw SRT imports (non-project mode), the app attempts to execute `saveSelectedSRTIfNeeded()`.
- It invokes `selectedSrtURL.startAccessingSecurityScopedResource()`.
- **The Bug**: URL security scopes acquired from `UIDocumentPickerViewController` (via `fileImporter` on Completion) are transient. They are often invalidated by the OS once the original import context ends, or during active edit sessions.
- Because the app does **not** persist a security-scoped `bookmarkData` for `selectedSrtURL`, `startAccessingSecurityScopedResource()` returns `false` when called later during the "Save" action. This throws a Cocoa read/write permission error in the `do-catch` block.

### 3. FileExporter Fallback Path
- When `saveLoadedAISSProjectFinalTrackIfNeeded()` and `saveSelectedSRTIfNeeded()` both fail (or return `false` due to missing permissions), the Save pipeline falls back to `presentSRTExporter(...)`.
- This triggers the native `fileExporter` modal UI, forcing the user to manually select a directory to save a new copy of the SRT file, rather than updating in-place.

---

## 🛠️ Proposed Minimum Patch Points (No Code Applied)

### 1. Introduce Persistent Security-scoped Bookmarks for Subtitles
- **Files**: [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift#L187), [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift#L506)
- **Patch**:
  - When importing a subtitle URL in `replaceSelectedSrtURL(with:)`, generate its `bookmarkData` and store it in the VM or recent projects store.
  - In `saveSelectedSRTIfNeeded()`, resolve the stale `selectedSrtURL` using the stored `bookmarkData` before attempting `startAccessingSecurityScopedResource()`. This guarantees in-place file system write access.

### 2. Implement Dual-Write for External Companions (AISS Project Sync)
- **File**: [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift#L428)
- **Patch**: If a project-mode save is triggered (`saveLoadedAISSProjectFinalTrackIfNeeded`), after successfully writing to `projectEditableFinalTrackURL`, attempt to resolve and write to `selectedSrtURL` (if a companion srt path was originally loaded) to keep the external original SRT in sync.

---

## 덱스 확인 포인트 (Handoff Verification)
- **Permission Assertion**: Verify that `startAccessingSecurityScopedResource` returns `true` during the save loop for external SRT files.
- **Save Integrity Test**: Load a standalone SRT, edit a segment, trigger a save, and verify that the file's timestamp on the local disk is updated and contains the edited text.
