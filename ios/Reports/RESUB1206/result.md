# RESUB1206 — Guideline 2.1 "Information Needed": review notes and recording script

Date 2026-12-06. Source reads only (`337bd11d9` = 385, `e944a4ae0` = 386 cut). No build, no device, no App Store Connect call.

## Cause
00.03.78 (385) was returned under Guideline 2.1 Information Needed. Apple asks six items in the App Review Notes: screen recording, purpose and audience, setup and sample files, external services, regional differences, regulated/third-party material.

## Solution
- `review_notes_en.txt`: English answer to all six items, 3,870 characters (limit 4,000), three placeholders for the owner (`[RECORDING_URL]`, `[IPAD_MODEL]`, `[VERSION]`). Written for a paid upfront, iPad-only release.
- `recording_script_ko.md`: 11-scene iPad recording script for the owner.

## Evidence (386 source)
- External hosts in app code: `us.i.posthog.com` (`BugReportPostHogSender.swift`, consented problem report), `huggingface.co` (model file downloads: `SpeakerDiarizationEngineArtifactManifest.swift`, `AIModelCatalogStore.swift`, Whisper download cache), `api.anthropic.com` (`ExternalAIClaudeTransport.swift`).
- AI tab closed in Release: `EditorSettingsPopupView+AISettings.swift` `showsExternalAIConnectionPreview` is `false` outside DEBUG; `visibleCategories` drops `.ai`.
- Sample: first-start welcome "Learn on a sample (2 minutes)" (`help.welcome.sample`), `prepareHelpExampleProject`; present in 385 and 386.
- Permissions: Photos, Photos add, Speech Recognition, Microphone (`Info.plist`).

## Findings
- 386 is not uploaded: `/Volumes/TaptionScratch2/FREREL1205/testflight.log` ends after pre-flight at "Release stack gate" (2026-12-05 23:07 KST); no delivery evidence. Branch `claude/project-thread-1ekwyj` is not merged to main.
- Both 385 and 386 say "FINALiER is free as a launch promotion" in Help > Privacy Policy slide 7 (`help-privacy-policy-slide-7`, English and Korean) and `AppStoreProductPageCopy.swift`. The store price is paid (KOR 22,000, `STOREKO1204`). Not changed here.
- Button positions in the script were not checked on a device.

## Remaining gates (owner)
Choose the build; record on the iPad; fill the placeholders and paste the notes; resubmit.

