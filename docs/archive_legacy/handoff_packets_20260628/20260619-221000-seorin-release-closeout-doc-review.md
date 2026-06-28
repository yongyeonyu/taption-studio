# Release Closeout Doc Review: v01.00.11 Version Bump

This handoff document details the required steps, file targets, omission risks, safety classifications, and validation checklists for upgrading the app version to **v01.00.11 (46)**.

---

## 1. Version Bump Source-of-Truth Co-updates

When upgrading to `01.00.11 (46)`, the following files must be updated simultaneously:

### 1. `AppVersion.swift`
- **Path**: [AppVersion.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/AppVersion.swift)
- **Change**: `static let current = "01.00.10"` &rarr; `static let current = "01.00.11"`

### 2. Xcode Project File (`project.pbxproj`)
- **Path**: [project.pbxproj](file:///Users/u_mo_c/Documents/taption/ios/taption.xcodeproj/project.pbxproj)
- **Change**:
  - Change all instances of `MARKETING_VERSION = 01.00.10;` &rarr; `MARKETING_VERSION = 01.00.11;`
  - Change all instances of `CURRENT_PROJECT_VERSION = 45;` &rarr; `CURRENT_PROJECT_VERSION = 46;` (next build number)

### 3. Unit Tests Target (`TaptionTests.swift`)
- **Path**: [TaptionTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/TaptionTests.swift)
- **Change**: Update version assertions to match `01.00.11`:
  ```swift
  #expect(AppVersion.current == "01.00.11")
  #expect(AppVersion.releaseTag == "v01.00.11")
  #expect(AppVersion.documentVersion == "01.00.11-ios")
  ```

### 4. Release Note (`RELEASE_v01.00.11.md`)
- **Path**: [RELEASE_v01.00.11.md](file:///Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.11.md)
- **Change**: Create a new release document matching the format of `RELEASE_v01.00.10.md` containing:
  - `Release app version: 01.00.11`
  - `Document version: 01.00.11-ios`
  - `TestFlight build number: 46`

---

## 2. Omission Risks (누락 위험)

- **Test Failures**: Forgetting to update [TaptionTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/TaptionTests.swift) will cause `AppVersion` tests to fail under `xcodebuild`.
- **validate_version.sh Limitations**: The `validate_version.sh` script does not check `TaptionTests.swift`. Therefore, the version verification script will pass even if the unit test assertions are stale, making manual test suite execution critical to catching this mismatch.
- **Validation Script Failure**: `validate_version.sh` will fail if there is any mismatch between `AppVersion.swift`, `project.pbxproj`, and the release document `RELEASE_v01.00.11.md`.
- **App Store Connect Rejection**: If `CURRENT_PROJECT_VERSION` is not incremented (e.g. keeping it at `45`), the App Store Connect upload process will fail due to duplicate build version numbers.
- **Stale Metadata**: Forgetting to create `RELEASE_v01.00.11.md` will halt the automated validation checks run during test/deploy pipelines.

---

## 3. Safe Now vs. Defer Triage

### Safe Now (Apply Immediately in `01.00.11`)
- **P0: Resizer Target Clipping**: Adjust `LShapeHandle` layout/hit-test bounds in [EditorCanvasView+LandscapeEditingFrames.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift) so visual handles remain fully responsive under SwiftUI's strict frame hierarchy.
- **P1: Keyboard Dismiss State Desync**: Synchronize `editorMode` to `.normal` when recovering layout to `.landscapeNormal` in [EditorCanvasView+Mode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Mode.swift) upon keyboard dismissal.
- **P1: Volume Control Occlusion**: Exclude the volume slider coordinates from touch interception overlays in [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift).
- **P1: HIG Touch Targets**: Widen the touch targets of timeline zoom buttons in [TimelineLandscapeEditingFrameControls.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift) to 44pt.
- **P2: Unused Code Removal**: Remove `EditorLayoutEditingBottomLeftHandleView` in [EditorWidgetLayoutHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift).

### Defer (Post-Release/Beta Backlog)
- **Advanced Exports**: Luma, FCPXML, and VLLO export UI integrations remain hidden/gated.
- **Denoising Service**: RNNoise C-bridge denoiser integration.
- **Broad VM Refactoring**: Deeper separation of `ContentViewModel` logic classes.

---

## 4. Required Validation Checklist

1. **Static Validation**:
   ```bash
   Scripts/validate_version.sh
   ```
2. **Unit Testing**:
   Verify version and logic changes on the iPad simulator target:
   ```bash
   xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
   ```
3. **Generic Device Compilation**:
   Ensure no release-blocking build/warning regressions:
   ```bash
   xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
   ```
4. **Physical Device Install & Run**:
   Perform physical device smoke check using:
   ```bash
   DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/install_connected_device.sh
   ```
