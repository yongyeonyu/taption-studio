# Taption 00.02.80 (284)

- Release app version: `00.02.80`
- Document version: `00.02.80-ios`
- App build number: `284`
- Request: `RFC005P325`; existing `ALL005E320` gates remain separate.
- Candidate source: `87d8c2492da2cd13423ccd6a6f9574a1343b0c46`, built clean; later evidence-only commits are not the app's embedded source.

## Changes

- Package queue counts/progress/ETA in the existing UI-free CoreEngine and cache its single-pass summary through an app wrapper. Preserve archived results, pending-item ownership and unknown ETA; avoid repeated queue array construction during progress display.
- Move paired output-name sanitization and collision ordinals into FileSupportKit. Preserve the app's SRT/MOV names and Codable/persistence values. Source API contracts are CoreEngine01.26.00/FileSupportKit01.01.00; the separately frozen CoreEngine XCFramework remains unchanged.
- Explicit Correction Notes re-apply uses the visible draft without saving it. Parent Save/Cancel owns note persistence, and caption changes retain one Undo. The Special shortcut keeps its saved-note behavior.
- Retain the prior project-title and immediate queue-panel cancellation fixes. Update current owners/contracts and narrow stale completion/OPEN wording without closing physical or listening gates.

## Evidence status

- Pre-cut physical named tests: executed49/passed49/failed0/skipped0, all49 logical selectors present, with the parameterized completed-card cleanup success/failure cases both passed. Source freeze and zero-execution gate agree. See `focused-r3-verdict.json` in `ios/Reports/RFC005P325/`.
- Mac package tests: progress7/7, paired names4/4 and new public API1/1. Same-input legacy checksum parity and changed-input negative control passed. Optimized reduced-DTO Mac summary measurements are recorded with24 samples ×3 repetitions; they are not device/frame-budget or end-to-end app speed evidence.
- Initial test builds failed before executing tests: the engine typealias crossed Swift member-import visibility, then the Special shortcut lacked its new argument. The app wrapper and optional override preserve both boundaries; final build/test passed. Failed result bundles remain retained.
- Documentation validator passed61 repository Markdown files/18 links/9 skills/3 wrappers;18 development documents were inventoried. Temporary trace scan0. No simulator recreation or blanket cache deletion.
- Candidate checkpoint executed1/passed1/failed0/skipped0 with the exact selector in checkpoint.xcresult. Normal main push and exact remote source readback passed; no branch-protection bypass. GitHub reports protected=false/effective-rules403/checks0/status-contexts0, not CI PASS.
- Archive608 seconds/exit0 and export exit0, version/build/full embedded source and strict signatures passed. IPA137517637 bytes, SHA256 `b901cbef4d6375ae86a0393c6b061e4153ecda65b311ab09be5bcf1b03dfd78f`. Paths/provenance are in archive/ipa verdicts and archive-paths.json under `ios/Reports/RFC005P325/`.
- The owner explicitly authorized284 for Internal verification first. Fresh IPA hash/provenance/signature and duplicate checks passed; canonical upload exited0. ASC build `0b7c74c3-fec8-4320-ae3d-7385415455e7` is00.02.80/284, VALID and INTERNAL_ONLY. Internal membership/tester1 and English/Korean test notes were read back by API. See upload-exit.json/asc-284-valid.json/asc-internal-readback.json/asc-beta-notes-readback.json.
- Browser group/tester screen readback awaits direct owner login. TestFlight client install/launch/source identity remains NOT_RUN; the checkpoint test-host is a separate gate.
- OPEN: real camera21 MP4, AUDI_A6, long Photos, professional-editor roundtrip, listening/touch, actual pipeline cancel/recovery, changed iPhone18 UI, physical resource/frame budgets and Help orientation/action-only videos. iPhone11 remains deferred.
- Internal-first authorization preserves the original-media/owner gates for final validation. It does not authorize App Store submission or mark those gates complete.
