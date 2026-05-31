# ATT Decision

## Decision

Taption v1 should not request App Tracking Transparency permission.

The default ad strategy is non-personalized/contextual ads first. The app should
not access IDFA, should not add `NSUserTrackingUsageDescription`, and should not
combine app data with third-party data for cross-app or cross-website tracking
in the current placeholder-ad build or the first real AdMob integration plan.

If a future monetization batch needs personalized ads, cross-app ad measurement,
mediation behavior that creates shared identity, or any IDFA access, that batch
must reopen this decision before implementation.

## Sources Checked

- Apple App Tracking Transparency: https://developer.apple.com/documentation/AppTrackingTransparency
- Apple User Privacy and Data Use: https://developer.apple.com/app-store/user-privacy-and-data-use/
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Google AdMob non-personalized ads: https://support.google.com/admob/answer/10833943
- Checked date: 2026-05-26

## Rationale

- Apple requires ATT when user or device data from the app is used to track the
  user across other companies' apps or websites, including ad targeting,
  advertising measurement, or sharing with a data broker.
- Apple requires a purpose string and user permission before IDFA can be used;
  without permission the advertising identifier value is unavailable for
  tracking use.
- Apple says developers are responsible for third-party SDK behavior and App
  Store privacy answers must include third-party partner practices.
- Google describes non-personalized ads as contextual rather than based on a
  user's past behavior, and states that interest-based audience targeting is not
  used for those requests.
- Taption's product promise is a fast local subtitle editor. The safest
  launch path is to keep editing, playback, file import, SRT export, and Remove
  Ads independent from tracking consent.

## Current Build

- Real Google Mobile Ads SDK is integrated for the persistent top banner.
- Real Google UMP SDK is integrated for consent refresh and privacy options.
- `GADApplicationIdentifier` is present and currently uses Taption's AdMob app ID in development builds.
- `SKAdNetworkItems` is present with Google's identifier in the current development plist.
- No `NSUserTrackingUsageDescription` is present.
- No ATT prompt is presented.
- No IDFA access is implemented.
- The top banner may perform Taption AdMob banner requests. Export-gate ads still use placeholder flows.

Current App Store Connect privacy draft remains:

- Tracking: `No`
- ATT prompt required: `No`
- Product page label: do not keep `Data Not Collected` once the real ad SDK
  build is the shipping candidate; use the AdMob-enabled privacy draft instead.

## First Real AdMob Integration Policy

When the real AdMob SDK is introduced:

- Keep requests non-personalized/contextual by default.
- Add Google UMP only as the consent/privacy choices layer, not as permission to
  override ATT.
- Do not import `AppTrackingTransparency` or `AdSupport` unless a new approved
  task explicitly enables tracking.
- Do not add `NSUserTrackingUsageDescription` unless the app will present ATT.
- Do not gate editing, export, or Remove Ads purchase/restore on tracking
  consent.
- Keep `Remove Ads` active users free of interstitial, rewarded, and export-gate
  SDK ad requests. The persistent top banner remains visible by product policy.
- Update App Privacy labels from the exact SDK version, privacy manifest, and
  Xcode privacy report before release.

Expected App Store privacy recheck areas for real AdMob:

- `Location`: coarse location may be inferred from IP address.
- `Identifiers`: device or advertising identifiers may be declared by the SDK.
- `Usage Data`: product interaction and advertising data may be declared.
- `Diagnostics`: crash and performance data may be declared.
- `Tracking`: keep `No` only if the final SDK configuration does not perform
  Apple-defined tracking.

## Reopen Criteria

Reopen this decision before implementation if any of the following becomes true:

- Product wants personalized ads.
- Product wants cross-app or cross-website ad measurement.
- Product wants mediation adapters that share identifiers for targeting or
  measurement.
- The SDK or privacy manifest requires IDFA access.
- A third-party SDK creates a shared identity across apps or websites.
- App Store Review, legal review, or Google policy review requires ATT for the
  chosen configuration.

## Future ATT Implementation Checklist

Only use this checklist after the decision is reopened and tracking is approved.

- Add `NSUserTrackingUsageDescription` with a concise English purpose string.
- Add the AppTrackingTransparency framework and request authorization at a
  contextually appropriate moment.
- Never manipulate, gate, or incentivize the user into accepting tracking.
- Respect denied/restricted/not-determined states.
- Mark tracking in App Store Connect.
- Update `Docs/APP_PRIVACY_DRAFT.md`, Help Privacy content, automation logging,
  and tests in the same batch.
- Add a regression check that the app does not request ads with tracking signals
  before authorization is granted.

## Verification Gate

Before any release candidate:

```bash
test -f Docs/ATT_DECISION.md
rg -q "Taption v1 should not request App Tracking Transparency permission" Docs/ATT_DECISION.md
rg -q "non-personalized/contextual ads first" Docs/ATT_DECISION.md
! rg -q "NSUserTrackingUsageDescription|ATTrackingManager|ASIdentifierManager" iPadSubtitleEditor iPadSubtitleEditor.xcodeproj -g "*.swift" -g "*.plist" -g "*.pbxproj"
```
