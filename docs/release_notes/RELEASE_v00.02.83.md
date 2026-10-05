# Taption 00.02.83 (287)

- Release app version: `00.02.83`
- Document version: `00.02.83-ios`
- App build number: `287`
- Request: `QUE005S332`.
- Intended delivery: local development iPad installation and SD MISC MP4 queue execution.

## Changes

- Files inputs save caption-only MOV to the original directory; Photos inputs keep PhotoKit movie delivery.
- Default SRT output is the app-managed Documents/project directory. A chosen Photos SRT folder remains an explicit override.
- Ask before creating a missing default project folder and starting the requested items. Cancel/Stop invalidate the pending confirmation.
- Reserve paired SRT/MOV names against both actual destinations. Retain the SRT delivery URL so partial-save recovery checks the actual destination without overwriting unrelated files.
- Preserve original media, previous queue cards and completed results, project format and current main Auto Caption settings.

## Evidence status

- Pre-cut generic iOS app/test compilation passed with canonical Xcode27 Swift5/Lifetimes/sandbox/regex/index compatibility flags in generic-r2; tests executed0. r1 failed on a test-fixture actor read, corrected with await before r2. Evidence: ios/Reports/QUE005S332/.
- Static localization and documentation validation passed. Actual iPad Documents/project was read back as an existing readable/writable directory before the change; no creation permission was required for that observation.
- Required focused tests: output destinations6, project-folder confirmation4, late cancellation1, external/partial delivery3, release checkpoint1; exact selectors and same-xcresult counts remain pending.
- Required physical gates: clean source build/sign/install/registry and Help full-SHA readback; actual SD MISC MP4 names/count/metadata and folder grant; only that fresh queue uses current main frozen settings, actual Start/Pause transition and all terminal item statuses; external MOV readback and decoded transparency/duration/FPS, SRT in Documents/project, original and retained prior result preservation.
- Prior286 picker navigation/content discrepancy and invalid .dat reference are OPEN. A command runner PASS does not prove media admission or generation. Do not process the previous78-item queue.
- New TestFlight upload/push, original deletion and previous completed-result deletion are outside this cycle. Existing touch/listening, long Photos and resource/frame-budget gates stay OPEN.
