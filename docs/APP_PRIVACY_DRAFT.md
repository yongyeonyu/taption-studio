# App Privacy Draft

## Purpose

This document is the working draft for Taption App Store Connect App Privacy
answers. It separates the current placeholder-ad build from the future
AdMob-enabled build so that the release answer does not overstate data
collection before the real advertising SDK is integrated.

## Sources Checked

- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Apple User Privacy and Data Use: https://developer.apple.com/app-store/user-privacy-and-data-use/
- Apple App Store Connect manage app privacy help: https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- Google AdMob iOS App Store data disclosure: https://developers.google.com/admob/ios/privacy/data-disclosure
- Google AdMob UMP SDK privacy setup: https://developers.google.com/admob/ios/privacy
- ATT decision: `Docs/ATT_DECISION.md`
- Checked date: 2026-05-27

## Current Build Inventory

- Local media files: users choose SRT/video files with the iOS file picker.
- Subtitle text: parsed, edited, and exported on device.
- Video/audio waveform: decoded on device from user-selected media.
- Automation logs: JSONL files are written locally for development and contain
  app events, file-name tails, playback state, and lightweight CPU/memory
  diagnostics. They are not uploaded by the app.
- StoreKit: `Remove Ads` purchase/restore/current entitlement is checked through
  StoreKit 2. The app does not run a developer server, account system, receipt
  upload, or third-party purchase analytics in the current build.
- Ads: the current persistent top banner uses the real Google Mobile Ads SDK and
  Google UMP SDK with Taption's AdMob app ID and Home Top Banner ad unit during
  development. Export-gate flows remain placeholders. No ATT prompt,
  IDFA access, or AppTrackingTransparency usage is present.
- Analytics/crash reporting: no Firebase, Crashlytics, third-party analytics,
  or remote telemetry SDK is present.
- Permissions: no camera, location, or contacts permission is used in the
  current build. `Open Video` uses the system Photos picker and plays the
  selected video through PhotoKit without copying it into app storage.
- Speech Recognition and Microphone permission are requested only when the user
  starts live voice input for a selected `Voice input pending` placeholder
  subtitle. The current implementation keeps that flow on-device only and does
  not add an explicit network-backed speech fallback.
- Apple Speech permission copy is maintained in
  `Docs/SPEECH_PERMISSION_COPY.md`.

## 2026-06-11 Embedded Privacy Manifest Verification

The current archived app bundle includes embedded Apple privacy manifests from
the shipped third-party frameworks. These manifests are a stronger release-time
signal than the earlier placeholder draft assumptions below and must be treated
as the current App Store Connect answer baseline unless the SDK mix changes.

Verified from:

- `ios/Reports/Archives/Taption.xcarchive/Products/Applications/Taption.app/Frameworks/GoogleMobileAds.framework/PrivacyInfo.xcprivacy`
- `ios/Reports/Archives/Taption.xcarchive/Products/Applications/Taption.app/Frameworks/UserMessagingPlatform.framework/PrivacyInfo.xcprivacy`

Current embedded declarations:

- `GoogleMobileAds.framework`
  - `Device ID`
    - linked: `true`
    - tracking: `true`
    - purposes: `Third-Party Advertising`, `Developer Advertising`,
      `Analytics`
  - `Advertising Data`
    - linked: `true`
    - tracking: `false`
    - purposes: `Third-Party Advertising`, `Developer Advertising`,
      `Analytics`
  - `Product Interaction`
    - linked: `true`
    - tracking: `false`
    - purposes: `Analytics`, `Developer Advertising`,
      `Third-Party Advertising`
  - `Coarse Location`
    - linked: `true`
    - tracking: `false`
    - purposes: `Third-Party Advertising`, `Analytics`,
      `Developer Advertising`
  - `Crash Data`
    - linked: `false`
    - tracking: `false`
    - purposes: `Analytics`
  - `Performance Data`
    - linked: `false`
    - tracking: `false`
    - purposes: `Third-Party Advertising`, `Developer Advertising`,
      `Analytics`
  - `Other Diagnostic Data`
    - linked: `false`
    - tracking: `false`
    - purposes: `Third-Party Advertising`, `Developer Advertising`,
      `Analytics`
- `UserMessagingPlatform.framework`
  - `Coarse Location`
    - linked: `false`
    - tracking: `false`
    - purposes: `App Functionality`
  - `Performance Data`
    - linked: `false`
    - tracking: `false`
    - purposes: `App Functionality`
  - `Product Interaction`
    - linked: `false`
    - tracking: `false`
    - purposes: `App Functionality`

Release implication:

- The current binary can no longer be treated as `Data Not Collected`.
- The App Privacy answers must be completed from the embedded manifest set above
  before App Review submission.
- The earlier no-ATT product decision in `Docs/ATT_DECISION.md` remains useful
  for product direction, but it does not override what the embedded third-party
  privacy manifests currently declare.

## Current App Store Connect Draft

Use this draft only if the release build still matches the current inventory
above.

Status for the current repo build:

- do not reuse the placeholder-only answers once the banner SDK is present in
  the candidate binary
- use the AdMob-enabled draft delta below before any release candidate
- still recheck if server-backed speech, cloud sync, analytics, crash upload,
  or support-log upload is added before submission

### Data Collection

- Do not use this placeholder-only section for the current repo build once the
  real banner SDK is included in the candidate binary.
