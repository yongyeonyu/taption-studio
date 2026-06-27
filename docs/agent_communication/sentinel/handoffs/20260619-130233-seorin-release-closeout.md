# Release Closeout Doc Review: v01.00.11 Version Bump

This report details the required changes, omission risks, safety categorization, and validation steps for bumping the app version to **01.00.11 (46)**.

## Source-of-Truth Co-updates
When bumping the version, the following files must be updated together to maintain consistency across runtime, packaging, testing, and documentation:
1. **`ios/Taption/Core/Common/AppVersion.swift`**: `static let current = "01.00.11"`
2. **`ios/taption.xcodeproj/project.pbxproj`**: All instances of `MARKETING_VERSION = 01.00.11;` and `CURRENT_PROJECT_VERSION = 46;` (assuming build 46 is the next build).
3. **`ios/TaptionTests/TaptionTests.swift`**: Assertions in `versionMatchesCurrentReleaseCheckpoint()` must expect `"01.00.11"`, `"v01.00.11"`, and `"01.00.11-ios"`.
4. **`docs/release_notes/RELEASE_v01.00.11.md`**: Create this new release notes file containing the marketing version and build number.
5. **Documentation references**:
   - `AGENTS.md`: Update `현재 릴리즈 체크포인트는 01.00.10 (45)` to `01.00.11 (46)`.
   - `docs/planning_queue/ACTION_ITEMS.md`: Update `current version: 01.00.10 (45)` to `01.00.11 (46)`.
   - `docs/workflow_operations/HANDOFF.md`: Prepend/append the latest handoff note for the version bump.
   - `docs/quality_validation/test_result.md`: Update the Current Verification Snapshot to target `01.00.11 (46)`.

## Omission Risks (누락 위험)
- **`TaptionTests.swift` Omission**: Since `validate_version.sh` does not scan this file, failing to update assertions here results in passing version checks but failing test runs.
- **`AGENTS.md` and `docs/planning_queue/ACTION_ITEMS.md` Omission**: Outdated metadata in these files can cause subsequent AI agent sessions to operate with stale context.
- **Build Number Duplication**: If `CURRENT_PROJECT_VERSION` is not bumped to `46`, App Store Connect will reject the build.

## Safe Now vs. Defer Triage
- **Safe Now (Required for Version Bump Delivery)**:
  - Synchronizing versions across code, project config, tests, and documentation.
  - Creating `RELEASE_v01.00.11.md`.
  - Fixing immediate touch areas, layout reflow, and keyboard dismiss sync issues.
- **Defer (Post-Release/Deferred Roadmap)**:
  - Advanced FCPXML/Luma exports (remain gated).
  - C-bridge RNNoise denoising integration.
  - Deeper code refactoring of `ContentViewModel`.

## Required Validation Checklist
1. **Version Sync**: Run `Scripts/validate_version.sh`.
2. **Build**: Run `Scripts/build_simulator.sh` and generic device compilation `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
3. **Tests**: Run unit tests (`TaptionTests`) specifically verifying the version checkpoint test.
4. **Cleanliness**: Run `git status --short` and `git diff --check`.
5. **Real-device Check (If Scope Mandates)**: Run `Scripts/install_connected_device.sh` to target iPad.

DEX_REVIEW_READY
역할: 서린
범위: release closeout doc review only
읽은 파일: AGENTS.md, docs/planning_queue/ACTION_ITEMS.md, docs/workflow_operations/HANDOFF.md, docs/quality_validation/VALIDATION.md, docs/quality_validation/test_result.md, docs/agent_communication/jammini_history.md, docs/release_notes/RELEASE_v01.00.10.md, ios/taption.xcodeproj/project.pbxproj, ios/Taption/Core/Common/AppVersion.swift, ios/Scripts/validate_version.sh, ios/Taption/Info.plist, ios/TaptionTests/TaptionTests.swift
결론: Version bump to 01.00.11 (46) is safe to execute once code settings, project configurations, unit test assertions, and documentation versions are coordinated.
findings: Defined source-of-truth files (AppVersion.swift, project.pbxproj, RELEASE_v01.00.11.md), identified key locations for co-updates, highlighted the test assertions check omission in validate_version.sh, triaged release items, and formulated the required validation checklist.
defer: Advanced exports (Luma, FCPXML, VLLO), C-bridge RNNoise integration, and deep ContentViewModel refactoring.
덱스 확인 포인트: The validate_version.sh script does not check TaptionTests.swift. Ensure assertions in TaptionTests.swift are manually updated together with the version bump to prevent test suite failures.
