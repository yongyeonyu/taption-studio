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
- Clean local main app source `402f4b943f98635bb3e2f76025e551fda860c0ce`: all15 exact focused selectors executed15/passed15/failed0/skipped0 in focused-unit-r1.xcresult (destinations6, folder confirmation4, late cancellation1, delivery3, checkpoint1). Canonical normal build, signing, install/registry and actual Help version/full-SHA readback passed. After the temporary diagnostic hosts, the same clean normal candidate was restored and read back with no test plugins.
- Required physical gates: clean source build/sign/install/registry and Help full-SHA readback; actual SD MISC MP4 names/count/metadata and folder grant; only that fresh queue uses current main frozen settings, actual Start/Pause transition and all terminal item statuses; external MOV readback and decoded transparency/duration/FPS, SRT in Documents/project, original and retained prior result preservation.
- Prior286 picker navigation/content discrepancy and invalid .dat reference are OPEN. A command runner PASS does not prove media admission or generation. Do not process the previous78-item queue.
- New TestFlight upload/push, original deletion and previous completed-result deletion are outside this cycle. Existing touch/listening, long Photos and resource/frame-budget gates stay OPEN.

- Physical-r1 exact RemoteControl selector executed1/passed1/failed0/skipped0; command-runner evidence only. It quit and released its own lock. The prior78 item records/settings and20 successful/noSpeech records remain identical; the separated fresh queue is draft/0 items.
- First read-only SD diagnostic captured root EIO5 and MISC EINVAL22 after starting the granted scope. The second captured both ordinary and coordinated reads successfully, with identical results: MISC has AC006.db/IDX/THM and0 MP4; DCIM/DJI_001 has57 MP4 (0001~0057) and57 LRF. The initial errors were transient observations, and this comparison does not prove coordination alone fixed them.
- Each exact diagnostic selector executed1/passed1/failed0/skipped0 in its own xcresult. Capture PASS does not imply media generation PASS. Temporary test source/patch/hashes are retained under Reports and the original test owner was restored.
- Processing is waiting for the owner's choice of the57 actual DCIM MP4 inputs or new MISC inputs. No media generation was started; no caption-output quality or external-delivery gate is closed. Evidence: sd-source-classification.json, safe-final-readback.json, normal-restoration/ and physical-r1/ under ios/Reports/QUE005S332/.
