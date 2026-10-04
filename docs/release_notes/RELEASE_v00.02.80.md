# Taption 00.02.80 (284)

- Release app version: `00.02.80`
- Document version: `00.02.80-ios`
- App build number: `284`
- Request: `RFC005P325`; existing `ALL005E320` gates remain separate.
- Candidate source: exact clean commit recorded in `ios/Reports/RFC005P325/` before delivery builds.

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
- Candidate version checkpoint, archive/export, installation/readback and App Store states are recorded as separate subsequent gates. They are not implied by the pre-cut unit tests.
- OPEN: real camera21 MP4, AUDI_A6, long Photos, professional-editor roundtrip, listening/touch, actual pipeline cancel/recovery, changed iPhone18 UI, physical resource/frame budgets and Help orientation/action-only videos. iPhone11 remains deferred.
- Upload policy pending owner reply: the previous final-distribution hold requires original media/owner gates. A known-limitation Internal test candidate was offered; archive preparation does not answer that question or authorize App Store submission.