## Paid copy (owner 2026-12-06: "무료 말고 그냥 유료로 내자")
- Cause: `98f0d92ac` (`FREREL1201`) changed Help privacy slide 7 and the App Store copy to "free as a launch promotion"; the store price is paid.
- Change: restored the pre-`98f0d92ac` paid wording in `Language/screens/help.json` (`help-privacy-policy-slide-7`, source/eng/kor), `HelpContent.swift`, `AppStoreProductPageCopy.swift` (price tier, description, two review-note lines), the generated `LanguageCatalog.json` and `en`/`ko` `Localizable.strings`, and `AppStoreProductPageCopyTests.swift`. `MONETIZATION_AND_HELP_POLICY.md` and `COMPATIBLE_DEVICES.md` say paid upfront.
- Staging: the three generated files carried another session's uncommitted edits, so the commit holds `HEAD` plus this replacement only; the catalog signature was regenerated from an export of that state (`/Volumes/TaptionScratch2/RESUB1206/idx`, `build_localization.py check` passes there and in the working tree).
- Not changed: `ACTION_ITEMS.md` (another session's uncommitted edits; `RB-002` still says free), the 386 cut on `claude/project-thread-1ekwyj`, App Store Connect.

## Test run (2026-12-06 10:05 KST, iPad simulator `E71E995E`, under `build_lock.sh`)
- `sim2` (`sim2.log`, `sim2.xcresult`): `AppStoreProductPageCopyTests` and `HelpContentTests`, 29 tests in 2 suites passed. Tree: local main `a4a623cab` (contains `21aa50955`) with another session's uncommitted doc edits.
- `sim1` was interrupted when the earlier session ended (`** BUILD INTERRUPTED **`); it is not evidence.
- Not run: the test with the fix disabled (the change is copy plus its pinned test), any device check.
- 387 (`00.03.79`, cut on `claude/project-thread-1ekwyj` from `fdb6b7c87`) is owned by the upload thread; its log stopped after the Release stack gate at 03:15 KST.

## 387 delivered; App Store Connect read (2026-12-06 11:24–11:40 KST)
- 00.03.79 (387) TestFlight delivery VERIFIED, build and import VALID
  (`/Volumes/TaptionScratch2/FREREL1205/wt/ios/Reports/TestFlight/00.03.79-387.json`,
  delivery `6f0882a8-f782-48ca-94e8-d21cb01c847e`). Internal-disk build folder (11 GB) deleted after the run.
- Owner: 387 installed from TestFlight on the iPad and recorded (2026-12-06).
- ASC read only (`asc/`): version `f131e20c…` is still `00.03.78`, REJECTED, build 385 attached,
  old review notes; review submission `ef6779ae…` UNRESOLVED_ISSUES.
- iPad for the notes: iPad Pro (12.9-inch) (6th generation), iPadOS 27.3 (devicectl).
- To resubmit: version string → 00.03.79, attach 387, notes with the recording URL, submit.
  Each needs the owner's word; the recording URL comes from the owner.

## Simulator recording of 387 (2026-12-06 21:37–21:43 KST)
- Owner chose option 2: submit a simulator screen recording, notes say "screen recording" without a physical-device claim.
- Build: `git archive 2820a268a` snapshot at `/Volumes/TaptionScratch2/RESUB1206/src387`, Release-iphonesimulator,
  `00.03.79 (387)`, installed on `SPKLAN1128-iPad` (iOS 27.0, landscape).
- File: `FINALiER_review_recording_387.mov` (beside this report and in `/Volumes/TaptionScratch2/RESUB1206/rec/take1.mov`),
  H.264, 2752x2064 after rotation, 291.6 s, 10.8 MB. Frames at 3/60/120/180/250/285 s checked (`rec/grid.jpg`).
- Shows: Home with recent projects, the built-in English sample, playback, a subtitle text edit (undo badge 2),
  SRT export saved to Files ("SRT saved"), a video opened from Photos and appended, on-device Auto Caption
  (Small Multilingual) running to 35 %.
- Weak points: Auto Caption on the simulator writes Korean text for the English clip; the Home screen shows
  the sample project's Mac path. Notes section 1 now lists only what the recording shows.
- Not covered: physical-device recording (another session notes the owner recorded 387 on the iPad; that file
  is not in this tree), video export.

## App Store Connect prepared for resubmission (2026-12-06 22:00 KST, owner: "시물레이터 녹화")
- API (`ios/Reports/FREREL1201/asc.py` under python3.14), evidence in `asc2/`:
  version `f131e20c…` versionString 00.03.78 → 00.03.79 (200), build 385 → 387 `6f0882a8…` (204),
  review notes = `review_notes_en.txt` (200, 3,925 chars), recording uploaded as review attachment
  `c6519098…` (10,803,932 bytes, md5 checked, state COMPLETE).
- Readback: 00.03.79 PREPARE_FOR_SUBMISSION with 387; review submission `ef6779ae…` still UNRESOLVED_ISSUES.
- Remaining: submit for review — needs the owner's explicit word.

## Edited recording and resubmission (2026-12-06 23:06 KST, owner: "1" = replace the attachment and submit)
- Owner asked for cuts, speed-up and a promo look. `FINALiER_review_recording_387_edit.mp4` (52.5 s, 1920x1440, 4.9 MB)
  built by `edit_build.sh` from take1 plus take2 (11 s of playback, recorded 22:13 because take1 has no playback).
  Home project-location line blurred; the Auto Caption result (Korean text for the English clip on the simulator) cut.
  The Photos picker and the Files save sheet are not captured by `simctl recordVideo`, so they are absent.
- ASC: notes line 1 updated (3,980 chars); old attachment `c6519098…` deleted (204); new attachment `598f7106…`
  uploaded, md5 checked, COMPLETE.
- Submit: first PATCH `submitted` returned 409 "Version is not ready"; the rejected item had to be marked
  `resolved` first (PATCH reviewSubmissionItems → READY_FOR_REVIEW), then submit returned 200,
  review submission `ef6779ae…` WAITING_FOR_REVIEW, submittedDate 2026-12-06T14:06:40Z.
- Readback: version 00.03.79 with 387, state WAITING_FOR_REVIEW.
