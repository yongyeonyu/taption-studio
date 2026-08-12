# Taption 00.01.10 (111)

- Release app version: `00.01.10`
- Document version: `00.01.10-ios`
- App build number: `111`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit 01.00.00`

## Changes

- Introduces the UI-free `TaptionBottomMenuKit` package as the stable owner of
  iPad and iPhone bottom-menu item identifiers, ordering, selection state,
  action preparation, popup routing and progress presentation.
- Keeps all localized labels, icons, accessibility presentation and concrete
  editor actions in the app while both device layouts consume the same package
  catalog and routing policy.
- Preserves the existing Home-through-Help accessibility identifiers and menu
  reachability while removing duplicated catalog and selection logic from the
  iPad, iPhone and shared editor surfaces.
- Adds package-level policy tests, app/package boundary tests and focused menu
  presentation coverage for the extracted ownership boundary.

## Evidence status

- Candidate app revision: `de1ebd91018a0e69bf05992ac2055f5ee565404c`.
- `TaptionBottomMenuKit` package tests: `7/7 PASS`.
- Focused simulator menu, routing and version-checkpoint tests:
  `84/84 PASS` with the zero-execution gate also passing.
- Version and documentation validation, signed Release build, connected-device
  install, launch and installed version/build readback: `PASS`.
- Final installed target: iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2
  (`23F84`), `com.taption.studio`, `00.01.10 (111)`.
- Connected-device menu UI automation did not execute: the XCUITest runner
  timed out while enabling automation mode on two attempts. Direct physical
  tapping of every bottom-menu destination therefore remains unproved and is
  not classified as PASS.
