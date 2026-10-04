# Taption 00.02.68 (272)

- Release app version: `00.02.68`
- Document version: `00.02.68-ios`
- App build number: `272`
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

- COR004F310 generic iOS Debug build-for-testing r3 PASS, exit0. R1 argument-order failure and r2 compilation retained. Physical271 focused run executed130:129 passed/1 path-alias assertion failed/0 skipped; all16 requested suite/checkpoint selectors appeared. Correction-specific tests passed. The canonical-path assertion was repaired; source checks are separately accounted on Mac.
- Localization/document checks PASS before candidate cut.272 focused iPad execution19/19 PASS,0 failures/0 skipped,4 requested suite/checkpoint selectors matched. The exact canonical-path regression and current-version checkpoint passed. Mac source-equivalent checks76/76 PASS are static assertions, not named Swift execution.
- Follow-up: align Add-button validation with the core single-word policy. New272 distinguishes this UI change; original271 failure evidence is retained.
- Prior candidate device facts remain in their original reports and do not prove this source.
- Apple device probe: available, English supported; synthetic teh→the approved. This single example does not close actual Korean/English classification quality, automatic application or user listening gates.
- Physical UI runner initialization failed while enabling automation mode. Requested RemoteControlUITests/testRemoteControlSession() executions0; one harness initialization failure retained. Old command responses excluded. Device prerequisite confirmation requested before retry.
- OPEN: installed app full-SHA screen/log readback, current queue/group/recognition-original save/reopen/UI, hands/listening, AI classification quality, performance/memory/thermal/background, Files/Photos output and decoded alpha,20-minute Photos input and external-editor roundtrip.
- Deferred: help/iPhone and unavailable original 21 camera MP4s, their lossless/A/V/proxy-linkage tests. LRF or synthetic results cannot close these original-input gates.
- Development build/signing/install/launch and installed registry00.02.68(272) PASS,builtByDeveloper=true. Current stopped queue has23 ready/20 archived items and resumeOnForeground=false; this is not a fresh analysis run.
- Normal main push confirmed remote source SHA dd14095865b7cb8898bbdbeceb9f2010a6d676ba. Branch API reports protected=false; no CI runs listed; no bypass used.
- Archive/export exit0; signed archive and IPA version/build/full SHA match candidate. IPA SHA25638c5ea82874eb2d6e80c6c7a6b83830bc7d77b50c28dd540b883f60877cc3cd4. SpeechRuntimeKit SwiftCompile exit0/no-output diagnostic retained despite successful final archive.
- Upload exit0; build8f01695d-31a1-4d62-b094-0f17e9a99af1 is00.02.68(272)/VALID/not expired. Internal group API readback confirms this build and1 tester; no additional tester pages. Manual relationship POST returned422,but the authoritative readback already contained the build. English/Korean beta notes saved.
- OPEN:Internal group/tester screen readback awaits Chrome sign-in; TestFlight client install/origin/launch remains separate from the developer install. Current-session evidence:ios/Reports/ALL004E311/.
- Resume preflight:Mac developer tools enabled; automation disabled with authentication not required. iPad lock query/DDI usable confirmed independently. Apple passkey Touch ID awaits human authentication. Existing272 Debug app/test-host provenance still matches dd14095865b7cb8898bbdbeceb9f2010a6d676ba; r2 test-without-building prepared,not executed. No app-source change,rebuild or duplicate upload.
