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

- `TaptionBottomMenuKit` package tests: `7/7 PASS`.
- Focused simulator menu, routing and version-checkpoint tests:
  `84/84 PASS` with the zero-execution gate also passing.
- Documentation, version checkpoint, Release build, connected-device install,
  launch and installed version/build readback are rerun from the clean candidate
  before the handoff verdict.
- Direct physical tapping of every bottom-menu destination remains a separate
  device-observation gate unless a connected-device UI lane executes it.
