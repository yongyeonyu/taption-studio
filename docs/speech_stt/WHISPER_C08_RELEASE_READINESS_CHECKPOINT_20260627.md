# Whisper C08 Release Readiness Checkpoint

Date: 2026-06-27

## Scope

- Closed the repo-side release readiness item from `docs/speech_stt/Whisper_STT.md`.
- First public release policy is now paid upfront with no user-visible ad,
  ad-consent, ATT, or `Remove Ads` IAP surfaces.
- External App Store Connect price selection remains an account-side release
  step and was not changed from the repo.

## Implementation

- Added `FirstPublicReleasePolicy`.
- Release runtime resolves the default free base state to
  `paid_upfront_app/remove_ads`.
- Launch interstitial forcing, ad preload, StoreKit product load/purchase/
  restore, and ad privacy options are suppressed by the first public release
  policy outside XCTest.
- App Store metadata/review notes now describe a paid upfront iPad subtitle
  editor with included on-device Recognition and no first-release IAP.
- Help privacy copy no longer describes the first public release as a free
  ad-supported app.
- `docs/project_reference/COMPATIBLE_DEVICES.md` records the Recognition model/resource policy.

## Subtitle-Side Recognition Menu Follow-Up

- Hardened the subtitle-track Whisper menu so Start Recognition requires a
  downloaded selected model.
- The menu status now shows selected model download state.
- Model deletion now removes selected model candidates only and never falls
  back to deleting the whole `WhisperModels/Menu` directory.

## Evidence

- `docs/validation_evidence/whisper_release_readiness_proof.json`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MonetizationStateTests/firstPublicReleasePolicyUsesPaidUpfrontNoAdRuntimeState -only-testing:TaptionTests/ContentViewModelTests/firstPublicReleasePaidStateSuppressesAdSurfacesAndUnlocksRecognition -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsFreeAdGateBeforeExportSheet -quiet`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteRemovesSelectedModelDirectoryOnly -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
- `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`

## Next Whisper Item

`docs/speech_stt/Whisper_STT.md` now continues with `Post-v1 correction`.
