# Taption 01.03.76 (408)

- Release app version: `01.03.76`
- Document version: `01.03.76-ios`
- App build number: `408`
- Bundle identifier: `com.taption.app`

## Summary

- Stores each native project as a lightweight folder containing FCPXML, SRT,
  metadata, settings, waveform, VAD and analysis artifacts while continuing to
  reference source video externally.
- Keeps one fixed subtitle backup when the user explicitly saves. Autosave
  updates only the latest subtitle file.
- Loads subtitle style, editor, canvas, VAD and clip-analysis settings per
  project, and restores saved application defaults when a project has no
  settings asset.
- Prewarms compact subtitle, timeline, snap and clip indexes during project
  loading to improve first-edit and drag responsiveness without retaining
  original media frames.
- Keeps the software keyboard stable during subtitle editing, enters editing
  from one pencil action, preserves editing across zoom changes and supports
  native Shift+Arrow text selection.
- Preserves player/export subtitle geometry and orientation parity and verifies
  frame quantization and waveform calculations across supported frame rates.
- Splits the NLE clip strip and shared timeline interaction support out of the
  former monolithic timeline panel without changing the visible UI contract.

## Review fixes

- Rolls back destination project folders when rename or duplicate preparation
  fails.
- Prevents settings from the previously opened project leaking into a
  standalone FCPXML that has no project settings asset.
- Preserves deferred playback timeline caches while retaining warm-cache splice
  optimization outside playback.
- Resumes cut-scan readiness as soon as buffered partial waveform data arrives.

## Release gates

- Full `TaptionTests`: 3,532 total, 3,487 passed, 45 intentionally skipped,
  0 failed.
- Project storage focused tests: 29 total, 22 passed, 7 intentionally skipped,
  0 failed.
- `Scripts/validate_version.sh`: PASS.
- Generic iOS Release build: PASS.
- Test results:
  `ios/Reports/TestResults/release-01.03.76-408-full-non-cvm-rerun-20260720-181000.xcresult`
  and
  `ios/Reports/TestResults/release-01.03.76-408-full-cvm-shard-{0...15}-20260720-175000.xcresult`.
- Generic build log:
  `ios/Reports/Logs/release-01.03.76-408-generic-release-build-20260720-182000.log`.
- Archive, export and TestFlight upload are performed from the committed
  release source and reported separately at closeout.
- Connected-device behavior and TestFlight processing remain separate from
  build, archive and upload success.
