# LOG011R400 result

## Source and simulator

- Scope: real-time editing diagnostics, independent keyboard/diagnostic/Help review, fixes, main commit/push and connected iPad installation. No TestFlight.
- Fixed confirmed defects: sparse final input logs did not have an idle flush deadline; hardware Shift+Enter could bypass the parent input lock. Both use their existing owners; no project/history schema or frame/FPS changes.
- Added control-key phases, caret/IME UTF-16 ranges, focus/synchronization, edit rejection/no-op/applied outcomes and document/publication revision links through Undo/Redo. No subtitle body or printable key codes in added logs.
- Final focused source: exact79/79 PASS, failed/skipped/missing0. Seven new checks plus relevant existing regressions. Build and tests used the owner lock and Xcode27/Swift5/Lifetimes flags. See focused-r2-selector-verdict.json, source-freeze-r2.json and compiler-flags.json.
- Simulator: actual attached screen recording + controlled captions, decoder enabled. Nine screen/log checks PASS; session selector1/1 PASS. Shift+Enter inserts one newline in the current text, Enter exits editing, Undo/Redo map to the published revision. Input/caret logs contain no typed sentinel. These are XCTest-generated keyboard events, not physical keyboard observations.
- Multi-angle findings and review limits: review.md. Concurrent log/flush ordering was exercised; the scheduler race is not a deterministic interleaving proof. No input-latency upper-bound claim.
- Prior Help catalog19 tests and iPad/iPhone simulator UI evidence remain valid for unchanged Help owners from main f8c8b3019. This delivery includes that already-reviewed Help→Shortcuts source.

## Physical delivery

- Candidate: 00.03.11 (315), `6d55175d53a68badb8be0eaa466f68930a7354a8`. Main push and clean admission confirmed. Static version/documentation checks and exact checkpoint1/1 PASS. Later evidence-only commits are not the installed app source.
- Before-install preservation: projects519files, queue57/queue78 total91files. Latest ‘포르쉐 바이브 최종’:491 subtitle records,223 clips,107669 frames at60000/1001fps, playhead59620. Fresh saved edits supersede old314 backup state. All files retained under preservation-before/.
- Canonical device build/strict deep signing, install and normal launch: PASS. CoreDevice and Help show00.03.11(315); the normal Help version detail displays the full candidate SHA. `built-app315-readback.json`, `installed-app315.json`, `installed-source315-readback.json`, `source315.png`.
- Installed default app produced79 enriched input records after entering the selected original caption without typing text, synthesized Left, and Enter. Received HID80/40, synchronized caret publication and absence of body fields were confirmed. `native-input315-verdict.json`. This is limited physical-device observation with XCTest-generated keys, not a claim for every physical keyboard/IME combination.
- Normal Help→Shortcuts opens Korean catalog descriptions on the iPad (`shortcuts315.png`). Returned to ‘포르쉐 바이브 최종’,506display rows/491source captions, F59620/107669, paused (`final315.png`). No text or project save mutation event occurred during the no-text input check.
- First physical UI session executed1 test and failed with signal kill after Help AX queries; the app stayed active. The root system crash index has no matching contemporaneous report, so the cause remains unproved. A short coordinate-only retry using native screenshots completed exact1/1 PASS, failed/skipped/missing0. Both outcomes are retained in `physical-ui315-classification.json`; the earlier failure is not erased or relabeled PASS.
- Final preservation PASS: project517/519 files byte-identical, only2 derived waveform-source cache files changed; no added/missing files. Both queues91/91 byte-identical. Original SRT/frame sidecars/edit environment,491captions/223clips/222cuts/FPS60000/1001/F59620 unchanged. `preservation315-summary.json`.
- No physical Shift+Enter/IME/rotation or long-video cut/STT gate is closed by simulator or installation.

## Completion

- Current-request source/review/install/log-readiness/preservation gates completed. Existing long-video, STT, peripheral/IME/rotation gates remain in temp.md/test.md; they were not inferred from installation.
- Detailed physical evidence cycle: `../../../handoff/00.03.11-315-20261011T134450Z/summary.md`.
