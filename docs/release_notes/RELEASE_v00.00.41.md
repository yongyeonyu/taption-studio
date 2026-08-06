# Taption 00.00.41 (42)

- Release app version: `00.00.41`
- Document version: `00.00.41-ios`
- App build number: `42`
- Engine contract: `01.06.00`

This candidate prevents a native crash while opening the Caption menu with
speaker artwork saved by the current or an older build. Source FPS, frame
boundaries, subtitle timing, project data and export timing remain unchanged.

## Fixed

- Imported speaker-avatar photos are decoded and persisted within a bounded
  1,024-pixel edge instead of retaining the original camera resolution.
- Existing high-resolution avatar files from older builds use the same bounded
  decode path when a project or the subtitle-style preview restores them.
- Visible-artwork centering now rejects oversized or overflowing RGBA scan
  buffers, and the avatar cache has an explicit total memory budget.
- Subtitle-style UI automation follows the current Save-based footer contract,
  so direct Caption-menu entry, tab changes and outside-tap dismissal remain
  covered after the obsolete Apply button was removed.

## Diagnostics

- The iCloud package `TaptionLogs-20260806-092732.txt.gz` reports one native
  crash signature `1-2-11` (`EXC_BAD_ACCESS`, protection failure, `SIGSEGV`),
  with no memory-limit or watchdog exit.
- The compact MetricKit export contains no call stack. The saved-state-only
  native allocation path was therefore isolated by comparing direct default
  UI entry with the avatar restore/decode path.

## Known issues

- The physical iPad is currently unavailable to the Mac, so the exact owner
  project and its pre-existing avatar file could not be copied into the test
  run. Physical interaction remains a separate post-install gate.
- Edit-mode diamond-handle parity remains open and is not changed by this
  crash candidate.

## Evidence status

- Avatar import, legacy restore, circle-centering, catalog and subtitle-style
  popup tests: 25 passed, 0 failed on the iPad Pro 13 simulator
  (`SubtitleMenuCrash-00.00.41-focused.xcresult`).
- Version-checkpoint test: 1 passed, 0 failed
  (`SubtitleMenuCrash-00.00.41-version-checkpoint.xcresult`).
- Direct Caption-menu open, tab-switch and dismissal UI test: 1 passed, 0
  failed (`SubtitleMenuCrash-00.00.41-direct-ui.xcresult`).
- Signed archive and TestFlight upload gates remain pending until the clean
  release commit is produced.
