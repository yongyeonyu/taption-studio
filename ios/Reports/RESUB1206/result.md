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
