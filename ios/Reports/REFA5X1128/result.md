# REFA5X1128 — REFACT1128 A5: widget reposition and toolbar placement → TaptionCoreEngine

## Cause

REFACT1128 A5: two pure CoreGraphics policies with app consumers lived in
`Taption/Core/Engine/Policy`.

## Solution (behavior preserving)

- Bodies moved to `Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Interaction/`
  as `PackagedWidgetRepositionGesturePolicy`, `PackagedWidgetRepositionModeState`,
  `PackagedSubtitleKeyboardToolbarPlacement`,
  `PackagedSubtitleKeyboardToolbarPlacementPolicy` (public API; added public
  inits and `import Foundation`; no logic change).
- The old app files are forwarding wrapper adapters: app-owned types that
  delegate to the package. Coding keys `unitCenterX` / `unitCenterY` are
  unchanged; no allowlist change (adapters stay in `Core/Engine/`).
- The first attempt (`30aaf8ca1`, `typealias` adapters) broke the app build
  under `MemberImportVisibility` (merge `667a8c1ff`, reverted `199a06409`); this
  branch re-applies it on `199a06409` with wrappers.
- Host type check: the two package files built as module `TaptionCoreEngine`;
  both adapters plus a probe using every consumed member, without an engine
  import, pass `swiftc -typecheck -swift-version 5 -default-isolation MainActor
  -enable-upcoming-feature MemberImportVisibility`. Not an app build.
- Engine contract `01.31.00` → `01.32.00`: version file, `API_CONTRACT.md`,
  two public-API tests, `CODEMAP.md`, `boundaries/editor-ui.md`.
- `DependencyVersions.json`: only the TaptionCoreEngine version line, edited by
  hand because `build_dependency_version_catalog.py write` stopped on
  `FinalierProjectFormatKit/Package.swift: local package manifest is not indexed`
  in the worktree. Run `check` on main.

## Evidence

- `swift test` for `TaptionCoreEngine` (macOS host, `package.log`): 302 tests in
  34 suites, 1 failure: `denseProjectionMaterializesInLinearTime()` timing
  budget (`p95 <= 8.333`) at load average 57–94; unrelated file; not rerun solo.
- App tests: **not run.** Package resolution failed in the worktree (tracked
  `FinalierProjectFormatKit` symlink resolves to `wt/finalier-kit`, absent);
  the rerun with a temporary link was stopped by the manager (disk 1.9 GB) while
  still waiting for the build lock. No link was left or committed.

## Selectors for the manager (after merge, dd-sim)

`TaptionTests/` + `SubtitleKeyboardToolbarPlacementTests`,
`SubtitleSoftwareKeyboardToolbarTests`, `HelpGestureSpecTests`, `HelpContentTests`,
`TrackpadShuttleAndFrameDetentTests`, `BottomMenuPresentationTests`,
`TaptionArchitectureBoundaryTests`, `TaptionEngineImportBoundaryTests`,
`TaptionRefactoringBoundaryTests`, `FinalierProjectFormatKitBoundaryTests`,
`TaptionVADRuntimeBoundaryTests`; package:
`swift test --filter TaptionCoreEnginePublicAPIContractTests` (and
`NLEClipEditProjectionCacheTests` solo).

Negative check (not executed): remove the two new files under the package's
`Interaction/` and the public-API test target must fail to compile with
`cannot find 'PackagedWidgetRepositionModeState' in scope`.

## Remaining gates

App compile and the app suites above; dependency catalog `check`; no device proof.
