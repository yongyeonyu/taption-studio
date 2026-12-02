# FREREL1201 — First public release ships free (launch promotion)

Owner, 2026-12-01: "이번주에 일단 무료로 출시하자". Choices (multiple choice):
all features free; copy says "출시 기념 무료" / "free as a launch promotion";
cut a new candidate and upload it to TestFlight (`build_testflight.sh --authorized`).

## Cause

The source and docs described a paid-upfront release (US$14.99): Help privacy
slide 7, `AppStoreSubmissionMetadata.priceTier`, the App Store description and
review notes, `MONETIZATION_AND_HELP_POLICY.md`, `ACTION_ITEMS.md` RB-002.

## Solution (`98f0d92ac`)

- Help slide `help-privacy-policy-slide-7` (eng/kor, `Language/screens/help.json`
  plus the `HelpContent.swift` fallback):
  - en: "FINALiER is free as a launch promotion. This release has no in-app
    purchase, subscription, advertising, ad SDK, or ATT/ad-consent flow."
  - ko: "FINALiER는 출시 기념으로 무료입니다. 이 릴리스에는 인앱 구매, 구독, 광고,
    광고 SDK 또는 ATT·광고 동의 흐름이 없습니다."
- `AppStoreProductPageCopy`: price tier `Free (launch promotion)`, description and
  review notes say "free as a launch promotion"; Auto Caption "included at no
  charge". Tests assert the new wording and that "paid" no longer appears.
- Not changed, on purpose:
  - `PaidPublicReleasePolicy.isPaidUpfrontApp = true`: it feeds
    `isPremiumActive` (`ContentView.swift`), so `false` would lock features.
  - Unreachable strings: Luma "paid beta" message (Luma is always enabled) and
    the internal-build plan switch.
  - The four iPhone-era audit/packet scripts (`audit_paid_public_release_surface.py`
    and friends) stay as they are until the iPhone release (owner 2026-11-16);
    they still expect paid wording and "iPad and iPhone".
- `build_localization.py check`: catalog and generated resources match.

## Owner-only steps in App Store Connect

1. Pricing and Availability → price **Free** (USD 0), all countries you want.
   No paid-apps agreement, tax or bank form is needed for a free app.
2. Select the uploaded build (00.03.77 (383) once it is VALID).
3. Korean/English description: the App Store text is in
   `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`; it now says
   free as a launch promotion.
4. Privacy label: the source still says `Data Not Collected`, but problem
   reports now go to PostHog (`BGXPOS1126`) → choose "Diagnostics, collected,
   not linked to identity" (`test.md` W7). The review notes still mention email
   problem reports; correct that line when entering it.
5. Screenshots, support/privacy URLs (`PV-004`), then Submit for Review.

## Evidence

- Full unit suite on `98f0d92ac` (simulator E71E995E, `run_full.sh`): Swift
  Testing 8559 tests in 679 suites passed (1 known issue); XCTest 673 executed,
  27 skipped, 0 failures (`full1.log`).
- Cut `157c384b4` 00.03.77 (383); `validate_version.sh` OK.
- `build_testflight.sh --authorized` (`testflight.log`): pre-flight 9/9,
  Release stack gate passed at 896 KB, archive and IPA readback
  com.taption.studio 00.03.77 (383), upload accepted, BUILD-STATUS VALID and
  IMPORT-STATUS VALID (`ios/Reports/TestFlight/00.03.77-383.json`). Archive
  and IPA: `/Volumes/TaptionScratch2/FREREL1201/`.

- Direct install of the exported App Store IPA on the iPad (`install.log`,
  2026-12-01): refused with `ApplicationVerificationFailed` (App Store
  distribution signing installs only through TestFlight/App Store). The iPad
  still runs 00.03.76 (382) (`readback.log`); it was only launched.
- Same 383 source on the iPad by cable (`devbuild.log`, `devinstall.log`): HEAD
  `805b811f4` has no app-source diff from the cut `157c384b4`; Debug `-O`
  device build (`build_xcode27_device.sh`) installed over the existing app,
  readback FINALiER com.taption.studio 00.03.77 (383) (`devreadback.log`),
  launched to the home screen with the owner's recent projects intact
  (`launch383.png`). This is not the TestFlight binary.

## App Store submission attempt (owner: "383 심사 ㄱㄱ", 2026-12-01)

Read through the App Store Connect API (`asc.py`, committed key; JSON in this
folder):

- App 6797375445 FINALiER; App Store version `1.0` in PREPARE_FOR_SUBMISSION,
  no build attached; build 383 is VALID (`builds.json`, `versions.json`).
