# Taption 00.02.67 (271)

- Release app version: `00.02.67`
- Document version: `00.02.67-ios`
- App build number: `271`
- Delivery request: `ALL004E311` / `COR004F310`: main commit/push, TestFlight and iPad. Help/iPhone and unavailable original camera MP4s are deferred.
- Candidate source: clean main commit introducing this version, recorded before physical builds in `ios/Reports/ALL004E311/candidate-source.json`. Later evidence-only commits are not installed app source.

## Changes

- Preserve collection cut-output recovery and prior completed queue/editor work.
- Place the portrait queue above the bottom menu, independently of transport and Special controls; preserve landscape layout.
- Separate group/individual recent projects. Only actual edits publish an individual child; browsing retains internal group checkpoints.
- Keep queue Cancel accessible and allow safe archival of completed/no-speech cards during foreground browsing.
- Retain first recognition text in an optional journaled, manifest-authenticated native asset. Human text commits suggest strict one-word corrections; structural edits and Undo/Redo are excluded.
- Three distinct source cues plus Apple on-device error-correction approval permit automatic registration. Current-list dismissal retains evidence; unavailable AI retains manual suggestions.
- Preserve concurrent note registrations when applying a settings draft. Newly registered rules apply once to current captions with one text Undo; queue runs freeze the note and preference.
- Use themed correction controls, inline Add, no match-mode picker and authored Korean AI Services copy. Only Correction Notes is enabled in the AI tab group.

## Evidence status

- COR004F310 generic iOS Debug build-for-testing r3 PASS, exit0. R1 argument-order failure and r2 compilation retained. Exact tests are pending; compilation is not runtime evidence.
- Localization/document checks PASS before candidate cut. Candidate checkpoint and current-version build/test gates are pending.
- Prior candidate device facts remain in their original reports and do not prove this source.
- OPEN: exact focused tests, Apple model execution/availability, current queue/group save/reopen/UI, hands/listening, performance/memory/thermal/background, Files/Photos output and decoded alpha, 20-minute Photos input and external-editor roundtrip.
- Deferred: help/iPhone and unavailable original 21 camera MP4s, their lossless/A/V/proxy-linkage tests. LRF or synthetic results cannot close these original-input gates.
- Development install/SHA readback, main push/CI, archive/export/upload, VALID/Internal tester visibility and TestFlight client install/launch remain separate pending gates.
