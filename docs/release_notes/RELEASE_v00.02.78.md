# Taption 00.02.78 (282)

- Release app version: `00.02.78`
- Document version: `00.02.78-ios`
- App build number: `282`
- Request: `COR005F321` / `COR004V314` / `ALL005E320`.
- Candidate source: exact clean commit recorded before the canonical development build in `ios/Reports/COR005F321/`.

## Changes

- Make the existing Re-apply Corrections card accessible in the active Correction Notes tab. Reuse existing localization, semantic UI and saved-rule application callback. Disabled AI/provider and subtitle-learning tabs remain disabled.
- Include the project-title synchronization verified in candidate281; its earlier device proof remains linked separately.

## Evidence status

- Pre-cut source build-for-testing succeeded. AISettingsContractTests executed14/passed12/failed2/skipped0 on iPad; the two source/catalog contracts cannot access Mac repository paths on iOS (NSCocoaErrorDomain260). Preserve failures as harness prerequisites, not product failures or whole-suite PASS. Mac static equivalent checks passed72/72; they are not XCTest execution.
- Evidence: `ios/Reports/COR005F321/`. Prior281 UI host executed1/passed1/failed0/skipped0 and actual screen confirmed the inaccessible reapply action before the fix.
- Candidate282 source84009fbc55ff6cb28b2e1fc6703c80f945529ada: clean canonical build/strict signing, install registry and actual Help version/build/full-SHA readback PASS. Active saved-rule action, manual BMW correction and one Undo passed with unchanged other captions/displayed times/row IDs. UI r1 failed on a keyboard-focus command prerequisite; r2 exact RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0. Original queue/marker/suggestions restored byte-for-byte after relaunch; runtime preference identity/dates refreshed, temporary rule removed. See delivery-verdict.json and restoration-verdict.json.
- OPEN: persistent UUID/source-frame evidence, multi-child transitions, real AI quality/listening and all remaining temp.md gates. The version checkpoint was statically validated, not executed for282.
- Required original21 camera MP4, AUDI_A6, long Photos and external-editor roundtrip materials are unavailable. Original-media and owner touch/listening gates must precede final distribution.
- NOT_RUN: archive/export/upload/ASC/Internal/TestFlight282. Do not infer these from a development install.

- Phone harness follow-up HRS005F322: test-only host admits iPhone/iPad families. Reuse the validated installed app source84009fbc55ff6cb28b2e1fc6703c80f945529ada; later harness/documentation commits do not relabel that app. iPhone18 actual UI/version readback passed as detailed below; earlier destination-rejected runs executed0.

- Phone18 actual Help version/full-SHA, portrait/landscape home-file menu central taps and picker cancellation passed; exact UI host1/1 with unchanged preferences/suggestion bytes. Edited-project footer/Dynamic Type/VoiceOver remain OPEN. Phone11 signing/install prerequisites resolved using configured API authentication; later harness build embeds94338a3197035db510e12bb053c6ae61df30ad4c with unchanged app owners. Its UI runner failed biometric initialization; named selector0 despite raw runner-failure count1. Owner subsequently excluded Phone11; no further authentication/retry.
- HLP005F323: relative-cache handshake repair passed on iPad: exact HelpScreenshotCaptureUITests/testRecordRequestedHelpTutorialClip()1/1, marker/ACK and Korean home-to-Photos action observed. Retained MP4163.071667s/204frames decoded fully. Raw capture has incorrect -45-degree display matrix and sideways pixels plus long idle waits; deliverable orientation/action-only video remains OPEN. Test source716c2f584 targets com.taption.studio.tests, distinct from installed App source840. See Reports/HLP005F323/physical-ko-r2/verdict.json; no full Help completion claim.
