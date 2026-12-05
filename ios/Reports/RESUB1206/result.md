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