- Use the AdMob-enabled draft delta below, then confirm the exact SDK privacy
  report and selected ad settings before App Store submission.

### Tracking

- Uses tracking: `No`
- ATT prompt required: `No`
- `NSUserTrackingUsageDescription`: do not add for the current placeholder-ad
  build.

### Data Linked To The User

- None for the current build.

### Data Used To Track The User

- None for the current build.

### Purchases

- Do not mark developer-collected `Purchases` in the current draft.
- StoreKit is used for the `Remove Ads` non-consumable entitlement, but the
  current app does not upload purchase records to a developer server or
  third-party analytics service.
- Revisit this if server-side receipt validation, customer support upload, or
  purchase analytics is added.

### User Content

- Do not mark developer-collected `User Content` in the current draft.
- SRT text, video, audio, and waveform data are core app content, but they are
  processed locally and exported only through user-initiated iOS document
  sharing.
- Revisit this if cloud sync, support upload, AI processing, or remote backup is
  added.

### Diagnostics

- Do not mark developer-collected `Diagnostics` in the current draft.
- Local JSONL diagnostics are not transmitted by the app.
- Revisit this if Crashlytics, remote log upload, analytics, or support log
  submission is added.

## Future AdMob-Enabled Draft Delta

Apply this section when the real Google Mobile Ads SDK or mediation SDKs are
integrated. Do not use this section for the placeholder-only build.

### Data Types To Recheck

Google's current iOS disclosure guide says the Google Mobile Ads SDK may collect:

- IP address, which may estimate general location.
- Non-user-related crash logs.
- User-associated performance data.
- Device ID, including advertising identifier or app/developer-bounded device
  identifiers.
- Advertising data, such as ads the user has seen.
- User product interactions and interaction information used to improve ad
  performance.

Map those to App Store Connect data types before release:

- `Location`: likely `Coarse Location`, if Google uses IP address for general
  location.
- `Identifiers`: likely `Device ID`.
- `Usage Data`: likely `Product Interaction` and `Advertising Data`.
- `Diagnostics`: likely `Crash Data` and `Performance Data`.
- `Other Data`: recheck if the active SDK version or mediation adapter privacy
  manifest declares additional types.

### Uses

Expected uses to review with the active SDK version:

- `Third-Party Advertising`
- `Analytics`
- `App Functionality`

### Linked To User

Recheck the SDK privacy manifest and App Store privacy report when the exact SDK
version is added. Device identifiers, ad interaction data, performance data, and
advertising data may need to be marked as linked depending on Google's current
SDK declarations and selected AdMob features.

### Tracking And ATT

- The product direction is non-personalized/contextual ads first.
- `Docs/ATT_DECISION.md` currently says Taption v1 should not request ATT,
  should not access IDFA, and should not add `NSUserTrackingUsageDescription`.
- If tracking is enabled later, reopen `Docs/ATT_DECISION.md`, add
  `NSUserTrackingUsageDescription`, present the ATT prompt only at an
  appropriate moment, and mark tracking in App Store Connect.
- If the SDK or mediation combines app data with third-party data for targeted
  ads or ad measurement, treat it as tracking unless the exact Apple/Google
  guidance for the chosen configuration proves otherwise.

### UMP And Privacy Choices

- Add Google UMP SDK only in the real AdMob integration batch, not in the current
  placeholder batch.
- At launch, request consent information, present required privacy forms before
  requesting ads, and expose a privacy options entry point when required.
- Document any region-specific consent requirements separately before release.

### SKAdNetwork / AdAttribution

- When AdMob is integrated, add the required ad network identifiers and
  attribution configuration in the same batch.
- Keep `Remove Ads` active users free of banner, interstitial, rewarded, and
  export-gate ad requests.

## Privacy Policy Draft Notes

The public privacy policy URL is required for App Store distribution. The policy
should include:

- The app edits user-selected subtitle and video files locally on the device.
- The app does not create accounts in the current version.
- The app does not upload subtitle text, video, audio, waveform data, or local
  diagnostics in the current version.
- The app uses Apple StoreKit for `Remove Ads` purchases and restores.
- The free version may show ads. When real AdMob is enabled, Google's SDK may
  process ad-related data as described in the policy.
- Users can avoid ads by purchasing `Remove Ads`.
- If support log sharing is added later, it must be user-initiated and disclosed.

The current publishable text draft now lives in
`Docs/PRIVACY_POLICY_DRAFT.md`. Before release, replace the contact placeholder
with the final public support email or support form URL and publish the page on
the chosen public host.

## Release Checklist

- Confirm whether the shipping build includes real AdMob/UMP SDKs.
- Confirm `Docs/ATT_DECISION.md` still matches the shipping ad configuration.
- Confirm whether `NSUserTrackingUsageDescription` is absent unless ATT is
  actually implemented.
- Confirm no analytics/crash SDK has been added without updating this document.
- Confirm no cloud, AI upload, network-backed speech recognition, or remote
  support upload has been added without updating `User Content` and related
  disclosures.
- Recheck `NSSpeechRecognitionUsageDescription`,
  `NSMicrophoneUsageDescription`, `Docs/SPEECH_PERMISSION_COPY.md`, and App
  Privacy answers before release whenever the live voice-input scope changes.
- Generate Xcode's privacy report after third-party SDK integration and compare
  it with this draft.
- Enter the App Store Connect privacy responses only after the final binary's SDK
  list and privacy manifests are known.
