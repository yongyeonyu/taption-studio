# RELEASE v01.01.34

Release date: 2026-07-12
Phase: PROJECT_BROWSER_REAL_ROW_TIMING_PROOF
Base branch: `main`
Immediately previous validated release: `v01.01.26`
Release app version: `01.01.34`
Document version: `01.01.34-ios`
App build number: `166`

## Summary

This internal validation build adds a deterministic saved-project fixture that
uses the production local-project store and the real project-browser row. The
new real-touch test measures row tap through project shell, subtitle paint,
media attach, waveform defer and open completion on a physical iPad.

## Changes

- Adds a Debug/internal-only fixture that saves a 320-subtitle `.aissproj` from
  a playable bundled video and presents the production project browser.
- Adds a real project-browser row-tap XCUITest with browser/open screenshots and
  terminal lifecycle attachments.
- Adds a fail-closed device wrapper that analyzes the current
  `project_open_trace_id` against the large-project timing budget.
- Prefetches the first managed `.aissproj` while the production project browser
  is visible, then consumes the unchanged reader result on row tap. The
  non-prefetched fallback now starts at user-initiated detached priority and
  reports queue/load duration separately.
- Makes editor-ready Whisper model prewarm explicitly opt-in. Menu-open/model
  selection prewarm remains available, while optional launch work no longer
  competes with project opening.
- Keeps Photos-backed project proof separate; no synthetic Photos identifier is
  treated as account/device evidence.

## Validation

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.01.34`.
- project timing/lane script tests: `34/34` PASS.
- focused connected-iPad unit tests: fixture policy `2/2`, Whisper prewarm
  policy `1/1`, project-open async regressions `3/3` PASS.
- generic iOS app build: PASS,
  `ios/Reports/Logs/dex166-generic-build.log`.
- connected iPad install: `01.01.34 (166)` confirmed.
- real production project-browser row XCUITest: `1/1` PASS.
- timing analyzer: PASS; prefetch load `14ms`, tap-to-shell `33ms`, first
  subtitle paint/media ready `39ms`, open complete `40ms`, shell-to-paint `6ms`.
- evidence: `ios/Reports/BetaDeviceTest/dex166-project-browser-open/`.
- visual evidence:
  `docs/handoff/screenshots/dex166-project-browser-row.png` and
  `docs/handoff/screenshots/dex166-project-browser-opened.png`.