- 18 version localizations with description, keywords, URLs; screenshots for
  en-US and ko (5 × iPad 12.9", COMPLETE); app-info privacy URL present in all
  18 locales; category Photo & Video; encryption exempt.
- **Price changed to Free**: manual prices were US$14.99 and ₩22,000; now one
  manual price, USA $0.0 base, applied everywhere (`price_before.json`,
  `price_set.json` 201, `price_after.json`).

Not done, and why:

- Age rating questionnaire (all answers empty): the PATCH with "none / no"
  answers was refused by the session's permission classifier as a declaration
  in the owner's name. Not retried.
- Blockers that need the owner:
  - Version string: ASC says `1.0`, the build says `00.03.77`; Apple attaches
    only a build whose version matches. `validate_version.sh` enforces
    `NN.NN.NN`.
  - App Review contact (name, phone, email): empty.
  - Availability: no `appAvailabilities` resource yet, so no territory.
  - Content rights declaration: unset.
  - App Privacy: web form only (no API). 383 sends anonymous problem reports to
    PostHog (no media, no distinct person) and can run a user-key connection
    check to Anthropic that carries no project content.
- Review notes to enter (corrects the email line in `AppStoreProductPageCopy`):
  "Diagnostics stay on the device unless the user sends a problem report; a
  report carries app/device diagnostics only (no media, subtitle text or
  identity) to our diagnostics service. An optional own-key AI connection check
  in Settings sends no project content."

### 383 cannot be submitted (found 2026-12-01)

- ASC version string changed `1.0` → `00.03.77` (`version_set.json`, 200).
- Attaching build 383 failed twice: 409 `ENTITY_ERROR.RELATIONSHIP.INVALID`
  "The specified pre-release build could not be added" (`build_attach.json`).
- Cause: build 383 has `buildAudienceType: INTERNAL_ONLY`, because
  `ios/Config/ExportOptions.AppStoreConnect.plist` sets
  `testFlightInternalTestingOnly = true`. Apple never lets an internal-only
  build go to App Review; every build from this pipeline (370–383) is the same.
- Fix needs a new build number: export with that key `false` (or absent), cut
  build 384, upload, attach. That is a new upload and needs the owner's go.
- Source fix (not committed, not uploaded): the plist key is now `false`;
  new `CommittedExportOptionsTests` in `test_appstoreconnect_config.py` failed
  before the change and passes after (28/28, `exportoptions_test.log`).

### 384 uploaded and attached

- Owner chose "1" (cut 384 and upload). Export fix `1c4c60809`, cut
  `8fb903cf0` (build 383 → 384, version 00.03.77).
- `build_testflight.sh --authorized` (`testflight384.log`): first three runs
  stopped before archiving (no simulator named "iPad…", stack-gate
  DerivedData unset, then a corrupt module cache in `dd-relstack`); the fourth,
  with `TAPTION_STACK_GATE_SIMULATOR=E71E995E…` and a fresh
  `/Volumes/TaptionScratch2/FREREL1201b/dd-stack`, passed the stack gate at
  896 KB, archived, read back the IPA as 00.03.77 (384), uploaded, and reported
  build=VALID import=VALID (`ios/Reports/TestFlight/00.03.77-384.json`).
- ASC: build 384 `buildAudienceType: APP_STORE_ELIGIBLE` (`build384.json`);
  attached to App Store version 00.03.77 (204), read back 384
  (`build384_readback.json`).
- Still owner-only before Submit: age rating, App Review contact, territories,
  content rights, App Privacy, review notes text above.

## Remaining gates

- Internal tester visibility in TestFlight and install/launch on the iPad through
  the TestFlight app (owner's hands; a cable install cannot do it).
- Install from TestFlight on the iPad and the open physical gates (`RB-001`,
  `RB-003`, `RB-004`, `PV-*`): the owner decides which to accept for a free
  launch this week.

## 00.03.78 (385) uploaded and attached (2026-12-02)

- TestFlight: `build_testflight.sh --authorized`, attempt 7, exit 0: Release
  stack gate passed at 896 KB, archive, IPA readback 00.03.78 (385), upload
  accepted, delivery VALID/VALID (`ios/Reports/TestFlight/00.03.78-385.json`,
  log `ios/Reports/TF385/testflight7.log`).
- Attempts 2–6 failed before archive, nothing uploaded:
  - 2: a damaged object on the work volume (`ld -r` scan).
  - 3, 4, 5: the per-user process limit (2,666 of 2,666 processes, about
    2,200 of them from 8 booted simulators). The errors were "The Xcode build
    system has crashed" and "unable to spawn process '/usr/bin/codesign'
    (Resource temporarily unavailable)". On the owner's word 7 simulators
    were shut down; only E71E995E stayed on.
  - 6: the build system crashed again at 478 processes. The gate was given a
    fresh DerivedData (`/Volumes/TaptionScratch2/TF385/stack-dd2`) and
    attempt 7 passed. The cause is most likely damaged state in the old
    `stack-dd`; not proven.
- App Store Connect: build `f03dcea7-ff88-4837-9839-849537574edb` (385, VALID,
  `usesNonExemptEncryption` false) attached to version
  `f131e20c-a362-475d-88b9-c603f524d271` (00.03.78, PREPARE_FOR_SUBMISSION):
  PATCH 204, readback `build385_readback.json`.
- Remaining:
  - Owner: age rating, content rights, App Privacy, review contact
    (`owner_asc_sheet.md`), and Submit for Review.
  - Owner: install 385 from TestFlight on the iPad (install readback after).
  - The 9 unclassified iPad basic tests (`IPDXCU1201`).
