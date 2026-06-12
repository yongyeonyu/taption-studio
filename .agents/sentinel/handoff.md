# Handoff Report — Sentinel (AdMob & Save-Ad Analysis)

## 1. Observation
We have completed a static codebase analysis and review of:
1. **AdMob Banner Ad Visibility**: Determining why banner ads might not display.
2. **Save-Ad 20% Probability Gate**: Understanding how the SRT save-ad 20% probability gate is implemented and verified.

## 2. Logic Chain
- For **AdMob Banner Ad Visibility**:
  - Traced the view hierarchy from `HomeBannerAdSurfaceView` (in `AdMobHomeBannerView.swift`) which decides whether to instantiate `LiveHomeBannerAdView` depending on Google UMP SDK consent status (`consentManager.canRequestAds`).
  - Verified the `HomeBannerAdPresentation` logic (in `AdMobAdapter.swift`) which determines visibility using `decision.shouldShowAd && decision.format == .banner && !adUnitID.isEmpty`.
  - Identified common blockers on real devices such as UMP consent status (`canRequestAds == false`), root view controller availability, and AdMob account configuration.
- For **Save-Ad 20% Probability Gate**:
  - Located the definition of the 20% threshold (`static let srtSaveAdProbability: Double = 0.20`) and the implementation of `requestSRTSaveAdDecision()` in `ContentViewModel+Export.swift`.
  - Traced how dependency injections `srtSaveAdGateOverride` and `srtSaveAdRandomValueProvider` in `ContentViewModel.swift` allow tests to force deterministic outcomes.
  - Examined the test suite in `ContentViewModelTests+Monetization.swift` verifying all branches of the probability gate (hit, skip, overrides, and test default).

## 3. Caveats
- No code modifications were performed during this analysis.
- Live Google Mobile Ads SDK behaviors on real devices are subject to AdMob console configuration, billing approvals, and real-time network conditions.

## 4. Conclusion
The codebase is structured to correctly toggle ads based on subscription plans, UMP consent flags, and randomized probabilistic gates. Fallbacks exist to prevent blocking core user workflows if network issues occur.

## 5. Verification Method
- Static review of `AdMobHomeBannerView.swift`, `AdMobConsentManager.swift`, `ContentViewModel+Export.swift`, and `ContentViewModelTests+Monetization.swift`.
- Inspection of the logged event signatures (e.g., `admob_home_banner_blocked`, `srt_export_requested`).
