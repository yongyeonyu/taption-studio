# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.19) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은
  [history_ledgers_20260628/complete_action_item_complete.md](../archive_legacy/history_ledgers_20260628/complete_action_item_complete.md)로
  이관하여 보존한다.

## 이관 메모
- 2026-06-27 기준으로 `01.00.18 (74)` 이전 완료 항목들을
  `docs/archive_legacy/history_ledgers_20260628/complete_action_item_complete.md`로
  분리 이관했다.

## 2026-07-03

- `App Store public support/marketing URL rendered proof closeout`
  - 완료: failing Notion Help/Support URL proof was replaced with a public
    GitHub support repository rendered page. `marketingURL` and `supportURL`
    now point at `https://github.com/yongyeonyu/taption-support`, whose README
    renders visible `Taption`, `Help`, and `Auto Caption` content.
  - 산출물:
    - source URL owner:
      `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
    - render proof:
      `docs/validation_evidence/app_store_url_render_proof_20260703.json`
    - public support repo:
      `https://github.com/yongyeonyu/taption-support`
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_app_store_support_page_artifact.py`
      passed
    - `python3 ios/Scripts/audit_app_store_support_page_artifact.py --page docs/validation_evidence/taption_help_support_page_candidate_20260702.html --require-pass`
      passed
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --require-pass`
      passed
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`
      passed with no findings
    - `git diff --check` passed
  - 이관: `app-store-closeout` remains live for actual App Store Connect
    account-side metadata, privacy answers, screenshots, review notes, and paid
    pricing tier proof. GitHub Pages for the support repo was attempted but not
    used because Pages deployment failed; the public GitHub README URL is the
    verified current support/marketing URL.

- `v01.00.53 TestFlight internal release closeout`
  - 완료: release candidate `01.00.53 (110)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the hidden/internal STT2 queued-UI mitigation into the internal
    TestFlight delivery train while keeping public/default Recognition
    single-model and the high-tier STT1+STT2+VAD ensemble safely blocked.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.53-110.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.53-110/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.53.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `3bccbdaa-5b0a-415f-b9f5-77f7b08457a7`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.53`
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
      passed
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
      passed with `status=blocked`, `safely_blocked=true`, and no findings
    - focused Swift version and STT2 queued UI tests passed on iPad Air 13-inch
      (M4) simulator
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: build110 release delivery proof does not replace connected-iPad
    behavior proof. High-tier STT public/default exposure remains blocked until
    owner enablement and fresh connected-device Large prepare mitigation proof.

- `v01.00.52 TestFlight internal release closeout`
  - 완료: release candidate `01.00.52 (109)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the NLE completion closeout and physical XCUITest
    preflight-reporting hardening into the internal TestFlight delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.52-109.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.52-109/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.52.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `1d016cc5-0c13-49b8-bdab-2b44b1ed5677`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.52`
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py ios/Scripts/test_write_comprehensive_xcui_device_report.py ios/Scripts/test_audit_xcui_automation_mode_preflight.py`
      passed
    - focused Swift version test passed on `CodexIPad`
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: build109 release delivery proof does not replace the build108
    connected-iPad NLE behavior baseline. Touch latency remains blocked on host
    Automation Mode until physical XCUITest can enter the test body.

## 2026-07-02

- `Complete NLE 100 percent playback optimization closeout`
  - 완료: `complete-nle-100-percent-playback-optimization` is removed from the
    live queue. Current-head completion audit is now `complete` with counts
    `proved=15`, `partial=0`, `unproved=0`.
  - 증거:
    - NLE playback matrix:
      `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T152900Z-build108/`
    - strict real-device proof gate:
      `ios/Reports/Logs/current-head-final-nle-real-device-proof-20260702T152900Z-build108-cpu66-manifest.json`
    - visual proof:
      `ios/Reports/BetaDeviceTest/current-head-nle-visual-proof-20260702T153100Z-build108/`
    - AV1 route/cancel proof:
      `ios/Reports/NLEValidationMatrix/current-head-av1-route-proof-20260702T153300Z-build108/`
    - visual evidence manifest:
      `docs/validation_evidence/nle_real_device_visual_proof.json`
  - 결과: snap-on/off playback summaries recorded failures `[]/[]`,
    display/source/observer `120/30/30`, frame drops `0/0`, boundary crossings
    `70/70`, subtitle count max `48/48`, codec route records `5/5`, CPU p95
    `54.6/55.9`, and SwiftUI publish events `0/0`.
  - 결과: visual proof passed all required scenarios:
    `segment_fill_border`, `playhead_tail`, `resize_dashed_preview`,
    `move_guide`, `arrow_diamond_handles`, and `keyboard_focus_edit_mode`.
  - 결과: AV1 route/cancel proof passed with route and cancel analysis failures
    `[]`, assertion failures `0`, workflow failures `0`, visual snapshot
    failures `0`, and nominal thermal end in the proof logs.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py`
    - `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --require-launched`
    - `python3 ios/Scripts/audit_nle_real_device_visual_proof.py --repo-root . --require-pass`
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --require-complete`
  - 이관: next live action item is
    `touch-latency-procreate-class-input-pipeline`; the current NLE proof is a
    playback/visual/AV1 baseline and does not replace touch-drag latency proof.

- `RNNoise App Review/privacy wording documented gate`
  - 완료: RNNoise remains hidden/internal, but the future App Review/privacy
    wording draft is now documented in
    `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`.
  - 완료: `audit_rnnoise_source_model_acceptance.py` now separates documented
    wording from approval. Current evidence reports
    `app_review_wording_documented=true` and `privacy_wording_documented=true`,
    while `app_review_wording_approved=false` and
    `privacy_wording_approved=false` keep the source/model acceptance gate
    blocked.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`
    - `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`
    - `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`
    - `git diff --check`
  - 이관: `rnnoise-audio-noise-reduction` remains live for model license
    acceptance and connected/low-end playback/edit performance proof before any
    app-target integration or user-visible UI.

- `Recognition model lifecycle fail-closed refresh for 01.00.51`
  - 완료: latest `01.00.51 (107)` source still keeps Medium runtime download
    fail-closed until connected-iPad manifest-accepted Medium download proof and
    post-relaunch Small/Medium/Large no-redownload proof both exist.
  - 완료: model version/update state remains covered: installed cache hydrate
    restores installed/available version info and exposes update-available state
    without treating stale install-info as a new download requirement.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`
    - `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --repo-root .`
      intentionally exited `5` with 7/7 proof cases passing and only the Medium
      manifest-accepted download plus post-relaunch Small/Medium/Large proof
      gates false.
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -derivedDataPath ../Reports/DerivedData/recognition-lifecycle-010051 -only-testing:TaptionTests/ContentViewModelTests/whisperMenuHydratesInstalledModelCacheAndVersionInfoFromDisk -only-testing:TaptionTests/ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder -only-testing:TaptionTests/ContentViewModelTests/whisperMenuMediumDownloadIsBlockedUntilManifestProof -only-testing:TaptionTests/ContentViewModelTests/mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteUnavailableMediumCleansAliasCache -quiet`
  - 이관: `recognition-model-lifecycle-hardening` remains live for actual
    connected-iPad Medium manifest-accepted install/relaunch proof.

- `v01.00.51 TestFlight internal release closeout`
  - 완료: release candidate `01.00.51 (108)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the high-tier STT2 public-exposure fail-closed gate and
    RNNoise review-wording release-surface guard into the internal TestFlight
    delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.51-108.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.51-108/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.51.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `ff2ad44f-c769-4ad9-b472-92711c844b2d`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.51`
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
      passed
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
      passed with `status=blocked`, `safely_blocked=true`, and findings `[]`
    - focused Swift version/STT2 gate tests passed on `CodexIPad`
    - RNNoise source/model acceptance and release-surface audits passed in the
      expected blocked/no-public-surface state
    - generic iOS build passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `High-tier STT2 public exposure fail-closed gate`
  - 완료: high-tier STT1+STT2+VAD final assembly proof는 유지하되, public/default
    앱에서는 STT2 candidate control과 compact STT2 status가 노출되지 않도록
    internal build gate 뒤로 닫았다. Bottom auto-caption menu, popup, timeline
    fallback menu, and accessibility value all omit STT2 controls/status unless
    `internalBuildConfiguration` is present.
  - 완료: non-internal ViewModel STT2 candidate toggle은
    `whisper_menu_stt2_candidate_toggle_ignored` / `internal_only`로 거부한다.
  - 검증:
    - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
    - `git diff --check`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -derivedDataPath ../Reports/DerivedData/high-tier-stt2-gate -only-testing:TaptionTests/ContentViewModelTests/whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime -only-testing:TaptionTests/ContentViewModelTests/whisperMenuRejectsSTT2CandidateOutsideInternalBuild -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStartLogsFixedSTT2CandidateWhenEnabled -only-testing:TaptionTests/ContentViewModelTests/whisperMenuIgnoresBusySTT2ToggleWithNotRunDiagnostics -quiet`
  - 이관: high-tier ensemble itself remains live until explicit owner
    enablement and cold Large prepare mitigation are complete.

- `v01.00.50 TestFlight internal release closeout`
  - 완료: release candidate `01.00.50 (106)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
    This carries the iPad portrait keyboard/touch proof closeout into the
    internal TestFlight delivery train.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.50-106.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.50.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
    - binary-size evidence:
      `docs/validation_evidence/release_binary_size_observations.json`
  - delivery UUID: `e9e6acb8-db53-4a41-80cf-35f1ebcda8c4`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.50`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_audit_future_device_readiness.py`
      passed 46 tests
    - `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`
      passed with the expected low-end phone proof blocker still open
    - `python3 ios/Scripts/analyze_beta_device_test.py --log ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/beta-device-test.jsonl --artifact-dir ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/device-test-output --require-ok --require-portrait-real-device-keyboard-flow --require-portrait-touch-target-overlap-proof`
      passed with failures `[]`
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
    - post-release local closeout reruns passed for the self-contained support
      page artifact, paid public source surface, and first-release feature
      gating; the strict rendered URL proof remains open because the current
      marketing/support Notion URLs render not-found/permission content.
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `iPad portrait keyboard flow and touch-target overlap proof`
  - 완료: current `01.00.49 (105)` connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에서 portrait
    `real_device_basic_validation` proof를 실행해 future-device gate의 iPad
    portrait keyboard flow와 touch-target overlap slice를 닫았다.
  - 증거:
    - report:
      `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`
    - evidence:
      `docs/validation_evidence/future_device_readiness_20260702.json`
  - 결과: analyzer failures `[]`,
    `portrait_real_device_keyboard_flow_passed=true`,
    focus/highlight/keyboard-hide counts `1/1/1`,
    `portrait_touch_target_overlap_passed=true`, visual/assertion counts `1/1`,
    normal L-handle target `44x44`, edit L-handle target `96x96`.
  - 이관: `ipad-portrait-refinement-and-iphone-support` remains live only for
    low-end phone connected-device performance proof before any Release target
    device-family change.

- `NLE current-HEAD connected-iPad visual proof refresh`
  - 완료: current HEAD `01.00.48 (104)`에서 connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`로 `device_regression` visual proof를
    다시 실행해 오래된 `20260627T-postcommit` screenshot refs를 교체했다.
  - 증거:
    - report:
      `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`
    - visual manifest:
      `docs/validation_evidence/nle_real_device_visual_proof.json`
  - 결과: run failures `[]`, assertion failures `0`, workflow failures `0`,
    visual snapshot failures `0`, visual snapshot count `10`.
    `audit_nle_real_device_visual_proof.py --require-pass` returned
    `status=proved` for `segment_fill_border`, `playhead_tail`,
    `resize_dashed_preview`, `move_guide`, `arrow_diamond_handles`, and
    `keyboard_focus_edit_mode`.
  - 이관: `complete-nle-100-percent-playback-optimization` remains live because
    connected-iPad keyboard/focus proof and representative AV1 route proof
    remain separate partial gates.

- `NLE AV1 wording-current-path completion audit closeout`
  - 완료: `audit_nle_goal_completion.py` now uses the structured
    `audit_av1_current_path.py` result for the `av1-wording-current-path`
    criterion instead of searching for the stale phrase `compatibility output`.
    The criterion is proved only when the current AV1 path audit passes.
  - validation:
    - `python3 ios/Scripts/audit_av1_current_path.py --repo-root .` returned
      `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_av1_current_path.py ios/Scripts/test_audit_nle_goal_completion.py`
      passed 30 tests.
  - 이관: representative AV1 route thermal/performance/cancel/retry proof
    remains live under `complete-nle-100-percent-playback-optimization`; this
    closeout only fixes the wording/current-path audit criterion.

- `v01.00.47 TestFlight internal release closeout`
  - 완료: release candidate `01.00.47 (103)` was archived, exported, uploaded to
    App Store Connect, and processed as TestFlight `VALID` / `INTERNAL_ONLY`.
  - 산출물:
    - archive: `ios/Reports/Archives/Taption-01.00.47-103.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.47-103/Taption.ipa`
    - release note: `docs/release_notes/RELEASE_v01.00.47.md`
    - validation snapshot: `docs/quality_validation/test_result.md`
  - delivery UUID: `42f7c7d4-e3e6-4e33-9198-ae84c01c25b0`
  - validation:
    - `git diff --check`
    - `cd ios && Scripts/validate_version.sh` returned
      `Version OK: 01.00.47`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'` passed 391
      tests
    - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
      passed
    - `Scripts/archive_testflight.sh`, `Scripts/export_testflight_ipa.sh`, and
      `Scripts/upload_testflight.sh` completed with App Store Connect
      `BUILD-STATUS: VALID`
  - 이관: public App Store submission remains under `app-store-closeout` until
    account-side metadata/pricing/privacy/screenshots and public rendered
    Help/Support URL proof are complete.

- `NLE current-HEAD device install/launch precondition refresh`
  - 완료: after the `01.00.47 (103)` release commits, connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` was rebuilt, installed, and launched
    from the current HEAD. The generated build manifest is the authoritative
    current-HEAD SHA-match proof for the latest run.
  - 증거:
    - build manifest: `ios/Reports/Logs/device-build.log.json`
    - install log: `ios/Reports/Logs/device-install.log`
    - launch log: `ios/Reports/Logs/device-launch.log`
  - validation:
    - `python3 ios/Scripts/audit_nle_device_launch_precondition.py --repo-root . --require-launched`
      returned `status=proved`, `build_git_sha_matches_head=true`,
      `install_succeeded=true`, and `launch_status=launched`.
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`
      now reports `device_launch_precondition=proved`.
  - 이관: this proves install/launch precondition only. It does not close fresh
    playback, visual, 120Hz, CPU, keyboard, touch, or AV1 behavior proof.

- `Subtitle boundary playback hitch closeout`
  - 완료: boundary-specific playback hitch item is no longer a standalone live
    action. Current C131 connected-iPad NLE snap-on/off proof was reanalyzed
    with the original matrix gates except the historical wall-clock freshness
    check; version/build/session-scoped fields remained tied to the C131 proof
    at
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`.
  - 증거: snap-on/off summaries recorded failures `[]/[]`,
    display/source/observer `120/30/30`, boundary crossings `70/70`, frame
    drops `0/0`, CPU p95 `58.3/56.5`, codec route records `5/5`, playback
    cache rebuilds `0/0`, deferred selected-subtitle changes `69/69`, and
    selected-subtitle publishes `1/1`.
  - 결론: the boundary-specific evidence rules out AV frame drops, snap-only
    behavior, playback cache rebuilds, and per-boundary heavyweight
    selected-subtitle SwiftUI publishes as the current root cause. C131 keeps
    the active subtitle highlight immediate while deferring the heavyweight
    `selectedSubtitleID` publish during active playback.
  - 이관: remaining NLE-wide proof refresh, current visual-proof freshness, and
    next measured playback owner stay under
    `complete-nle-100-percent-playback-optimization`.
  - 결과: `subtitle-boundary-playback-hitch` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `8`.

- `Desktop-to-mobile recognition profile bridge guard closeout`
  - 완료: `WhisperDesktopProfileBridge.validate(...)` keeps mobile import limited
    to static Taption recognition profile packs. It rejects nonpositive schema
    versions, missing source versions, non-SHA-256 checksums, missing
    `manifest.json`, missing `WhisperSubtitlePackagingProfile.v1.json`, and
    desktop runtime entries containing LoRA/LLM material.
  - 이관: actual file-ingestion/import UI remains a future implementation batch
    and must wait for a signed/exported desktop profile-pack fixture. Desktop
    LLM/LoRA/runtime files remain rejected even if desktop workflows include
    them later.
  - validation:
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/desktopProfileBridgeRequiresManifestChecksumAndSourceVersion -quiet`
      passed.
  - 결과: `desktop-to-mobile-recognition-profile-bridge` was removed from the
    live queue. `ACTION_ITEMS.md` live count is now `9`.

- `External AI subtitle review manual SRT gate closeout`
  - 완료: first external-AI experiment is locked to a beta-only manual SRT
    round trip. `docs/validation_evidence/whisper_post_v1_correction_proof.json`
    records subtitle-only export files (`subtitles.srt`, `segments.json`,
    `instructions.md`), text-only SRT correction import, source timing/metadata
    preservation, checksum/count/timecode rejection reasons, and
    `sends_source_media=false`.
  - 완료: `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md` and
    `audit_external_ai_subtitle_review_policy.py` fail closed against provider
    SDK/package links, external AI API URLs, provider key literals, hidden
    runtime provider surfaces, and default source-media upload. Local Whisper
    model IDs such as `openai/whisper...` remain allowed.
  - 이관: actual OpenAI/Gemini/Claude provider UI/networking remains a future
    explicit approval batch that must include privacy, cost, provider-key or
    backend ownership, cancellation, rollback, Help/App Store privacy, and review
    notes before any release-app surface is added.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_external_ai_subtitle_review_policy.py`
      passed 6 tests.
    - `python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass`
      returned `status=pass`.
    - `python3 -m json.tool docs/validation_evidence/whisper_post_v1_correction_proof.json >/dev/null`
      passed.
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/SRTExportTests -only-testing:TaptionTests/ContentViewModelTests/manualAIReviewBundleUsesCurrentSubtitlesAndValidatesTextOnlyImport -quiet`
      passed.
  - 결과: `external-ai-subtitle-review` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `10`.

- `Edit-mode stabilization watchlist closeout`
  - 완료: video information popup focus regression is now covered by
    `VideoInfoPopupFocusPolicy`; opening the popup preserves subtitle-editor and
    timeline text-editing modes instead of forcing normal mode.
  - 완료: `VideoInfoPopupFocusPolicy` and focused tests are mapped in
    changed-feature validation so future edits route to `editor_workflow` and
    `device_regression` instead of becoming unmapped proof work.
  - 이관: future keyboard/popup/playback/focus regressions are no longer a live
    implementation item; they are handled through the documented operating rule
    in `lesson_n_learned.md`: inspect the newest iPad automation/input/iCloud
    logs first and preserve edit focus unless the owner changes the contract.
  - validation:
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/VideoInfoPopupFocusPolicyTests -quiet`
      passed.
  - 결과: `edit-mode-stabilization-watchlist` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `11`.

- `NLE completion audit active-subtitle index proof guard`
  - 완료: `audit_nle_goal_completion.py` now recognizes the current C128/C131
    playback hot path. `syncPlaybackActiveSubtitleIfNeeded` proves indexed
    lookup through `playbackActiveSubtitleProjection(... fallbackIndex:
    selectionIndex)` and `PlaybackSubtitleSync.activeSubtitleProjection(in:
    fallbackIndex, ...)`, not only the older direct `activeSubtitleID` call.
  - 완료: fixture coverage in `test_audit_nle_goal_completion.py` now protects
    that projection/index path, so the completion audit no longer reports
    `playback_hot_path_uses_index=false` against the current implementation.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py`
      passed 24 tests.
    - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
      now reports `active_subtitle_lookup.status=proved` with no missing lookup
      checks.
  - 결과: `complete-nle-100-percent-playback-optimization` remains open because
    the full completion audit is still `partial`, but the active-subtitle index
    proof false negative is closed.

- `Paid-upfront no-ads public product source closeout`
  - 완료: first public release direction is locked as paid-upfront/no-ad at the
    local source surface: no ad plist keys, no GoogleMobileAds/UMP package links
    in the Taption target, no stale ad package pins, no public `Remove Ads`
    copy, and paid-upfront/on-device Auto Caption metadata copy present.
  - 완료: Help/App Review/open-source notice source surfaces keep local ML
    resource wording and required third-party notice tokens for `libfvad`,
    `BSD 3-Clause`, `SwiftVLC`, and `libVLC`.
  - 이관: App Store account metadata, privacy-answer confirmation, paid pricing
    tier, and rendered Help/Support URL proof remain tracked under
    `app-store-closeout`. The current URL-render proof still fails
    `marketingURL`/`supportURL` with Notion not-found/permission content, so
    this was not treated as release closeout.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
      returned `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
      passed 10 tests.
    - `cd ios && Scripts/validate_version.sh` returned `Version OK: 01.00.46`.
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
      still reports only the expected rendered Help/Support URL blocker.
  - 결과: `paid-upfront no-ads public product` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `12`.

- `First-release feature-gating source audit closeout`
  - 완료: first public release source gate가 Release channel detection,
    Debug-only launch overrides, non-internal beta product surface, explicit
    internal admin activation, debug premium override, beta accessibility
    overlay, beta-device-test channel guard, App Store copy internal terms를
    모두 fail-closed로 검사한다.
  - 확인: paid-public release source surface audit도 현재 repo 기준 pass이며,
    account metadata / fresh real-device UI observation은 별도
    `app-store-closeout` 항목에 남긴다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_first_release_feature_gating.py`
      passed 5 tests.
    - `python3 ios/Scripts/audit_first_release_feature_gating.py --require-pass`
      returned `status=pass`.
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
      passed 10 tests.
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
      returned `status=pass`.
  - 결과: `first-release-feature-gating` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `13`.

- `Beta basic-features cut-boundary sampling truth closeout`
  - 완료: `background_cut_detection` assertion이
    `runtime_environment`, `terminal_status_passed`, `sample_count_passed`,
    `failure_reason`, `failure_category`를 남기도록 되어 simulator
    sample-count gap과 app-logic failure가 분리된다.
  - 완료: `basic_features` final status에 `assertion_failure_count`가 포함되어
    뒤의 aggregate `status=ok`가 앞선 assertion failure를 숨기지 않는다.
  - 완료: `analyze_beta_device_test.py` summary는
    `background_cut_detection_sample_count_failure_count`와
    `background_cut_detection_app_logic_failure_count`를 별도로 보고한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py` passed
      35 tests.
  - 결과: `beta-basic-features-cut-boundary-sampling-truth` was removed from the
    live queue. `ACTION_ITEMS.md` live count is now `14`.

- `Recognition playback/edit parallelism strict proof closeout`
  - 완료: direct progressive proof path도 실제 automatic-caption path와 같은
    resource-governor state provider를 사용하도록 했다. Proof runner가
    `modelID`를 runtime에 전달하고, 자동자막 중 subtitle text edit이 발생하면
    짧은 interactive-edit window를 열어 Small/Medium/Large 모두 editor lane을
    우선하도록 했다.
  - 완료: proof `whisper_progressive_review_snapshot`에도 실제 apply 전후의
    ID-based `subtitle_patch_*` counters를 기록하고, completed event에는
    `resource_governor_*_during_recognition` aggregate를 병합한다. 이로써
    마지막 packet이 idle이어도 recognition 중 interactive throttle 증거가
    사라지지 않는다.
  - connected-iPad Small strict proof:
    `ios/Reports/WhisperProgressiveProof/parallelism-strict-small-20260702T080515Z/`
    passed with failures `[]`, `edit_during_active_stream_count=1`,
    `playback_stutter_status=measured_ok`, `scrub_stutter_status=measured_ok`,
    `edit_responsiveness_p95_ms=0.9108`,
    `resource_governor_edit_active_during_recognition=true`,
    `resource_governor_throttle_policy_during_recognition=interactive_throttle`,
    worker count `1`, and `subtitle_patch_snapshot_count=2`.
  - connected-iPad Large strict proof:
    `ios/Reports/WhisperProgressiveProof/parallelism-strict-large-20260702T080720Z/`
    passed with failures `[]`, `DURATION_SECONDS=60`, `WINDOW_SECONDS=20`,
    `runtime_batch_window_count=3`, `elapsed_sec=8.6468`,
    `first_visible_draft_latency_sec=1.5774`, `recognized_subtitle_count=29`,
    `playback_stutter_status=measured_ok`, `scrub_stutter_status=measured_ok`,
    `edit_responsiveness_p95_ms=0.8149`,
    `resource_governor_edit_active_during_recognition=true`,
    `resource_governor_playback_active_during_recognition=true`,
    `resource_governor_throttled_during_recognition=true`, worker count `1`,
    and `subtitle_patch_snapshot_count=4`.
  - validation:
    - `git diff --check`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - generic iOS build
    - connected-iPad Small strict proof
    - connected-iPad Large strict proof
  - 결과: `recognition-playback-edit-parallelism` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `19`; the next live STT item is
    `vad-on-and-fixed-stt2-candidate`.

- `VAD on and fixed STT2 candidate proof closeout`
  - 완료: VAD auto-start는 connected-iPad
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    proof에서 `failures=[]`,
    `media_open_waveform_vad_auto_start_assertion_passed=true`, and
    `waveform_speech_region_auto_start_requested` / started / loaded events로
    닫혔다.
  - 완료: STT2 off identity proof는
    `ios/Reports/WhisperProgressiveProof/stt2-off-single-progressive-owned-en-20260702T025502Z/`
    에서 `single_whisperkit_progressive`, `stt2_status=off`,
    `stt2_runtime_status=not_run`, and
    `stt2_off_identity_status=measured_ok`를 확인했다.
  - 완료: STT2 on soft-fail/resource proof는
    `ios/Reports/WhisperProgressiveProof/stt2-on-softfail-owned-en-20260702T032805Z/`
    에서 requested STT2 on이 `blocked/not_run`으로 남고, STT1 completion,
    playback/scrub/edit/resource fields가 measured인 것을 확인했다.
  - 완료: proof-only actual fixed STT2 candidate execution path를 추가했다.
    `PROOF_EXECUTE_STT2_CANDIDATE=1`은 제품 UI enable 없이 STT1 완료 후 fixed
    Large candidate를 별도 runtime으로 실행하고 `stt2_*` latency, memory,
    snapshot, recognized count, worker count를 proof log에 기록한다.
  - connected-iPad cold STT2 candidate benchmark:
    `ios/Reports/WhisperProgressiveProof/stt2-candidate-exec-20260702T082210Z/`
    passed with failures `[]`, `stt2_runtime_status=complete`,
    `stt2_latency_sec=75.0346`, `stt2_prepare_elapsed_sec=67.7226`,
    `stt2_whisperkit_cache_hit=false`,
    `stt2_runtime_transcription_elapsed_sec=1.0926`,
    `stt2_whisper_real_time_factor=0.1293`,
    `stt2_memory_bytes_peak=278249472`, and
    `stt2_recognized_subtitle_count=9`.
  - connected-iPad warm STT2 candidate benchmark:
    `ios/Reports/WhisperProgressiveProof/stt2-candidate-exec-warm-20260702T082510Z/`
    passed with failures `[]`, `stt2_runtime_status=complete`,
    `stt2_latency_sec=9.0687`, `stt2_prepare_elapsed_sec=1.8259`,
    `stt2_runtime_transcription_elapsed_sec=1.0929`,
    `stt2_whisper_real_time_factor=0.1293`,
    `stt2_memory_bytes_peak=260096000`, and
    `stt2_recognized_subtitle_count=9`.
  - 결정: public automatic-caption runtime remains
    `single_whisperkit_progressive` with STT2 candidate metadata/soft-fail
    gates. Actual STT2 enablement is not shipped in this item because the cold
    Large candidate prepare cost is too high; productized STT1/STT2/VAD ensemble
    remains in `high-tier-stt1-stt2-vad-ensemble`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `git diff --check`
    - generic iOS build
    - connected-iPad cold STT2 candidate execution proof
    - connected-iPad warm STT2 candidate execution proof
  - 결과: `vad-on-and-fixed-stt2-candidate` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `18`; the next live STT item is
    `recognition-model-lifecycle-hardening`.

- `Recognition backend alternatives release-candidate guard closeout`
  - 완료: `docs/speech_stt/recognition_backend_alternatives_matrix.json` keeps
    WhisperKit as `active_primary` and all alternative backends as
    `research_only` / `release_candidate=false`.
  - 완료: `ios/Scripts/analyze_recognition_backend_alternatives.py` passed with
    `candidate_count=7`, `release_candidate_count=0`, and failures `[]`. This
    means the matrix is not overclaiming readiness; it does not mean any
    alternative backend is release-ready.
  - validation:
    - `python3 ios/Scripts/analyze_recognition_backend_alternatives.py --matrix docs/speech_stt/recognition_backend_alternatives_matrix.json`
    - `python3 -m unittest ios/Scripts/test_analyze_recognition_backend_alternatives.py`
  - 결정: do not add a measured candidate row until a bounded spike produces
    Korean/English quality, speed, memory, battery, thermal, storage,
    privacy/App Review, timestamp alignment, cancellation,
    playback/edit responsiveness, Taption subtitle packaging, connected-iPad
    proof, and simulator-noise separation evidence.
  - 결과: `recognition-backend-alternatives-benchmark` was removed from the live
    queue. `ACTION_ITEMS.md` live count is now `17`.

- `Changed-feature auto-validation routing closeout`
  - 완료: `ContentViewModel+SubtitleSegmentEdit.swift`를 `editor_workflow` /
    `device_regression` route에 추가해 subtitle text edit owner changes가
    unmapped로 남지 않게 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `git diff --check`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-subtitle-edit-route.json`
  - 결과: current dirty dry-run returned `status=planned`, `unmapped_files=[]`,
    and selected `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`.
  - 결과: `changed-feature-auto-validation` was removed from the live queue.
    `ACTION_ITEMS.md` live count is now `16`.

- `Subtitle-video export source-audio preservation closeout`
  - 완료: burned subtitle-video export reports now include
    `sourceAudioTrackCount` and `sourceAudioPreservationPolicy`, and rendered
    export automation logs include `source_audio_track_count` plus
    `source_audio_preservation_policy`.
  - 완료: `AVAssetExportSessionFeasibility.makeExportComposition(from:)` covers
    source audio preservation and no-audio fallback through the compatibility
    export path.
  - validation:
    - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=CodexIPad' -only-testing:TaptionTests/AVAssetExportSessionFeasibilityTests -quiet`
  - 결과: `subtitle-video-export-includes-source-audio` was removed from the live
    queue. `ACTION_ITEMS.md` live count is now `15`.

- `ACTION_ITEMS live queue cleanup for completed/no-op items`
  - 완료: `cut-boundary-candidates`를 live queue에서 제거했다. Boundary drag
    preview/release는 `SubtitleBoundarySnapCandidateCache` session snapshot을
    재사용하고, analyzer가 `snap_candidate_cache_build_count`,
    `snap_candidate_cache_reuse_count`, and
    `snap_candidate_cache_owner=boundary_drag_session`을 확인한다. 남은 실제
    touch behavior proof는 `touch-latency-procreate-class-input-pipeline`에
    유지한다.
  - 완료: `recognition-quality-release-gate`를 live queue에서 제거했다. Release
    matrix는 `7/7` cases, `1/1` comparison, `5/6` evidence gates까지
    통과하며, 유일한 남은 실패는 Medium 포함 Small/Medium/Large
    post-relaunch proof인
    `model_lifecycle_manifest_checksum_storage`로 분리되어
    `recognition-model-lifecycle-hardening`에 유지한다. STT2 실제 second
    runtime benchmark는 `vad-on-and-fixed-stt2-candidate`에 유지한다.
  - 완료: `subtitle-video-close-x-red-dim-affordance`를 live queue에서 제거했다.
    Landscape proof
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    와 portrait proof
    `ios/Reports/BetaDeviceTest/portrait-close-indicator-proof-20260702T073111Z/`
    모두 failures `[]` and `close_indicator_visual_contract_passed=true`로
    닫혔다.
  - 결과: `ACTION_ITEMS.md` live count는 `22`에서 `20`으로 줄었다. 기존 order에
    빠져 있던 `recognition-playback-edit-parallelism` live section도 명시했다.
    Current active item은 여전히 `touch-latency-procreate-class-input-pipeline`이며,
    해당 proof는 Automation Mode/XCUITest body blocker 때문에 open 상태다.

- `Medium manifest-gate rejection proof`
  - 완료: `ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh`를 추가해
    설치된 Small/Large 모델을 건드리지 않고 Medium manifest/download gate만
    검증할 수 있게 했다.
  - 완료: `analyze_beta_device_test.py`에
    `--require-medium-manifest-download-rejection`을 추가했다. 이 gate는
    `medium_multilingual`, `runtime_download_supported=false`,
    `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, `phase=failed`,
    `download_task_present=false`를 요구한다. Medium 전용 gate에서는
    `stt_installed_small_model_available` 실패와 completed failed 상태를
    기대 결과로 분리해 false failure로 보지 않는다.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-final-20260702T071907Z/`
    passed with `medium_manifest_download_rejection_record_count=1`.
  - 보존 확인:
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-medium-gate-20260702T071930Z/`
    confirmed Small/Large still hydrate after the Medium rejection proof, with
    `post_relaunch_download_started_count=0`; Medium remains missing by
    `medium_manifest_missing`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_run_changed_feature_device_validation.py`
    - `bash -n ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh`
    - connected-iPad `stt_medium_manifest_gate`
    - connected-iPad `stt_model_lifecycle_relaunch`

- `Large current-iPad-video STT proof and persistence`
  - 완료: connected iPad에서 현재 열려 있는 `디자인...신형 코나...` 영상으로
    `stt_large_document_picker_repro`를 실행했고, final proof는
    `ios/Reports/BetaDeviceTest/stt-large-current-ipad-video-bg-lane-20260702T070800Z/`이다.
  - 완료: proof log가 `whisper_menu_recognition_background_lane_started`를
    포함하도록 beta runner를 보강하고,
    `run_stt_large_document_picker_repro_beta_plan.sh`의 기본 analyzer args가
    `utility_heavy_model` background-lane priority를 요구하도록 조정했다.
  - 결과: Large는 재다운로드 없이 `installed_before_test=true`,
    `install_attempted=false`로 시작했고, 60초 인식에서 live snapshot
    `1.5786s`, subtitle count `18`, VAD `shared_clip_audio_cache`,
    playback/edit follow during recognition, post-completion playback latency
    `6.7535ms`, heartbeat p95/max `17.3781/47.4327ms`를 기록했다.
  - 완료: 후속 relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bg-lane-large-20260702T071001Z/`
    에서 Small과 Large 모두 hydrate 후 유지되고
    `post_relaunch_download_started_count=0`임을 확인했다. Medium은
    `medium_manifest_missing`으로 남아 전체 Small/Medium/Large gate는
    의도적으로 아직 실패한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `bash -n ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-large-route-fix.json`
    - connected-iPad `stt_large_document_picker_repro`
    - connected-iPad `stt_model_lifecycle_relaunch`

- `RNNoise release-surface guard`
  - 완료: `ios/Scripts/audit_rnnoise_release_surface.py`와 fixture tests를
    추가해 RNNoise가 current public release surface로 새지 않는지 확인한다.
  - 완료: audit는 RNNoise package/project link, app-target runtime symbol,
    runtime model-fetch URL, public App Store/Help copy, and hidden/internal
    policy wording을 검사한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_first_release_feature_gating.py ios/Scripts/test_analyze_whisper_progressive_proof.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_analyze_recognition_backend_alternatives.py ios/Scripts/test_audit_external_ai_subtitle_review_policy.py ios/Scripts/test_audit_device_surface_release_scope.py`
    - `python3 ios/Scripts/audit_rnnoise_release_surface.py --require-pass`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-rnnoise.json`
    - `git diff --check`
  - 검증 메모: current dirty dry-run stayed mapped with `unmapped_files=[]`
    and selected `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`.
  - 남은 proof: actual local iOS C-wrapper spike, AVAssetReader extraction,
    duration/sample drift, device performance, third-party notice, and model
    lifecycle proof remain open before any user-visible RNNoise UI.

- `Changed-feature validation evidence routing`
  - 완료: `docs/validation_evidence/*`를 changed-feature runner의
    `validation_infra` 그룹에 매핑해 새 proof JSON이 unmapped로 남지 않게 했다.
  - 완료: default dirty dry-run after the route patch returned `status=planned`
    and `unmapped_files=[]`.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-current-changed-feature-after-routing-fix.json`
    - `git diff --check`

- `Recognition edit-active resource-governor proof gate`
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-edit-active-resource-governor`를 추가했다. 이 옵션은
    playback-only throttle proof를 edit-parallelism proof로 인정하지 않고,
    completed proof에 `resource_governor_edit_active_during_recognition=true`,
    `interactive_throttle`, and worker count `1`을 요구한다.
  - 완료: `run_whisper_progressive_device_proof.sh`에서
    `REQUIRE_EDIT_ACTIVE_RESOURCE_GOVERNOR=1`로 해당 analyzer gate를 켤 수
    있게 연결했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `git diff --check`
  - 남은 proof: fresh connected-iPad Large recognition run with active edit
    interaction must enable this flag and submit measured playback/edit fields.

- `First-release feature gating source audit`
  - 완료: `ios/Scripts/audit_first_release_feature_gating.py`와 fixture tests를
    추가해 first public release source boundary를 고정했다.
  - 완료: audit는 release channel이 deprecated receipt/sandbox fallback을 쓰지
    않는지, Debug launch/premium override가 DEBUG에 머무는지, non-internal
    channel이 beta product surface로 열리지 않는지, internal settings가 explicit
    admin activation을 요구하는지, beta-device-test overlay/runner가 public
    release behavior로 새지 않는지, App Store copy에 internal surface terms가
    없는지 확인한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_first_release_feature_gating.py`
    - `python3 ios/Scripts/audit_first_release_feature_gating.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: actual App Store account fields and connected-iPad fresh UI proof
    remain separate release-closeout evidence.

- `App Store URL rendered-content proof gate`
  - 완료: paid public source-surface audit에 optional
    `--url-render-proof` gate를 추가해 App Store marketing/support/privacy URL
    이 실제 브라우저 렌더링 후 필요한 visible tokens를 보여주는지 검증한다.
  - 완료: current rendered proof를
    `docs/validation_evidence/app_store_url_render_proof_20260702.json`에
    저장했다. `privacyPolicyURL`은 통과하지만 `marketingURL`과 `supportURL`은
    Notion not-found/permission 화면으로 렌더링되어 release blocker로 남긴다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    - `git diff --check`
  - 남은 proof: Help/Support Notion sharing or URL replacement after publication,
    then new browser-rendered proof rerun with `--url-render-proof`.

- `App Store closeout metadata source local audit`
  - 완료: paid public source-surface audit에 App Store metadata source gate를
    추가했다.
  - 완료: local source audit now requires HTTPS marketing/support/privacy URLs,
    `Paid upfront`, `Data Not Collected`, `iPad only`, `on-device Auto Caption`,
    and `does not upload user media` wording in
    `AppStoreProductPageCopy.swift`.
  - 완료: current marketing/support/privacy URLs returned `HTTP/2 200` with
    `text/html` via `curl -L --head`.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: App Store Connect account-side metadata/privacy/support URL,
    screenshots, review notes, and paid pricing tier still require actual account
    UI verification. Rendered support/privacy content also still needs browser or
    review-context verification because plain `curl` only returned the Notion
    shell title, not Taption/privacy body text.

- `App Store closeout open-source notice local audit`
  - 완료: paid public source-surface audit에 Help open-source notice gate를
    추가했다.
  - 완료: local source audit now requires `Open Source Notices`, `libfvad`,
    `BSD 3-Clause`, `SwiftVLC`, and `libVLC`, so release closeout cannot pass
    if bundled third-party notice copy disappears from Help.
  - validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
  - 남은 proof: App Store Connect metadata/privacy/support URL/screenshots,
    review notes, paid pricing tier, and final account-side legal approval still
    require actual account UI verification.

- `Changed-feature validation untracked-file routing`
  - 완료: default changed-feature dirty scan이 tracked diff/cached diff뿐 아니라
    `git ls-files --others --exclude-standard`도 포함하게 했다.
  - 완료: newly added audit/analyzer proof scripts for paid public release,
    external AI subtitle review, device-surface release scope, Recognition
    backend alternatives, and STT model-lifecycle relaunch now map to
    `validation_infra` instead of becoming unmapped.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - direct dry-run with the new gate files returned `status=planned` and
      `unmapped_files=[]`
    - `git diff --check`

- `Recognition backend alternatives release-candidate matrix`
  - 완료: `docs/speech_stt/recognition_backend_alternatives_matrix.json`를 추가해
    Apple SpeechAnalyzer/SpeechTranscriber, SFSpeechRecognizer on-device,
    whisper.cpp, sherpa-onnx/ncnn, Vosk, Speech Swift/Soniqo, and Picovoice
    candidates를 모두 `research_only` / `release_candidate=false`로 고정했다.
  - 완료: `ios/Scripts/analyze_recognition_backend_alternatives.py`와 fixture
    tests를 추가해 full proof 없이 release candidate로 승격하거나 source
    media를 default로 보내는 후보를 실패시킨다.
  - validation:
    - `python3 ios/Scripts/analyze_recognition_backend_alternatives.py`
    - `python3 -m unittest ios/Scripts/test_analyze_recognition_backend_alternatives.py`
    - `git diff --check`
  - 남은 proof: 실제 후보 backend spike가 Korean/English quality,
    speed/latency, memory, battery, thermal, storage, privacy/App Review,
    timestamp, cancellation, playback/edit responsiveness, Taption packaging,
    connected-iPad proof, and simulator-noise separation을 모두 제출해야
    WhisperKit primary path를 대체할 수 있다.

- `iPad portrait/iPhone roadmap release-scope gate`
  - 완료: `ios/Scripts/audit_device_surface_release_scope.py`와 fixture tests를
    추가해 first public Release app target이 iPad-only인지, iPad landscape +
    portrait integrated orientation이 유지되는지, `COMPATIBLE_DEVICES.md`가
    iPhone을 deferred roadmap으로 남기는지, App Store copy가 iPhone support를
    마케팅하지 않는지 확인한다.
  - 완료: 이 gate는 실제 iPhone UI readiness proof가 아니라 current release
    scope를 지키는 source-surface proof로 문서화했다.
  - validation:
    - `python3 ios/Scripts/audit_device_surface_release_scope.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_device_surface_release_scope.py`
    - `git diff --check`
  - 남은 proof: iPad portrait visual proof, compact-width layout fixtures,
    low-memory iPhone Recognition/AVPlayer peak guard, and public Release device
    family change proof are still required before iPhone support can ship.

- `External AI subtitle review source-surface gate`
  - 완료: `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`를 추가해
    first path를 beta-only manual SRT round trip으로 고정했다.
  - 완료: release app에서는 source media upload, provider SDK/package drift,
    hidden provider-key surface, and provider API networking을 금지하는 현재
    정책을 명시했다.
  - 완료: `ios/Scripts/audit_external_ai_subtitle_review_policy.py`와 fixture
    tests를 추가해 local Whisper model ID는 허용하면서 외부 AI provider SDK,
    API URL, API-key literal, SDK import가 들어오면 실패하도록 했다.
  - validation:
    - `python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_external_ai_subtitle_review_policy.py`
    - `git diff --check`
  - 남은 proof: 실제 provider mode는 privacy/cost/provider-key/backend
    ownership, cancellation/rollback, Help, App Store privacy, review notes가
    같은 future implementation batch에서 승인될 때까지 열지 않는다.

- `RNNoise audio noise-reduction license/design review`
  - 완료: `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`를
    추가해 upstream/convenience source, BSD-3-Clause license status, source vs
    model artifact separation, and Taption integration boundary를 기록했다.
  - 완료: RNNoise는 future local wrapper spike 후보로만 유지하고, release/user
    visible feature나 runtime model download는 금지하는 현재 결정을 남겼다.
  - validation:
    - source review used upstream Xiph RNNoise GitLab and GitHub convenience copy.
    - `git diff --check`
  - 남은 proof: iOS C-wrapper spike, AVAssetReader/Writer or shared clip-audio
    cache conversion proof, low-end device performance/resource proof, notices,
    and model checksum/version lifecycle proof are still required.

- `High-tier STT1/STT2/VAD ensemble connected-device resource gate`
  - 완료: high-tier ensemble planner가 generic benchmark proof와
    connected-device memory/thermal/performance proof를 분리한다.
  - 완료: internal beta와 benchmark gate가 통과해도
    `connectedDeviceResourceProofAvailable=false`이면
    `connected_device_resource_proof_gate`로 blocked 상태를 유지한다.
  - validation:
    - focused
      `WhisperRecognitionSkeletonTests/ensemblePlannerBlocksUnsafeModesAndAllowsHighTierSmallPairWithProof`
    - focused `WhisperRecognitionSkeletonTests/ensembleArtifactWriterCreatesRecognitionFilesAndManifest`
    - `git diff --check`
    - generic iOS build
  - 남은 proof: 실제 connected-device STT1+STT2+VAD memory/thermal/performance
    proof가 있어야 high-tier ensemble을 internal artifact writing 밖으로 열 수
    있다.

- `Desktop-to-mobile Recognition profile bridge validator hardening`
  - 완료: `WhisperDesktopProfileBridge.validate(...)`가 schema version,
    source version, SHA-256 checksum shape, required manifest/profile entries,
    and desktop LoRA/LLM runtime-entry rejection을 확인하도록 강화했다.
  - 완료: mobile bridge는 static Taption recognition profile pack만 허용하고,
    desktop LLM/LoRA runtime material은 import 대상이 아님을 코드/test로
    고정했다.
  - validation:
    - focused
      `WhisperRecognitionSkeletonTests/desktopProfileBridgeRequiresManifestChecksumAndSourceVersion`
    - `git diff --check`
    - generic iOS build
  - 참고: focused rerun after documentation updates was blocked before test body
    by simulator `RequestDenied/Busy`; earlier focused pass and generic build
    remain the behavior/build evidence for this slice.
  - 남은 proof: 실제 desktop-exported signed/profile-pack fixture와 import UI는
    별도 구현/검증이 필요하다.

- `Recognition progressive subtitle patch publisher`
  - 완료: `applyWhisperProgressiveSnapshotPlan`이 plan 전체를 무조건
    `subtitles`에 재대입하지 않고, ID 기반 publish patch를 계산한다.
  - 완료: 동일 snapshot 반복 시 `subtitle_patch_noop=true` /
    `subtitle_patch_applied=false`로 배열 publish를 생략하고, 변경이 있으면
    reused/changed/inserted/removed count를 `whisper_progressive_review_snapshot`
    로그에 남긴다.
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-subtitle-patch-publish` opt-in gate를 추가했고,
    `run_whisper_progressive_device_proof.sh`에서
    `REQUIRE_SUBTITLE_PATCH_PUBLISH=1`로 요구할 수 있게 했다.
  - validation:
    - focused Swift tests on `CodexIPad` iOS `26.5`:
      `whisperProgressiveRepeatedSnapshotSkipsNoopSubtitlePublish` and
      `whisperProgressiveSnapshotPatchTracksChangedExistingSubtitle`
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `git diff --check`
    - generic iOS build
  - 참고: focused Swift tests rerun after documentation updates was blocked
    before test body by simulator `RequestDenied/Busy`; earlier focused pass and
    generic build remain the behavior/build evidence for this slice.
  - 남은 proof: 실제 connected-iPad Large playback/edit parallelism proof에서
    `--require-subtitle-patch-publish`, playback/edit measurement, and resource
    governor gates를 함께 요구해야 한다.

- `App Store closeout local source preflight`
  - 완료: `Scripts/validate_version.sh`가 current version `01.00.46`을 통과했다.
  - 완료: paid public source-surface audit가 ad plist keys, ad SDK target links,
    stale ad package pins, public `Remove Ads` copy, and paid-upfront/on-device
    Recognition policy gate를 모두 통과했다.
  - 완료: MOV subtitle burn-in export design을 first public paid-upfront/no-ad
    export policy 기준으로 정리하고, legacy placeholder ad adapter skipped
    message에서 `Remove Ads` 표현을 제거했다.
  - validation:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
  - 남은 proof: App Store Connect metadata/privacy/support URL/screenshots/review
    notes/pricing tier는 실제 account UI에서 별도 확인해야 한다.

- `Subtitle video export source-audio preservation proof`
  - 완료: burned subtitle-video export plan에 `sourceAudioTrackCount`와
    `sourceAudioPreservationPolicy`를 추가했다.
  - 완료: `video_with_subtitles_export_rendered` automation log가
    `source_audio_track_count`와 `source_audio_preservation_policy`를
    codec/container fields와 함께 기록한다.
  - 완료: `AVAssetExportSessionFeasibilityTests`에 실제 tiny video + audio
    fixture를 만들고 AVAssetExportSession compatibility export output에서 audio
    track이 남는지 확인하는 proof를 추가했다. 같은 테스트가 output file size,
    zero audio start time, positive audio duration, and duration drift within
    `0.25s`를 확인한다.
  - 완료: no-audio source는 video-only export composition으로 유지되는 fallback
    test를 추가했다.
  - validation:
    - focused `AVAssetExportSessionFeasibilityTests` on `CodexIPad` iOS `26.5`
    - `git diff --check`
    - generic iOS build-for-testing
  - 참고: iPad Air 11-inch (M4) iOS `26.4.1` focused rerun은 test body 전
    simulator `RequestDenied/Busy`로 실패했으므로 behavior failure로 보지 않는다.

- `Changed-feature routing for subtitle-video export owners`
  - 완료: `run_changed_feature_device_validation.py`에
    `subtitle_video_export` owner group을 추가해 export runtime owner changes가
    `basic_features` + `device_regression`으로 라우팅되도록 했다.
  - 완료: export test-only files는 `validation_infra`로만 매핑해 test-only 변경이
    불필요한 device proof를 강제하지 않게 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `git diff --check`

- `Changed-feature current dirty-worktree routing coverage`
  - 완료: current dirty-worktree dry-run 기준으로 모든 변경 파일이
    changed-feature owner group에 매핑되도록 coverage를 확장했다.
  - 완료: STT docs, app runtime configuration, project dependency files, touch
    input, media waveform/VAD, monetization release surface,
    localization/help copy, video source status chrome, validation infra, and
    planning/release docs에 대한 routing owner를 추가했다.
  - 완료: dry-run manifest는 `status=planned`, `unmapped_count=0`, selected
    plans `basic_features`, `editor_workflow`, `speech_recognition`,
    `stt_menu_actions`, `nle_playback`, and `device_regression`을 기록했다.
  - validation:
    - `python3 ios/Scripts/run_changed_feature_device_validation.py --dry-run --manifest-path /tmp/taption-changed-feature-current.json`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`

- `Basic features cut-boundary sampling truth`
  - 완료: `background_cut_detection` assertion이 `runtime_environment`,
    `terminal_status_passed`, `sample_count_passed`, `failure_reason`,
    `failure_category`를 기록해 simulator sample-count evidence gap과 app logic
    failure를 구분한다.
  - 완료: `basic_features` final status가 `assertion_failure_count`를 포함하고,
    assertion 실패가 하나라도 있으면 final `status=failed`가 되도록 했다.
  - 완료: `analyze_beta_device_test.py` summary에
    `background_cut_detection_sample_count_failure_count`와
    `background_cut_detection_app_logic_failure_count`를 분리해 노출했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `git diff --check`
    - generic iOS build-for-testing

- `AppEnvironment internal-channel receipt deprecation cleanup`
  - 완료: `AppEnvironment`에서 deprecated
    `Bundle.main.appStoreReceiptURL` / `sandboxReceipt` 기반 internal-channel
    판정을 제거했다.
  - 완료: channel resolver를 `AppBuildConfiguration` 주입 형태로 분리해 Release
    판정은 embedded provisioning profile만 internal로 보고, Debug 판정은 기존
    explicit launch/env override를 유지하도록 했다.
  - 완료: focused `FeatureAccessResolverTests`에 Release no-receipt fallback과
    Debug override behavior 검증을 추가했다.
  - validation:
    - focused `FeatureAccessResolverTests`
    - `git diff --check`
    - generic iOS build

- `Media-open waveform/VAD proof gate`
  - 완료: `analyze_beta_device_test.py`에
    `--require-media-open-waveform-vad-auto-start`를 추가했다. 이 게이트는
    media open proof에서 raw waveform/VAD event evidence 또는
    `media_open_waveform_vad_auto_start` state assertion evidence를 요구한다.
  - 완료: `basic_features` beta plan의 기본 analyzer args에 위 게이트를
    연결해, 영상 로드 직후 VAD와 waveform 시작 증거가 빠진 iPad proof가
    통과하지 못하게 했다.
  - 완료: 첫 connected-iPad 재실행이
    `prepareBetaDeviceTestMedia`가 실제 media-open waveform/VAD scheduling을
    우회하던 원인을 잡았다. beta media 준비 경로가 shared waveform/VAD
    scheduling을 호출하도록 수정했고, `media_open_waveform_vad_basic` proof
    assertion을 추가했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `bash -n ios/Scripts/run_beta_device_test.sh`
    - `git diff --check`
    - `xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -quiet`
    - connected-iPad `basic_features`:
      `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
      (`failures=[]`,
      `media_open_waveform_vad_auto_start_assertion_passed=true`)

- `Whisper model HuggingFace cache relaunch restore`
  - 완료: 앱 재실행 hydrate가 canonical Documents 경로와 legacy
    Application Support 경로만 보던 문제를 보강했다. complete model이
    `Documents/WhisperModels/Menu/models/<repo>/.cache/huggingface/download/<variant>`
    아래에 있을 경우 restore candidate로 인정하고, 사용자 접근 가능한 canonical
    `Documents/WhisperModels/Menu/models/<repo>/<variant>`로 이동/복사한 뒤
    `taption-model-install.json`을 현재 checksum으로 작성한다.
  - 완료: 다운로드 직후에도 runtime `record.localURL`이 HuggingFace cache
    경로를 가리킬 수 있으므로, complete artifact를 canonical Documents 경로로
    정규화한 뒤 menu state와 반환 record를 갱신한다. 이로써 같은 세션은 물론
    다음 launch hydrate도 같은 경로를 본다.
  - 완료: focused Swift test
    `ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`
    를 추가했고, `CodexIPad` iOS `26.5`에서 통과했다.
  - validation:
    - focused Swift tests on `CodexIPad` iOS `26.5`:
      `whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`,
      `whisperMenuDownloadBlocksMediumUntilManifestProof`,
      `mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate`,
      and `whisperMenuDeleteCleansMediumRuntimeArtifacts`.
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - 남은 proof: 실제 connected-iPad에서 Small/Medium/Large clean download 후
    앱 종료/재실행 no-redownload proof가 아직 필요하다.

- `Subtitle/video close X red-dim local proof gate`
  - 완료: `EditorCloseIndicatorView`의 hit target `34pt`, red dim diameter
    `24pt`, opacity `0.50`, symbol size `13pt`를
    `EditorCloseIndicatorVisualContract`로 고정하고, 비디오/자막 close 버튼이
    같은 view contract를 쓰도록 유지했다.
  - 완료: focused Swift test
    `VideoSourceStatusDisplayPolicyTests/closeIndicatorKeepsRedDimBehindOnlyTheXInsideExistingHitTarget`
    를 추가해 red dim이 전체 close hit target보다 작고 X 뒤쪽 indicator로만
    제한되는 계약을 검증한다.
  - 완료: `BetaDeviceTestRunner`가 loaded-video snapshot 직후
    `close_indicator_red_dim_visual_contract` assertion을 기록하고,
    `analyze_beta_device_test.py --require-close-indicator-red-dim-visual-contract`
    가 비디오/자막 close identifier, loaded surface visibility, red dim
    scope/opacity/diameter, hit target, z-index/action preservation fields를
    요구하도록 했다.
  - 완료: connected-iPad landscape proof
    `ios/Reports/BetaDeviceTest/media-open-waveform-vad-basic-20260702T052000Z/`
    에서 failures `[]`, `close_indicator_visual_contract_passed=true`, visual
    snapshot count `4`, `beta-device-test-basic_video_loaded.png`를 확보했다.
    시각 확인 결과 red dim은 video/subtitle `X` indicator 뒤에만 있고 subtitle
    text, video content, nearby handles를 가리지 않았다.
  - 완료: connected-iPad portrait proof
    `ios/Reports/BetaDeviceTest/portrait-close-indicator-proof-20260702T073111Z/`
    에서 failures `[]`, `portrait_loaded_video_snapshot_count=1`,
    `close_indicator_visual_contract_passed=true`, `interface_orientation=portrait`,
    `viewport_orientation=portrait`, `window=1024x1366`, `red_dim_opacity=0.50`,
    `red_dim_diameter=24`를 확보했다.
  - 완료: `BetaDeviceTestRunner`가 required portrait geometry request/result와
    loaded-video snapshot orientation fields를 기록하고,
    `analyze_beta_device_test.py --require-portrait-loaded-video-snapshot`이
    landscape/missing portrait snapshot을 실패 처리한다.
  - validation:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - focused Swift close-indicator contract test passed once.
    - a later rerun of that focused Swift test was blocked before test body by
      simulator `RequestDenied/Busy`.
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

- `STT2 off identity proof`
  - 완료: progressive proof 전용 런치 환경변수
    `TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_CANDIDATE_ENABLED`와
    completed/cancelled/requested 로그 필드를 추가해 STT2-off 상태가
    `single_whisperkit_progressive` runtime과 동일 경로임을 직접 기록한다.
  - 완료: 연결된 iPad proof
    `ios/Reports/WhisperProgressiveProof/stt2-off-single-progressive-owned-en-20260702T025502Z/`
    가 `status=completed`로 끝났고 completed 이벤트에
    `recognition_runtime_mode=single_whisperkit_progressive`,
    `stt2_status=off`, `stt2_candidate_enabled=false`,
    `stt2_candidate_count=0`, `stt2_runtime_status=not_run`,
    `stt2_off_identity_status=measured_ok`, playback/scrub stutter
    `measured_ok`, edit p95 `1.3632ms`, recognized subtitle count `8`, and
    Taption-owned media checksum을 남겼다.
  - 완료: `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`의
    `stt2_off_matches_single_progressive` gate를 위 proof log에 연결했다.
  - 남은 proof: 실제 STT2 second-runtime execution benchmark는 아직 열려 있다.

- `STT2 on soft-fail/resource proof`
  - 완료: 연결된 iPad proof
    `ios/Reports/WhisperProgressiveProof/stt2-on-softfail-owned-en-20260702T032805Z/`
    가 `status=completed`로 끝났고 completed 이벤트에
    `stt2_candidate_enabled=true`, `stt2_candidate_count=1`,
    `stt2_status=blocked`, `stt2_runtime_status=not_run`,
    `stt2_release_gate=candidate_metadata_only`, `stt1_status=complete`,
    playback/scrub stutter `measured_ok`, edit p95 약 `1.0ms`, peak memory 약
    `260.5MB`, battery/thermal fields, recognized subtitle count `8`, and
    Taption-owned media checksum을 남겼다.
  - 완료: `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`의
    `stt2_on_resource_and_soft_fail` gate를 위 proof log에 연결하고 expected
    tokens를 추가했다. 이 gate는 STT2 실행 proof가 아니라 requested STT2가
    안전하게 `blocked/not_run` soft-fail 되는 proof다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `python3 -m json.tool docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`
    - full matrix analyzer now reports cases `7/7`, comparisons `1/1`, evidence
      gates `5/6`; remaining failures are lifecycle manifest/checksum/
      byte-count/accepted-download/post-relaunch fields only.
  - 남은 proof: actual fixed STT2 second-runtime execution benchmark remains
    open before enabling STT2 beyond blocked/not-run mode.

- `Video+subtitle-pair blank-state Auto Caption start`
  - 완료: `closeCurrentSubtitlesForRegeneration()` 이후에도 loaded video가
    유지된 상태에서 Auto Caption이 시작되는지 focused unit test
    `ContentViewModelTests/autoCaptionStartsFromClosedSubtitleBlankStateWhileKeepingLoadedVideo`
    를 추가했다.
  - 완료: `whisper_menu_recognition_started` 로그에
    `subtitle_count_before_recognition`, `blank_subtitle_state_before_recognition`,
    `video_loaded_before_recognition`,
    `selected_srt_present_before_recognition` 필드를 추가해 subtitle editor
    `[x]` blank state에서 STT가 시작된 사실을 로그로 확인할 수 있게 했다.
  - validation:
    - focused simulator test
    - generic iOS build

- `Video information popup edit-focus preservation`
  - 완료: `EditorCanvasView+Popups.requestVideoInfo()`가 비디오 정보 팝업을
    띄우면서 `editorMode = .normal(...)`로 강제 전환하던 경로를 제거하고,
    `VideoInfoPopupFocusPolicy`로 현재 자막 에디터/타임라인 텍스트 편집 모드를
    그대로 보존하도록 했다.
  - 완료: `VideoInfoPopupFocusPolicyTests`를 추가해 subtitle-editor focused
    editing mode와 timeline keyboard-retained editing mode가 팝업 open 이후에도
    유지됨을 검증한다.
  - 완료: `lesson_n_learned.md`에 video info popup은 수정불가 UI 계약이며,
    `requestVideoInfo()`가 edit focus를 훔치면 안 된다는 내용을 추가했다.
  - 완료: `VideoInfoPopupFocusPolicy` owner/test files를 changed-feature
    device validation router에 연결해 이후 변경 시 `editor_workflow` +
    `device_regression` proof로 자동 라우팅되게 했다.
  - validation:
    - focused simulator test
    - generic iOS build
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - changed-feature dry-run for `VideoInfoPopupFocusPolicy` returned
      `selected_plans=["editor_workflow","device_regression"]` and no unmapped
      files

- `Paid public ad SDK source-surface removal and audit`
  - 완료: first public paid/no-ads build target에서
    `GADApplicationIdentifier`를 `Info.plist`에서 제거하고,
    GoogleMobileAds / GoogleUserMessagingPlatform package product dependencies,
    framework links, remote package references, stale `Package.resolved` pins를
    제거했다.
  - 완료: `ios/Scripts/audit_paid_public_release_surface.py`와 fixture 기반
    unit test를 추가해 ad plist keys, ad SDK package links, stale ad package
    pins, first public release policy constants, public App Store/Help
    `Remove Ads` copy가 회귀하면 실패하도록 했다.
  - 완료: App Store review notes와 Help privacy copy의 public wording을
    `Remove Ads` product language에서 generic `ad-removal` purchase/product
    language로 낮췄다.
  - 완료: `MONETIZATION_AND_HELP_POLICY.md`를 갱신해 first public build target에
    광고 SDK/link/plist/ATT/SKAdNetwork metadata를 포함하지 않는 정책으로
    정리했다.
  - local validation:
    - `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --require-pass`
    - `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py`
    - `git diff --check`
    - generic iOS build
    - focused `AppStoreProductPageCopyTests`
  - 남은 proof: external privacy policy URL, App Store Connect privacy answers,
    pricing-proceeds proof는 계정/UI 증거가 필요하므로 release closeout 항목으로
    유지한다.

- `Paid public editor top banner reservation removal`
  - 완료: `EditorCanvasView` public editor layout에서
    `homeBannerAdPresentation.isVisible` 기반 top banner reserved height를
    제거하고, paid public top reserved height를 safe-area-only 정책
    (`EditorTopBannerLayout.paidPublicReservedHeight`)으로 고정했다.
  - 완료: public editor layout의 `HomeBannerAdSurfaceView` 생성 분기를 제거했다.
    Debug/Beta ad harness 파일과 placeholder type은 남아 있지만 editor layout에서
    더 이상 호출되지 않는다.
  - local validation:
    - `rg 'HomeBannerAdSurfaceView\\(|HomeBannerAdPlaceholderView\\(|panel\\.ad\\.banner' ios/Taption ios/TaptionTests`
      확인: public editor call site 없음; placeholder/live banner internals만 남음.
    - `git diff --check`
    - generic iOS build
    - focused layout test was attempted, but simulator launch failed before test
      body with `RequestDenied/Busy`.

- `C132 touch hot-path local optimization`
  - 완료: `TimelineTrackpadGesturePolicy` single-finger arbitration을
    squared-distance 비교로 바꿔 기본 drag/pan/playhead hold 임계값을 유지한 채
    반복 `hypot`/sqrt 호출을 제거했다.
  - 완료: `TimelineTrackpadTouchSurface` double-tap / tap-candidate checks도
    squared-distance 비교로 전환했고, single-touch active state에서는 touch point
    publish가 map/sort를 거치지 않도록 우회했다.
  - 완료: `TimelineTrackpadCompletionPolicy` 기본 8-step focus settle easing은
    precomputed progress table을 사용하도록 바꿔 반복 `pow` 계산을 제거했다.
  - 완료: `InteractionDiagnosticsLogger` threshold / `flush: true` writes를
    serial background writer로 넘기고, 명시적 `flush()`는 queued write를 drain해
    diagnostics package/background transition의 파일 가시성을 유지하도록 했다.
  - 완료: trackpad global-canvas pan의 raw viewport preview와 command
    notification을 분리했다. Viewport preview는 accepted target frame마다 즉시
    갱신하고, selection/seek 성격의 command callback은 unfinished duplicate /
    one-frame jitter를 건너뛰되 finish 이벤트는 항상 통과시킨다.
  - local validation:
    - `git diff --check`
    - generic iOS build
    - focused `TimelineTrackpadGesturePolicyTests` /
      `TimelineTrackpadCompletionPolicyTests`
    - focused `AutomationLoggerTests`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag_summary`
      passed on 2026-07-02 and confirms compact per-drag summaries still require
      the detailed latency/sample/coalesced/predicted/commit/snap/render fields
      while rejecting stale/session-mismatched evidence.
    - command-notification policy focused rerun was attempted after the later
      trackpad patch, but simulator launch failed before test body with
      `RequestDenied/Busy`; generic build remained green.
  - 남은 proof: connected-iPad XCUITest body 실행은 Automation Mode disabled /
    enable timeout 때문에 아직 behavior proof로 닫지 않았다.

- `Boundary drag session snap candidate snapshot owner`
  - 완료: boundary drag preview/release 경로가 매 호출마다
    `SubtitleBoundarySnapCandidateCache`를 새로 만들지 않고, 첫 preview update에서
    만든 session snapshot을 이후 preview/release 동안 재사용하도록 했다.
  - 완료: boundary adjustment summary와 analyzer summary에
    `snap_candidate_cache_build_count`, `snap_candidate_cache_reuse_count`,
    candidate/cut-candidate counts, `snap_candidate_cache_owner`를 추가했다.
  - local validation:
    - focused
      `SubtitleFrameTrackGestureManagerTests/boundaryDragReusesSessionSnapCandidateCacheAcrossPreviewAndRelease`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k boundary_recomputation_summary`
    - `git diff --check`
    - generic iOS build
  - 완료: `ACTION_ITEMS.md`의 `cut-boundary-candidates`는 fresh
    connected-iPad visual/performance proof에서 snap jump 또는 cut-scan
    CPU/GPU contention이 다시 보일 때만 재오픈하는 조건부 watchlist로 낮췄다.
  - 남은 proof: connected-iPad touch behavior proof는 계속 open이다.

- `Touch drag retained render packet proof plumbing`
  - 완료: analyzer가 current-session `timeline_render_packet_sample`을 compact
    touch-drag summary window와 교차해, 드래그 중 retained render state,
    cache hit/miss, stability-key unique count를 별도 summary field로 남기도록
    했다.
  - 완료: 새 gate
    `--require-touch-drag-retained-render-packet-evidence`를 추가해, touch drag
    window 안에 retained render packet cache-hit evidence가 없으면 proof가
    실패하도록 했다.
  - local validation:
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`
  - 남은 proof: 실제 connected iPad에서 touch widget/playhead/boundary handles/red
    slice/global canvas movement를 실행한 로그로 이 gate를 통과해야 behavior
    proof가 닫힌다.

- `Recognition menu progress, VAD startup, waveform partials, and model cache hardening`
  - 완료: `Auto Caption` 메뉴 텍스트 아래 progress slot을 항상 예약해 텍스트가
    위아래로 움직이지 않게 했고, 모델 다운로드는 pink, recognition 진행은 blue
    progress bar로 구분했다.
  - 완료: 영상 load 직후 waveform 최종 표시를 기다리지 않고 speech-region/VAD
    extraction을 시작하도록 바꿨고, waveform extractor/loader가 partial
    peak/cache progress를 publish할 수 있게 했다.
  - 완료: Whisper model cache restore/download-skip 기준을 complete CoreML artifact
    set으로 강화해 partial `MelSpectrogram.mlmodelc` 폴더를 installed 상태로
    오인하지 않게 했다.
  - validation:
    - generic iOS build
    - focused model-cache / waveform / VAD / progress tests were attempted again
      on 2026-07-02, but simulator launch failed before test bodies with
      `RequestDenied/Busy`; earlier focused proof for these dirty changes remains
      the working local evidence until the simulator runner clears.
  - 남은 proof: manifest/storage-pressure rollback, Medium public-enable gate,
    and connected-iPad release-quality matrix evidence remain open.

- `Whisper model install checksum hydrate repair guard`
  - 완료: app 재실행 시 모델 캐시를 hydrate할 때 저장된 install-info checksum과
    현재 모델 artifact checksum을 비교한다. Taption metadata
    `taption-model-install.json`은 checksum 입력에서 제외해, 설치 정보 파일을
    저장한 것만으로 모델 checksum이 흔들리지 않게 했다.
  - 완료: 완전한 모델 폴더의 저장 checksum이 실제 artifact checksum과 다르면
    모델 폴더를 삭제하지 않고 install-info를 실제 digest로 재작성한 뒤 installed
    상태로 복구한다. 이때 `checksum_mismatch_model_count`와
    `checksum_mismatch_repaired_model_count`를 함께 로그에 남긴다.
  - local validation:
    - focused
      `ContentViewModelTests/whisperMenuHydrateRepairsInstallInfoChecksumMismatchWithoutDeletingCompleteDirectory`
    - `git diff --check`
    - generic iOS build
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    restored Small after relaunch with no download event. Medium/Large full
    lifecycle proof remains open because those models were not installed in that
    device state.

- `Whisper model checksum refresh off-MainActor`
  - 완료: download/prepare/prewarm/recognition completion/cancel/failure 경계에서
    전체 model artifact directory checksum 계산을 MainActor 밖 utility task로
    이동했다. MainActor는 install-info 쓰기와 menu state 갱신만 수행한다.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-bgchecksum-20260702T081500Z/`
    passed with failures `[]`; prewarm heartbeat p95/max was `21.1/25.9ms`,
    improved from the prior `130.8/269.6ms` failure in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-repairmismatch-20260702T074500Z/`.
  - validation:
    - `git diff --check`
    - generic iOS build-for-testing

- `Whisper local-cache skip writes verified install checksum`
  - 완료: Download 버튼이 이미 complete local model directory를 발견해
    네트워크 다운로드를 건너뛰는 경로에서도, 빈 checksum 대신 hydrate와 같은
    artifact digest를 계산해 `taption-model-install.json`에 저장하도록 했다.
    이 경로가 빈/stale install-info를 남겨 다음 앱 실행 때 mismatch repair 또는
    재다운로드처럼 보이는 상태를 만들 수 있는 원인을 줄였다.
  - local validation:
    - focused
      `ContentViewModelTests/whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask`
    - `git diff --check`
    - generic iOS build
  - 남은 proof: 실제 connected iPad에서 Small/Medium/Large를 다운로드한 뒤 앱
    종료/재실행 후 `cache_restored`와 no-redownload 로그를 확인해야 release
    proof가 닫힌다.

- `Whisper partial model storage cleanup and download-failure rollback`
  - 완료: partial model cleanup에 `reason` 필드를 추가해 `cancelled`,
    `storage_pressure`, `download_failed`를 로그에서 구분할 수 있게 했다.
  - 완료: model download 일반 실패 경로도 partial artifacts를 rollback cleanup한
    뒤 `whisper_menu_model_download_rollback_completed`를 기록한다. 취소뿐
    아니라 실패 뒤에도 half-installed 폴더가 다음 실행에 남지 않게 하는
    로컬 proof다.
  - validation:
    - focused
      `ContentViewModelTests/whisperMenuCancelDownloadUpdatesStateAndKeepsRecognitionTaskSeparate`
    - focused
      `ContentViewModelTests/whisperMenuStoragePressureCleanupRemovesPartialModelArtifacts`
    - focused
      `ContentViewModelTests/whisperMenuDownloadFailureRollbackRemovesPartialModelArtifacts`
  - 남은 proof: 실제 connected iPad post-relaunch Small/Medium/Large persistence
    proof는 아직 열려 있다.

- `Medium model manifest gate restored`
  - 완료: `medium_multilingual` runtime download를 manifest proof 전에는 다시
    disabled로 고정했다. Download action은 네트워크 작업을 시작하지 않고
    `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`,
    `runtime_download_supported=false`로 reject 로그를 남긴다.
  - 완료: 이미 complete artifact set으로 설치되어 있는 Medium 모델은 manifest
    gate와 분리해 usable/delete 가능 상태로 유지한다. 즉, public remote download
    enablement와 local installed artifact usability를 구분한다.
  - validation:
    - focused Medium gate tests on `CodexIPad` iOS `26.5`:
      `whisperMenuDownloadBlocksMediumUntilManifestProof`,
      `mediumInstalledUsableLogSeparatesRuntimeUsabilityFromManifestGate`, and
      `whisperMenuDeleteCleansMediumRuntimeArtifacts`.
    - `git diff --check`
    - generic iOS build
  - 남은 proof: connected-iPad post-relaunch Medium proof remains open before
    runtime download can be enabled beyond the local manifest acceptance gate.

- `Auto Caption model resource review/help wording`
  - 완료: Help Privacy Policy와 App Review notes가 다운로드된 Auto Caption 모델을
    app container에 저장되는 local ML resource files로 설명하고, executable code가
    아니며 Auto Caption menu에서 제거 가능하다고 명시한다.
  - validation:
    - focused Help/App Store copy tests were attempted on 2026-07-02, but
      simulator launch failed before test bodies with `RequestDenied/Busy`.
    - `git diff --check`
    - generic iOS build

- `STT release matrix evidence gate hardening`
  - 완료: `release_wording_local_ml_resource` gate에 Help/App Review source
    paths와 expected text tokens를 연결해 local ML resource / not executable
    code / Auto Caption menu wording proof가 matrix에서 통과하도록 했다.
  - 완료: evidence gate analyzer가 JSON evidence의 dot-path expected values를
    검증할 수 있게 했다.
  - 완료: `model_lifecycle_manifest_checksum_storage` gate가 structured partial
    evidence
    `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json`을
    읽고, 아직 남은 proof를
    field-specific failure로 보고하도록 했다.
  - 완료: `WhisperRecognitionModelChecksum.byteCount(...)`를 추가하고
    `WhisperRecognitionSkeletonTests/modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch`
    로 Taption-controlled Medium manifest entry, expected checksum, expected
    byte count, non-executable download metadata, and accepted local download
    proof를 검증했다. Byte-count mismatch는 계속
    `medium_download_proof_missing`으로 막힌다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected until connected-iPad post-relaunch persistence proof is attached.

- `STT model lifecycle relaunch-only device proof harness`
  - 완료: `stt_model_lifecycle_relaunch` beta plan, analyzer gate, and runner
    script을 추가해 앱 재실행 후 hydrate 결과를 다운로드 없이 검증할 수 있게
    했다.
  - 완료: connected-iPad negative proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-missing-models-20260702T034338Z/`
    를 실행했고, analyzer는 Small/Medium/Large 모두 missing, download event
    count `0`으로 정확히 실패 처리했다.
  - 완료: connected-iPad Small persistence proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    를 실행했고, Small은 `stt_model_lifecycle_post_relaunch_ok_model_ids`에
    포함됐으며 `post_relaunch_download_started_count=0`이었다.
  - 완료: background-checksum patch 이후 재확인
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bgchecksum-small-20260702T082500Z/`
    에서도 Small은 유지됐고 download event count는 `0`이었다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - generic iOS build
  - 남은 proof: Medium/Large 설치 가능 상태를 만든 뒤 앱 종료/재실행 후 같은
    plan이 pass해야 release matrix device field를 true로 바꿀 수 있다.

- `Recognition playback/edit parallelism background-lane priority slice`
  - 완료: Auto Caption 중 공유 clip-audio cache 준비 task가 playback/editor lane과
    불필요하게 경쟁하지 않도록 background priority policy를 추가했다. Small/idle
    대기 상황은 `user_initiated_waiting`으로 유지하고, playback/edit active 또는
    Medium/Large 모델은 `.utility`로 내려 `utility_interactive` /
    `utility_heavy_model` 로그를 남긴다.
  - 완료: recognition completed 로그가 마지막 packet의 governor 상태만 보지
    않고, 인식 중 관측된 `resource_governor_*_during_recognition` throttle
    aggregate를 보존하도록 했다.
  - 완료: runtime resource governor가 active editor interaction에서는 Small /
    Medium / Large 모두 worker count를 낮추도록 했다. Small playback-only는
    기존 속도를 유지하고, Medium/Large playback은 계속 throttle한다.
  - validation:
    - generic iOS build
    - `git diff --check`
    - focused
      `ContentViewModelTests/whisperRecognitionBackgroundTaskPriorityProtectsInteractiveLanes`
    - focused
      `ContentViewModelTests/whisperProgressiveCompletionRuntimeFieldsPreserveObservedThrottleAggregate`
    - focused
      `WhisperRecognitionSkeletonTests/resourceGovernorThrottlesEditingForAllModelsAndPlaybackForHeavyModels`
  - 남은 proof: 실제 connected iPad의 large local video recognition 중 playback/edit
    benchmark에서 heartbeat/playback/edit fields가 measured로 통과해야 병렬화
    항목 전체를 닫을 수 있다.

- `Recognition parallelism proof analyzer gate hardening`
  - 완료: `analyze_whisper_progressive_proof.py`에
    `--require-playback-edit-measured`와
    `--require-resource-governor-throttle-during-recognition`을 추가했다.
    Playback/scrub/edit responsiveness가 `not_measured`이거나 default zero이면
    실패하고, recognition 중 `interactive_throttle` aggregate가 없으면 실패한다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `git diff --check`
  - 남은 proof: 실제 connected iPad large-video 병렬화 run에서 이 direct proof
    gate와 beta device gate를 함께 통과해야 한다.

- `Recognition large beta background-lane proof gate`
  - 완료: `analyze_beta_device_test.py`에
    `--require-whisper-background-lane-priority`와
    `--expected-whisper-background-task-priority`를 추가했다.
  - 완료: `stt_large_document_picker_repro` default analyzer args가
    `utility_heavy_model` background task priority를 요구하도록 했다.
  - validation:
    - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_analyze_whisper_progressive_proof.py ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - `git diff --check`
  - 남은 proof: 실제 connected iPad Large run에서
    `whisper_menu_recognition_background_lane_started`가
    `shared_clip_audio_cache_task_priority=utility_heavy_model`으로 기록되어야
    한다.

- `Whisper partial model cache repair on hydrate`
  - 완료: hydrate 중 expected Whisper model directory가 존재하지만 complete
    artifact set이 아니면 installed 상태로 복구하지 않고 partial directory를
    제거해 다음 다운로드/설치가 깨끗하게 다시 시작되도록 했다.
  - 완료: complete directory의 saved install-info checksum이 현재 artifact
    checksum과 맞지 않으면 stale directory를 제거하지 않고 install-info를 현재
    digest로 재작성한 뒤 installed 상태로 복구한다. 실제 complete cache를
    삭제하지 않아 앱 재실행 후 같은 모델을 다시 다운로드하는 루프를 막는다.
  - 완료: download completion writes install-info checksum using the same
    directory digest that hydrate verifies, excluding Taption's own
    `taption-model-install.json` metadata file.
  - 완료: repair 결과를 `partial_repaired_model_count`,
    `partial_repaired_model_ids`, `partial_repair_failed_model_count`,
    `partial_repair_failed_model_ids`, `checksum_mismatch_repaired_model_count`,
    and `checksum_mismatch_repaired_model_ids` diagnostics로 남긴다.
  - validation:
    - focused
      `ContentViewModelTests/whisperMenuPartialModelDirectoryDoesNotHydrateAsInstalled`
    - focused
      `ContentViewModelTests/whisperMenuMelOnlyModelDirectoryDoesNotHydrateAsInstalled`
    - focused
      `ContentViewModelTests/whisperMenuHydrateRejectsInstallInfoChecksumMismatch`
    - 첫 iOS 26.5 simulator attempt는 `Busy / Application failed preflight
      checks`로 테스트 body 전 실패했으나, iOS 26.4 iPad Air 11-inch simulator
      target에서는 focused model-cache repair tests가 통과했다.
    - connected-iPad launch proof
      `ios/Reports/WhisperProgressiveProof/model-cache-repair-launch-20260702T020727Z/`
      logged `checksum_mismatch_repaired_model_ids=large_multilingual` at
      `2026-07-02T02:07:16.366Z`, followed by mismatch count `0` at
      `2026-07-02T02:07:28.343Z`.
  - 남은 proof: connected-iPad post-relaunch Small/Medium/Large persistence
    proof remains open.

- `STT release matrix Korean small fresh-field proof`
  - 완료: connected iPad direct-launch proof
    `ios/Reports/WhisperProgressiveProof/ko-small-warm-fresh-fields-20260702T015707Z/`
    로 Korean small warm matrix case를 fresh proof log에 연결했다.
  - 핵심 fields: failures `[]`, recognized subtitle count `32`, first visible
    draft after prepare `1.4327s`, elapsed `5.7538s`, real-time factor `0.1235`,
    peak memory `320.7MB`, battery status `sampled`, thermal max `nominal`,
    edit responsiveness p95 `0.854ms`, and prewarm prepare elapsed `26.16s`.
  - 완료: release matrix default required fields now require cancellation /
    playback / scrub status fields by default, but not fake zero count/latency
    values. Real stress proof can add numeric count/latency requirements in a
    dedicated case.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but `ko_small_warm_short` now passes and total case pass count is
      `1 / 7`.

- `STT release matrix Taption-owned English proof`
  - 완료: proof identity fields now include `media_ownership`, and
    `ios/Scripts/run_whisper_progressive_device_proof.sh` can pass
    `PROOF_MEDIA_OWNERSHIP` into the app proof environment.
  - 완료: generated a local Taption-owned English fixture and captured connected
    iPad direct-launch proof; the matrix now points at the refreshed playback /
    scrub stress proof
    `ios/Reports/WhisperProgressiveProof/stt-playback-scrub-stress-owned-en-r2-20260702T023955Z/`.
  - 핵심 fields: `media_ownership=taption_owned`,
    `media_sha256=5c63517d101fb92b1d84b526f2bf65fe08e01b280d9eeed081d00d7cef6b5837`,
    `media_byte_count=61620`, failures `[]`, recognized subtitle count `8`,
    first visible draft after prepare `0.4873s`, elapsed `1.1907s`, real-time
    factor `0.0617`, peak memory `266.8MB`, battery status `sampled`, thermal
    max `nominal`, and edit responsiveness p95 `1.026ms`.
  - 완료: playback/scrub stress evidence is now measured instead of
    status-only: `playback_stutter_status=measured_ok`,
    `playback_time_delta_max_sec=0.2985`,
    `playback_ready_sample_count=1`, `playback_frame_progressed_count=1`,
    `scrub_stutter_status=measured_ok`, and seek p95 `0.955ms`.
    Cancellation remains open with `cancellation_status=not_run`.
  - 완료: release matrix now requires cold-start/prewarm visibility fields
    `proof_prewarm_before_timer` and `prestart_prepare_elapsed_sec` in default
    STT rows and in the Taption-owned English custom row, so post-prepare
    latency cannot hide model prepare/prewarm cost.
  - 완료: connected-iPad cancellation proof
    `ios/Reports/WhisperProgressiveProof/stt-cancellation-owned-en-20260702T024753Z/`
    is attached to the new `recognition_cancellation_measured` matrix evidence
    gate. It cancelled after a visible draft and before finalization with
    `cancellation_status=measured_ok`, `cancellation_trigger=visible_draft`,
    `recognition_stream_active_at_cancel=true`,
    `cancelled_packet_is_final=false`, recognized subtitle count `2`, removed
    temporary row count `1`, and first visible draft latency `0.5002s`.
  - validation:
    - focused
      `ContentViewModelTests/whisperProgressiveProofAuditPolicyBuildsLocaleLanguageAndMediaIdentityFields`
    - `ios/Scripts/run_whisper_progressive_device_proof.sh`
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but `ko_small_warm_short` and `en_taption_owned_short` now pass;
      total case pass count is `2 / 7`.

- `STT release matrix noisy and mixed synthetic fixture proof`
  - 완료: locally generated synthetic noisy/low-volume and mixed
    silence/dialogue fixtures were captured on the connected iPad through the
    direct-launch progressive proof path.
  - noisy/low-volume proof:
    `ios/Reports/WhisperProgressiveProof/noisy-low-volume-20260702T021541Z/`
    with failures `[]`, recognized subtitle count `8`, first visible draft
    `0.4432s`, elapsed `1.1399s`, real-time factor `0.0894`, and protected edit
    hash match.
  - mixed silence/dialogue proof:
    `ios/Reports/WhisperProgressiveProof/mixed-silence-dialogue-20260702T021602Z/`
    with failures `[]`, recognized subtitle count `7`, first visible draft
    `0.4387s`, elapsed `1.2538s`, real-time factor `0.0659`, and protected edit
    hash match.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh` for both fixtures
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected, but matrix case pass count is now `4 / 7`.

- `STT release matrix Large Korean fresh-field proof`
  - 완료: connected iPad direct-launch proof now covers Large Korean 60s
    clear-voice, 60s filter-off, and 180s long-form filter-off rows with fresh
    duration/resource/edit fields.
  - 60s clear-voice proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-60s-clearvoice-fresh-fields-20260702T021802Z/`
    with failures `[]`, recognized subtitle count `31`, first visible draft
    `1.8334s`, elapsed `7.2627s`, real-time factor `0.1613`, peak memory
    `280.9MB`, battery status `sampled`, thermal max `nominal`, and edit
    responsiveness p95 `0.833ms`.
  - 60s filter-off proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-60s-filteroff-fresh-fields-20260702T022131Z/`
    with failures `[]`, recognized subtitle count `32`, first visible draft
    `1.5536s`, elapsed `6.9940s`, real-time factor `0.1610`, peak memory
    `285.9MB`, battery status `sampled`, thermal max `nominal`, and edit
    responsiveness p95 `0.830ms`.
  - 180s long-form filter-off proof:
    `ios/Reports/WhisperProgressiveProof/ko-large-180s-filteroff-fresh-fields-20260702T022345Z/`
    with failures `[]`, recognized subtitle count `82`, first visible draft
    `2.8667s`, elapsed `19.0846s`, and real-time factor `0.1809`.
  - 완료: Large filter-off comparison passes against clear-voice with no
    one-line violations, no RTF regression, and subtitle/recognized-count delta
    within budget. The 180s long-form Large threshold is intentionally separate
    at `3.0s` so 60s proof keeps the stricter `2.0s` budget.
  - validation:
    - `ios/Scripts/run_whisper_progressive_device_proof.sh` for all three Large
      rows
    - `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    - full `analyze_stt_release_quality_matrix.py` still exits nonzero as
      expected because STT2/lifecycle evidence gates remain open, but the case
      side now passes `7 / 7` and the comparison side passes `1 / 1`.

- `C131 selected-subtitle publish deferral and widget stale-width proof guard`
  - 완료: active playback 중에는 active-subtitle visual highlight를 즉시 유지하되,
    heavyweight `selectedSubtitleID` publish는 playback stop / scrub / explicit
    edit intent까지 지연하도록 C107b playback selection sync 정책을 조정했다.
  - 완료: playhead time widget 및 subtitle preview widget의 intrinsic width 측정
    직후 한 layout pass 동안 발생하는 stale placement sample을 proof log에서
    제외해 `applied_below_measured` false failure를 제거했다.
  - connected-iPad proof:
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`
  - 핵심 fields:
    - snap-on/snap-off: required failures `0`, failures `[]/[]`,
      display/source/observer `120/30/30`, frame drops `0/0`, playback cache
      rebuilds `0/0`, render packet samples `16/16`, boundary crossings `70/70`,
      active-subtitle projection reuse `302/301`, deferred selected-subtitle
      changes `69/69`, selected-subtitle publishes `1/1`, CPU p95 `58.3/56.5`,
      SwiftUI publish events `0/0`, widget stale-width analyzer failures `0/0`,
      playhead handle/grip desync `0.0/0.0`.
  - local validation:
    - `git diff --check`
    - generic iOS build
    - focused playback selection tests passed before the widget proof patch; a
      later simulator rerun was blocked by `RequestDenied/Busy`, so the final
      widget proof is the connected-iPad matrix above.

## 2026-06-27

- `bottom STT menu / Whisper action proof`
  - 완료: 하단 오른쪽 메인 메뉴의 `자막` 다음 위치에 STT 메뉴 유지,
    당시 Korean/English STT 메뉴 표시, 모델 3종 선택, 다운로드 진행 상태,
    다운로드 취소, 삭제, start/stop, 생성 자막 형광 파랑 스타일 proof를
    연결된 iPad에서 검증했다. 현재 user-facing 메뉴명은 `자동자막` /
    `Auto Caption`으로 정리되어 있다.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`

## 2026-06-28

- `C103 visible-range render-node filtering and NLE analyzer gates`
  - 완료: subtitle timeline render path가 `layout.visibleFrameRange(totalFrames:)`
    기준 one-viewport padding window를 사용하도록 전환했고, active/selected/editing
    등 pinned subtitle block은 C103 visible window 밖이어도 보존했다.
  - 완료: compact diagnostics와 analyzer gate를 추가했다:
    `is_c103_visible_range_filtering_active`,
    `visible_subtitle_render_node_count`,
    `subtitle_render_node_skipped_count`,
    `frame_time_widget_sync_sample_count`.
  - 완료: playhead time/frame widget runtime placement sample과 analyzer failure
    fields를 추가해 out-of-bounds, unexpected right-side, overlap 상태를
    connected-iPad proof에서 잡을 수 있게 했다.
  - commit: `5333020c Implement C103 NLE visible range diagnostics`
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c103-changed-feature-20260628T2234Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-on-20260628T2238Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c103-dense-nle-snap-off-20260628T2240Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      `swiftui_publish_event_count=0`, `failures=[]`.
    - C103 evidence: all four required C103 fields recorded `17` times and
      filtering state was `active`.
    - widget proof: snap-on placement samples `138`, snap-off placement samples
      `147`, with out-of-bounds/unexpected-right/overlap counts all `0`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. CPU p95 실측, frame-drop/cache rebuild
    count, visual snapshot, and widget error-count proof를 completion ledger에
    명시해야 한다는 QA 지적을 반영했다.
  - residual risk: C103 proof kept CPU p95 near `97.0` and
    `subtitle_render_node_skipped_count=0` in the 48-subtitle dense proof, so the
    next live NLE owner remains retained render packets, off-main text
    measurement, overlay layer ownership, or diagnostics I/O.

- `C104 retained render packet diagnostics and proof gate`
  - 완료: render packet samples now include retained render-window state,
    retained-window cache hit/miss, render frame-window lower/upper/span, stable
    static-render signature ID, and render packet stability key.
  - 완료: `analyze_device_timeline_log.py` now supports
    `--require-c104-retained-render-packet-evidence` / `--require-c104-evidence`
    and summarizes retained-window hit/miss counts, unique stable signatures,
    render-window span, and playback stability-key changes.
  - 완료: changed-feature validation maps C104 owner files to `basic_features`
    and `nle_playback`, while analyzer/script changes map to validation infra so
    C104 proof does not fail as `unmapped_files`.
  - connected-iPad proof:
    `ios/Reports/BetaDeviceTest/c104-changed-feature-20260628T2303Z/`
    with `basic_features` and `nle_playback` passed.
  - 핵심 fields from `nle-device-timeline-analysis.txt`:
    `render_packet_sample_count=16`, C104 required fields recorded `16` times,
    `c104_retained_render_window_cache_hit_count=15`,
    `c104_retained_render_window_cache_miss_count=0`,
    `c104_playback_stability_key_change_count=0`,
    `c104_render_packet_stability_key_unique_count=2`,
    `playback_cache_rebuild_event_count=0`, `frame_drop_count=0`,
    `cpu_p95_percent=95.6`.
  - visual snapshots:
    - `beta-device-test-playback_ready.png`
    - `beta-device-test-playback_completed.png`
  - Jammini handoff 판정: 수정채택. Static signature rect-X canonicalization은
    potential optimization으로 보류했다. 현재 `SubtitleSegmentTrackCanvasLayer`
    Equatable이 drawing rect와 직접 연결되어 있어 X 좌표를 바로 제외하면 segment
    position이 freeze될 UI 위험이 있으므로, C104 device proof 결과에 따라
    다음 owner를 C105/C106/C107로 넘긴다.

- `C105 static text reuse diagnostics and paid-first bundle audit`
  - 완료: timeline subtitle text body를 equatable static wrapper로 감싸 playback
    tick churn과 static text reuse path를 분리하고, render packet sample에 C105
    text measurement evidence fields를 추가했다.
  - 완료: analyzer/runner가 `--require-c105-text-layout-measurement-evidence`
    gate를 사용하도록 확장했고, changed-feature routing에
    `SegmentTimelineBlockView.swift`와 `Info.plist` owner mapping을 추가했다.
  - 완료: paid-upfront/no-ads public runtime audit 결과 production AdMob app/ad-unit
    IDs와 SKAdNetwork metadata를 public bundle surface에서 제거했다. Google
    Mobile Ads SDK가 아직 링크된 상태라 bootstrap crash 방지를 위해 sample
    `GADApplicationIdentifier`는 남겼다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105-changed-feature-20260628T2326Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-on:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-on-20260628T2328Z/`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c105-dense-snap-off-20260628T2330Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105 required fields recorded `17` times, failures `[]`.
    - CPU p95: snap-on `96.3`, snap-off `94.9`.
    - C105 text measurement counts were `0` in dense playback because the current
      viewport collapsed timeline text; this rules out visible text measurement
      as the current dense CPU owner.
  - Jammini / subagent handoff 판정: 수정채택. Runtime paid-first direction and
    missing text-measurement proof concerns were useful, but speculative
    main-thread stall fields were rejected until Swift emits such timing evidence.
  - residual risk: GoogleMobileAds/UMP remain linked in the release target, and
    dormant premium/ad code remains hidden by policy gates. Final App Review
    privacy closeout should either remove the linked SDK path or keep proving it
    never starts in public runtime.

- `C106 overlay layer ownership diagnostics`
  - 완료: subtitle frame track의 dynamic fill overlays와 subtitle playhead tail
    primitives를 `SubtitleFrameTrackDynamicOverlayLayer` owner로 묶고, static
    subtitle canvas는 기존 `SubtitleSegmentTrackCanvasLayer(...).equatable()` 경로에
    유지했다.
  - 완료: render packet sample에 C106 overlay ownership fields를 추가하고,
    analyzer/runner가 `--require-c106-overlay-ownership-evidence` gate를 snap-on /
    snap-off NLE proof에 포함하도록 확장했다.
  - connected-iPad proof:
    - changed-feature snap-on:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z/`
      with `basic_features` and `nle_playback` passed.
    - strict snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt`
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/`
  - 핵심 fields:
    - snap-on/snap-off: `display_fps_max=120.0`, `source_fps_max=30.0`,
      `observer_fps_max=30.0`, `frame_drop_count=0`,
      `playback_cache_rebuild_event_count=0`, `render_packet_sample_count=17`,
      C103/C104/C105/C106 required fields recorded `17` times, failures `[]`.
    - C106: `c106_overlay_ownership_record_count=17`,
      `c106_dynamic_overlay_count_max=6.0`,
      `c106_playback_overlay_packet_stability_key_change_count=0`.
    - CPU p95: snap-on `97.2`, snap-off `100.1`.
  - Jammini / subagent handoff 판정: 수정채택. QA packet의 false-confidence
    warning은 채택했지만, actual body reevaluation count를 새로 주장하지 않고
    static packet / dynamic overlay owner separation evidence로 범위를 좁혔다.
  - residual risk: C106 proves overlay ownership evidence and analyzer gates, but
    the dense playback CPU owner remains unresolved. Next owner is C107 diagnostics
    I/O rate measurement before any logging throttle or batching experiment.

- `C107 diagnostics I/O budget measurement gate`
  - 완료: `analyze_device_timeline_log.py` now summarizes current-session
    diagnostics I/O evidence: latest file bytes, session record count, session
    duration, records/sec, top event counts/rates, and hot-event counts/rates.
  - 완료: analyzer gates now fail when C107 evidence is missing or when optional
    records/sec, latest-file-bytes, or hot-event-rate thresholds are exceeded.
    C107 session scoping is strict: post-launch unscoped or mismatched session
    records are reported and fail the C107 gate.
  - 완료: changed-feature and NLE validation matrix runners now require
    `--require-c107-diagnostics-io-budget-evidence` for dense `nle_playback`
    proof.
  - proof:
    - focused Python tests:
      `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
      passed `75` tests.
    - `git diff --check` passed.
    - C106 snap-on reanalysis:
      `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-c107.txt`.
    - C106 snap-off reanalysis:
      `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis-c107.txt`.
  - 핵심 fields:
    - snap-on: failures `[]`, `c107_records_per_second=13.810`,
      `c107_latest_file_bytes=18997589`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.750/sec`, `playhead_time_widget_placement_sample` rate
      `6.442/sec`, `playback_active_subtitle_synced` rate `3.133/sec`,
      CPU p95 `97.2`.
    - snap-off: failures `[]`, `c107_records_per_second=13.508`,
      `c107_latest_file_bytes=19198658`, `c107_unscoped_record_count=0`,
      `c107_session_mismatch_record_count=0`, `timeline_render_packet_sample`
      rate `0.746/sec`, `playhead_time_widget_placement_sample` rate
      `6.184/sec`, `playback_active_subtitle_synced` rate `3.114/sec`,
      CPU p95 `100.1`.
  - subagent 판정: Agent 1/Bohr 수정채택. Strict C107 session scoping and
    threshold-missing-evidence failures were added. Agent 2/Descartes 채택:
    C107 runner scope is NLE-only, with negative tests for non-NLE commands.
    Agent 3/Faraday 채택: analyzer-only C107 does not trigger STT/full
    validation, App Store pricing, or generic iOS build.
  - Jammini handoff 판정: 수정채택. `render_packet_sample` is already low-rate
    proof and should not be the first throttling target; the next optimization
    owner is high-frequency playhead widget placement and active-subtitle sync
    publish coalescing.
  - residual risk: This checkpoint measures and gates diagnostics I/O evidence
    but does not reduce CPU by itself. A fresh connected-iPad run is required
    after C107b publish coalescing changes.

- `C107b playback publish coalescing`
  - 완료: clean playback time/frame widget placement diagnostics are coalesced
    while anomaly, layout-change, paused, scrub/edit, and failure samples remain
    immediate.
  - 완료: automatic playback selected-subtitle publishes are deferred during
    ordinary playback. The visible playback highlight follows the active
    subtitle, deferred selection flushes once on playback stop, and silent gap
    projections no longer become pending playback selections.
  - 완료: analyzer/runner gates now require C107b evidence and fail if playhead
    widget placement or active-subtitle sync rates exceed the configured budget.
    Changed-feature routing now maps
    `EditorCanvasView+TimelineContextFactory.swift` to `basic_features` and
    `nle_playback` so this playback-visible owner cannot bypass device proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`
      with `basic_features` and `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.922`,
      `c107b_playhead_widget_placement_rate_per_second=0.487`,
      `c107b_playhead_widget_diagnostic_coalesced_count=190`,
      `c107b_active_subtitle_sync_rate_per_second=3.142`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `91.3`.
    - snap-off: `app_version=01.00.20`, `app_build=76`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c107_records_per_second=7.870`,
      `c107b_playhead_widget_placement_rate_per_second=0.442`,
      `c107b_playhead_widget_diagnostic_coalesced_count=177`,
      `c107b_active_subtitle_sync_rate_per_second=3.139`,
      `c107b_selected_subtitle_publish_count=1`, CPU p95 `90.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_00-55-11-+0900.xcresult` passed `7` focused
    C107b/version tests on connected iPad.
  - Jammini handoff 판정: 수정채택. The 120 Hz visual cadence warning was
    adopted by coalescing diagnostic/selection streams only, not the display
    tick path. The requested screenshot/log proof is recorded above.
  - residual risk: CPU p95 improved from the C106/C107 saturated range but
    remains around `90-91`. Do not guess the next reducer; use boundary
    transaction proof or a wider text-visible C105b fixture before changing
    another hot path.

- `C108 boundary transaction proof gate`
  - 완료: playback active-subtitle boundary crossings now log C108 transaction
    identity, frame/delta context, previous/next segment context, and transition
    kind. SwiftUI playback publish budget samples also include `current_frame`.
  - 완료: analyzer/runner gates now require boundary-adjacent evidence and can
    fail a no-video-drop run when C108 identity, active sync, render packet,
    playhead widget, CPU, tick budget, publish budget, or frame-drop counter
    proof is missing/under-covered. Boundary and playback-sync owner paths now
    route to `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.643`,
      boundary-near tick-skip max `38`, boundary-near playback position publish
      max `49`, CPU p95 `94.7`.
    - snap-off: `app_version=01.00.21`, `app_build=77`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`, active/render/tick/publish/
      frame-drop coverage `1.0`, playhead widget coverage `0.629`,
      boundary-near tick-skip max `41`, boundary-near playback position publish
      max `49`, CPU p95 `94.5`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_01-28-25-+0900.xcresult` passed `3` focused
    C108/version tests on connected iPad.
  - subagent 판정: Hubble 수정채택 for runtime event/field ownership, Dirac
    수정채택 for analyzer/test gate design, Euler 채택 for validation scope.
    Jammini bootstrap succeeded, but C108 delegate/probe physical handoff was
    not received before closeout, so no Jammini C108 packet was adopted.
  - residual risk: C108 is proof/instrumentation, not a CPU fix. CPU p95 remains
    about `94-95`; the next reducer should target boundary-near playback
    position publishes and tick-skip bursts while preserving C108 identity proof
    and `display_fps=120`.

- `C109 boundary reducer`
  - 완료: ordinary playback live-position anchors are coalesced to a model-update
    cadence while the 120 Hz display-link render path remains untouched.
    Boundary live-position publishes are coalesced into the same tick's full
    boundary videoState transaction, and timeline drag/scrub/loop paths bypass
    the reducer.
  - 완료: analyzer/runner gates now require C109 playback-position coalescing
    evidence and fail when boundary-near playback position publish or tick-skip
    bursts exceed the configured budget.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=33`,
      `c109_playback_position_publish_coalesced_count=241`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `89.0`.
    - snap-off: `app_version=01.00.22`, `app_build=78`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=20`,
      `c109_boundary_tick_skip_burst_max=32`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`, CPU p95 `92.3`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-08-54-+0900.xcresult` was run with five focused
    C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Hubble 수정채택 for Swift reducer direction, Dirac
    수정채택 for analyzer gate, Euler 채택 for validation checklist. Jammini
    handoff `review_taption_c109_boundary_reducer_20260629.md` is 수정채택:
    the reducer preserves `display_fps=120`, keeps C108 identity, and now
    bypasses timeline drag/scrub/loop paths.
  - residual risk: CPU p95 improved but remains around `89-92`. The next owner
    is C110 localized boundary visual transaction: reduce whole-surface
    videoState invalidation around active subtitle changes while preserving C108
    identity, C109 coalescing, and 120 Hz display cadence.

- `C110 localized boundary visual transaction`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    require a whole-surface `videoState` publish. The model keeps C109
    playback-position coalescing, then sends a localized previous/next subtitle
    visual transaction for playback highlight and video subtitle overlay updates.
  - 완료: scrub preview, timeline drag, and selected-subtitle loop playback stay
    on the existing immediate publish path so editing precision and loop
    behavior bypass the reducer.
  - 완료: analyzer/runner gates now require C110 localized boundary visual
    transaction evidence, previous/next cell identity, affected cell counts, and
    whole-surface videoState invalidation counts.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=30`,
      `c109_playback_position_publish_coalesced_count=248`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `91.0`.
    - snap-off: `app_version=01.00.23`, `app_build=79`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c108_boundary_identity_record_count=70`,
      `c109_boundary_playback_position_publish_count_max=19`,
      `c109_boundary_tick_skip_burst_max=27`,
      `c109_playback_position_publish_coalesced_count=244`,
      `c109_boundary_position_publish_coalesced_count=70`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c110_active_highlight_previous_next_cell_identity_record_count=70`,
      CPU p95 `85.7`.
  - iPad focused XCTest:
    `Test-Taption-2026.06.29_02-32-48-+0900.xcresult` was run with five focused
    C110/C109/C108/version tests and xcodebuild exited `0`.
  - subagent/Jammini 판정: Chandrasekhar 수정채택 for Swift localized
    transaction implementation, Parfit 채택 for fail-closed analyzer gate,
    Lovelace 수정채택 for commercial-NLE invariant review. Jammini handoff
    `review_taption_c110_localized_visual_transaction_20260629.md` is
    수정채택: C110 proof must preserve `display_fps=120`, C108/C109 evidence,
    two-cell localization, and snap-on/off iPad proof.
  - residual risk: C110 proves whole-surface `videoState` invalidation is not
    the remaining boundary owner, but snap-on CPU p95 is still `91.0`. The next
    owner is C111 snap-on CPU root-cause isolation across localized overlay body
    fan-out, visible density, snap diagnostics, and tick-budget pressure.

- `C111 playback overlay publish reducer`
  - 완료: ordinary playback subtitle-boundary active-highlight updates no longer
    publish `playbackVisualActiveSubtitleID` through the root editor model.
    The active subtitle ID is kept on the localized visual transaction bus, and
    subtitle, playhead, and video overlay subscribers were moved into narrower
    wrapper views.
  - 완료: analyzer/runner gates now require C111 root publish suppression
    evidence, localized playback bus counts, snap state, boundary-near snap tick
    budget, and snap-on/off proof.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=21`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.00429166539106518`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `81.8`.
    - snap-off: `app_version=01.00.24`, `app_build=80`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_playback_position_publish_count_max=22`,
      `c109_boundary_tick_skip_burst_max=37`,
      `c110_boundary_localized_visual_transaction_nearby_ratio=1.0`,
      `c110_boundary_localized_cell_update_count_max=2`,
      `c110_boundary_whole_surface_video_state_invalidation_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_root_active_subtitle_publish_suppressed_count_max=1`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c111_boundary_snap_tick_budget_ms_max=0.006416667019948363`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `79.1`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized overlay wrapper views,
    Agent 2 수정채택 for analyzer/runner gates plus C111 Swift fields, Agent 3
    채택 for read-only commercial-NLE invariant audit. Jammini handoff
    `20260629-c111-qa-skepticism.md` is 수정채택: snap-on/off device proof and
    false-confidence checks were required before closeout.
  - residual risk: CPU p95 improved into the high `70-80` range but boundary
    tick-skip max is still `37`. The next owner is C112 remaining boundary
    tick-skip / CPU owner selection across overlay body fan-out, visible density,
    and diagnostics still correlated with boundary crossings.

- `C112 boundary tick-skip owner selection`
  - 완료: localized active-subtitle boundary payload now reuses the current
    `FrameClockSegmentProjection` segment instead of resolving the subtitle again
    on the playback boundary path.
  - 완료: `TimelinePlaybackRenderClockPublishPolicy` exposes C112 scheduler
    evidence that distinguishes expected pixel-threshold display tick coalescing
    from unexpected boundary pressure.
  - 완료: analyzer and device runners require C112 scheduler evidence, owner
    selection ratio, overlay fanout, and tick-skip burst gates for dense
    `nle_playback`; analyzer session windows now stop at
    `beta_device_test_completed` to avoid post-proof log contamination.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
      with `basic_features`, `editor_workflow`, and dense snap-on
      `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=17`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'on': 75}`, CPU p95 `80.6`.
    - snap-off: `app_version=01.00.25`, `app_build=81`, failures `[]`,
      `display_fps_max=120.0`, `source_fps_max=30.0`, `observer_fps_max=30.0`,
      `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`,
      `render_packet_sample_count=16`, `swiftui_publish_event_count=0`,
      `c108_boundary_transaction_count=70`,
      `c109_boundary_tick_skip_burst_max=35`,
      `c111_boundary_root_active_subtitle_publish_count_max=0`,
      `c111_boundary_visual_transaction_bus_publish_count_max=1`,
      `c112_boundary_owner_selection_nearby_ratio=1.0`,
      `c112_display_tick_skip_unexpected_count=0`,
      `c112_boundary_overlay_fanout_nearby_max=1`,
      `c112_boundary_visible_density_nearby_max=96`,
      `magnet_snapping_state_counts={'off': 75}`, CPU p95 `78.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for localized projection reuse,
    Agent 2 수정채택 for analyzer/runner gates after replacing fake public
    fields with Swift-emitted scheduler evidence, Agent 3 채택 for read-only NLE
    invariant audit. Jammini handoff
    `review_taption_c112_boundary_tick_skip_20260629.md` is 수정채택: proof had
    to reject false confidence and preserve snap-on/off separation.
  - residual risk: C112 proves remaining boundary tick-skip is expected
    pixel-threshold coalescing and overlay fanout max is `1`; the next owner is
    C113 visible-density / static primitive pressure around visible density max
    `96`, not display cadence reduction.

- `C113 visible-density primitive-pressure owner selection`
  - 완료: timeline render packets now expose compact C113 primitive-pressure
    fields for visible density, static render canvas count, interactive segment
    view count, chrome overlay count, localized playback primitive count,
    dynamic overlay count, retained geometry state, pressure score, violation
    count, and owner candidate.
  - 완료: analyzer and changed-feature/NLE matrix runners now fail closed when
    C113 evidence is missing from dense `nle_playback`.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 16, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `77.3`.
    - snap-off: `app_version=01.00.26`, `app_build=82`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C113 boundary primitive-pressure ratio `1.0`, owner candidates
      `{'dense_subtitle_track_primitives': 15, 'dynamic_primitive_pressure': 1}`,
      visible density max `96`, static primitive max `288`, dynamic primitive
      max `5`, pressure score max `3.05`, violation sum `0`, CPU p95 `80.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 채택 for Swift packet diagnostics, Agent 2
    채택 for analyzer/runner gates, Agent 3 수정채택 for owner-candidate
    precedence and ruler/static proof risks. Jammini handoff
    `review_taption_c113_visible_density_20260629.md` is 수정채택: static
    primitive pressure proof is accepted, while ruler/grid duration proof remains
    a follow-up if C114 does not reduce CPU enough.
  - residual risk: C113 proves retained geometry and dynamic overlay fanout are
    not the next primary owner; dense subtitle track primitives remain the next
    reducer target.

- `C114 dense subtitle track primitive reducer`
  - 완료: dense playback에서 subtitle body/chrome per-block primitives를
    interaction-critical segment로 제한하는 reducer를 추가했다. Active,
    selected, editing, overlap, boundary-adjusted, long-press, selection/drag,
    merge-preview 상태는 reducer 밖으로 빠지지 않게 보존한다.
  - 완료: render packet에 C114 active state, visible count, baseline/reduced
    static primitive count, skipped interactive/chrome primitive count, pressure
    reduction, reduced static pressure score, owner candidate, violation count를
    기록한다.
  - 완료: analyzer와 changed-feature/NLE runner가 C114 evidence를 fail-closed로
    요구하고, 120Hz display에서 source-FPS visual publish로 의도적으로 발생한
    tick-skip은 C112 expected-skip proof가 있을 때만 threshold failure에서
    제외한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`.
  - 핵심 fields:
    - snap-on: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
    - snap-off: `app_version=01.00.27`, `app_build=83`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`,
      C114 boundary primitive-reducer ratio `1.0`, interactive/chrome reduction
      max `95/95`, reduced static primitive max `98`, pressure reduction max
      `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU
      p95 `48.5`.
  - iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
  - subagent/Jammini 판정: Agent 1 수정채택 for Swift reducer and C114 packet
    fields, Agent 2 수정채택 for analyzer/runner gates, Agent 3 수정채택 for
    owner-candidate skepticism and paid-first audit boundaries. Jammini handoffs
    `review_taption_c114_primitive_reducer_20260629.md` and
    `review_taption_c114_render_path_20260629.md` are 수정채택: full chrome for
    interaction-critical states and false-confidence proof gaps were reflected,
    while wider ruler/grid static proof remains follow-up only if fresh C114
    proof reopens CPU.
  - residual risk: C114 reduced static primitive pressure from C113 max `288` to
    `98` and CPU p95 to `48.5`. Further CPU work must start from fresh proof
    instead of guessing the next owner.

- `C105b text-visible playback probe and C114 input-hit-test preservation`
  - 완료: Debug/Beta device runner에 `TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE` fixture를
    추가하고, dedicated `run_nle_text_visible_playback_probe.sh`로 C105 text
    measurement count가 실제로 nonzero인 playback proof를 만들었다.
  - 완료: dense C114 reducer가 시각적으로 줄인 subtitle body도 tap/select/edit
    hit-test만은 유지하도록 cheap transparent recognizer layer를 추가했다.
  - 완료: analyzer가 C105 text measurement min gates와 C114 input hit-test
    preservation fields를 fail-closed로 검증한다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`
      passed.
  - 핵심 fields:
    - C114 hit-test preservation: `app_version=01.00.28`, `app_build=84`,
      failures `[]`, display/source/observer `120/30/30`, frame drops `0`,
      playback cache rebuilds `0`, render packet samples `16`, CPU p95 `55.2`,
      hit-test-only primitive max `95`, input hit-test primitive max `96`,
      preservation violation sum `0`.
    - C105b text-visible: `app_version=01.00.28`, `app_build=84`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, render packet
      samples `17`, static text block max `48`, line max `48`, character max
      `1911`, CPU p95 `99.2`, playback cache rebuild events `2`, cache rebuild
      events `8`.
  - local proof:
    `git diff --check`, focused script unittests, `Scripts/validate_version.sh`,
    focused simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Agent 1 채택 for no fresh owner from standard C114
    proof, Agent 2 채택 for text-visible fixture trigger, Agent 3 수정채택 for
    hit-test preservation risk. Jammini handoff
    `review_taption_c114_render_path_20260629.md` is 수정채택: full chrome for
    interaction-critical states was already covered, and the body tap loss risk
    was closed with hit-test-only proof.
  - residual risk: text-visible playback is intentionally heavier than the
    collapsed dense viewport. Its nonzero C105 counts and cache rebuild events
    make C105b visible text measurement/cache behavior the next evidence-backed
    NLE owner.

- `C115 visible-text display-line cache and high-zoom retained prewarm`
  - 완료: visible static subtitle timeline text의 display-line 계산을 retained
    cache로 분리하고, render packet에 compact C115 evidence
    `is_c115_text_measurement_cache_active`,
    `c115_text_measurement_cache_hit_count`,
    `c115_text_measurement_cache_miss_count`를 추가했다.
  - 완료: high-zoom text-visible playback에서 재생 시작 직후 static surface가
    normal window에서 retained playback window로 바뀌며 생기던 playback rebuild
    1건을 막기 위해 retained playback window prewarm 정책을 추가했다.
  - 완료: changed-feature runner가 `TimelineSubtitleSegmentVisuals.swift`를
    playback/NLE owner로 라우팅하도록 보강했다.
  - connected-iPad proof:
    - changed-feature:
      `ios/Reports/BetaDeviceTest/c115-visible-text-cache-prewarm-pass-20260629T011957Z/`
      with `basic_features` and dense snap-on `nle_playback` passed.
    - text-visible snap-on:
      `ios/Reports/BetaDeviceTest/c115-text-visible-prewarm-snap-on-pass-20260629T012112Z/`
      passed.
    - dense snap-off:
      `ios/Reports/BetaDeviceTest/c115-dense-nle-snap-off-pass-20260629T012226Z/`
      passed.
  - 핵심 fields:
    - text-visible snap-on: `app_version=01.00.29`, `app_build=85`, failures
      `[]`, display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, visible subtitle render node max
      `96`, C115 playback cache hit max `48`, miss max `0`, CPU p95 `98.1`.
    - dense snap-off: `app_version=01.00.29`, `app_build=85`, failures `[]`,
      display/source/observer `120/30/30`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, C114 input-hit preservation
      violation sum `0`, CPU p95 `54.7`.
    - playhead/widget guard fields remained clean: handle-line desync max
      `0.0`, grip-line desync max `0.0`, handle rail violations `0`, idle grip
      detach `0`, time/subtitle widget min-width violations `0/0`.
  - local proof:
    `git diff --check`, script unittests, `Scripts/validate_version.sh`, focused
    simulator XCTest, and generic iOS build passed.
  - subagent/Jammini 판정: Peirce 채택 for Swift cache/prewarm review, Halley
    채택 for analyzer/runner gates, Planck 수정채택 for retained/raster static
    text layer as the next commercial-grade CPU owner. Jammini C115 physical
    handoff는 수신되지 않아 보류.
  - residual risk: C115 closes visible-text cache evidence and playback rebuild
    churn, but text-visible CPU p95 remains `98.1`; the next CPU reducer should
    be retained/raster static subtitle text layer work, not another guessed
    diagnostics or AV path change.

- `STT medium force-delete and immediate progress visibility`
  - 완료: unavailable/half-installed `medium_multilingual` model cleanup이
    force-delete path를 타도록 하고, Auto Caption Start tap 직후 popup을 닫은 뒤
    bottom-menu `progress.stt_recognition` progress bar가 render turn 안에 보이도록
    연결했다.
  - commit: `d59beb02 Fix STT medium deletion and progress visibility`
  - proof:
    `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  - 핵심 fields: `progress_fraction=0.12`, `progress_visible=true`,
    `tap_to_progress_elapsed_sec=0.0280945`, Core ML accelerated compute policy,
    `whisper_parallel_worker_count=4`.

- `Action queue consolidation and paid-first direction reset`
  - 완료: 남은 NLE/Whisper/STT/real-device/release/post-release 작업을
    `docs/planning_queue/ACTION_ITEMS.md` 하나로 그룹화했다. 기존
    `docs/nle_engine/optimize.md`와 `docs/speech_stt/Whisper_STT.md`는 live queue
    역할을 제거하고 reference/archive context로 고정했다.
  - 완료: public v1 방향을 paid-upfront/no-ads로 정리하고, Auto Caption /
    Recognition을 paid v1 included value로 명시했다. AdMob/Remove Ads 중심
    monetization은 public first-release 방향에서 제외하고 Debug/Beta legacy
    regression context로만 남겼다.
  - owner docs:
    - `docs/planning_queue/ACTION_ITEMS.md`
    - `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`
    - `docs/planning_queue/development_plan.md`
    - `AGENTS.md`
    - `docs/README.md`
    - `docs/workflow_operations/AGENT_HARNESS.md`
    - `docs/agent_communication/cooperation.md`
    - `docs/nle_engine/README.md`
    - `docs/speech_stt/README.md`

- `Restore playhead/time widget intrinsic behavior`
  - 완료: `TimelinePlayheadView.swift`에서 시간/프레임 위젯과 자막 프리뷰
    위젯을 측정 전 fixed width로 잠그지 않도록 복원했다. Time/frame은 각 줄
    `lineLimit(1)` + intrinsic width를 유지하고, 자막 프리뷰는 단일행 텍스트는
    줄바꿈 없이, 명시적 2줄 텍스트는 2줄 wrapping으로 표시한다.
  - 완료: placement 최소폭을 time `92pt`, subtitle preview `220pt`로 올리고,
    재생 중 subtitle preview width 측정 회복을 허용했다. 위젯 적용폭은 viewport
    내부로 clamp하되 tiny bootstrap self-lock을 허용하지 않는다.
  - 완료: analyzer가 measured/applied width, min-width violation,
    `playhead_handle_line_desync_px`를 요약하고 위반 시 실패하도록 확장했다.
  - Jammini handoff 판정: 수정채택. 한 줄 `fixedSize`, 단일 placement
    transaction, handle/line desync proof gap 지적을 반영했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
    - `docs/project_reference/term_mapping.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-text -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-text build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2/`
      with `basic_features` and `nle_playback` passed.
    - connected-iPad `editor_workflow` proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2-editor_workflow/`
      with `assertion_count=11`, `assertion_failure_count=0`, snapshots `3`.
  - 핵심 device fields:
    - `playhead_time_widget_applied_width_min=92.0`
    - `playhead_time_widget_measured_width_max=100.5`
    - `playhead_time_widget_min_width_violation_count=0`
    - `subtitle_preview_widget_applied_width_min=220.0`
    - `subtitle_preview_widget_measured_width_max=227.5`
    - `subtitle_preview_widget_min_width_violation_count=0`
    - `playhead_handle_line_desync_px_max=0.0`
    - display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback
      cache rebuilds `0`, render packet samples `16`.
  - note: focused Xcode test/build still emit existing GoogleMobileAds umbrella
    header warnings. They are unchanged by this UI restoration batch.

- `Playhead widget intrinsic-width hardening`
  - 완료: 기존 UI 복원 proof에서 time/frame 위젯 measured max
    `100.5` 대비 applied min `92.0`이 남아 있던 것을 확인하고, left
    time/frame widget minimum width를 `108pt`로 상향했다.
  - 완료: analyzer가 viewport 안에 measured width가 들어갈 수 있는데 applied
    width가 더 작으면 실패하도록
    `playhead_time_widget_applied_below_measured_count`와
    `subtitle_preview_widget_applied_below_measured_count`를 추가했다.
  - 완료: `lesson_n_learned.md`에 playhead UI acceptance를
    intrinsic width, viewport clamp, raw placement transaction 로그까지 한
    묶음으로 보도록 보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `ios/Scripts/run_changed_feature_device_validation.py`
    - `ios/Scripts/run_nle_validation_matrix.sh`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget-width-108 -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-widget-width-108-v2 build -quiet`
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-widget-width-108-final-20260629T015103Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.30 (86)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=108.0`,
      `playhead_time_widget_measured_width_max=100.5`,
      `playhead_time_widget_applied_below_measured_count=0`.
    - `subtitle_preview_widget_applied_width_min=220.0`,
      `subtitle_preview_widget_measured_width_max=227.5`,
      `subtitle_preview_widget_applied_below_measured_count=0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`, CPU p95 `55.3`.

- `Playhead handle detachment raw placement diagnostics`
  - 완료: 플레이헤드 세로선, 핸들, 빨간 slice grip, 시간/프레임 위젯, 자막
    프리뷰 위젯을 하나의 placement transaction으로 검증하도록 raw 좌표
    diagnostics를 추가했다.
  - 완료: `playhead_line_x`, `playhead_handle_center_x/y`,
    `playhead_grip_center_x/y`, `playhead_grip_resting_center_y`,
    `playhead_drag_intent`, `playhead_grip_line_desync_px`,
    `playhead_handle_y_out_of_rail`, `playhead_grip_detached_while_idle`를
    `playhead_time_widget_placement_sample`에 포함했다.
  - 완료: analyzer가 raw X 좌표만 있어도 handle/grip line desync를 계산하고,
    handle Y rail 이탈 또는 idle grip 분리 시 실패하도록 확장했다.
  - 완료: `lesson_n_learned.md`에 한 줄은 줄바꿈 없이 전체 텍스트,
    명시적 두 줄은 wrapping, 그리고 raw 좌표 없는 핸들 비행 proof 금지
    규칙을 유지/보강했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/test_analyze_device_timeline_log.py`
    - `docs/planning_queue/lesson_n_learned.md`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-placement -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-playhead-placement build -quiet`
    - connected-iPad install/launch:
      `ios/Reports/Logs/device-build.log`,
      `ios/Reports/Logs/device-install.log`, and
      `ios/Reports/Logs/device-launch.log`.
    - connected-iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/playhead-placement-raw-proof-20260629T0830Z/`
      with `basic_features` and `nle_playback` passed.
  - 핵심 device fields:
    - app version/build `01.00.26 (82)`, failures `[]`, display/source/observer
      `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
      packet samples `17`, SwiftUI publish events `0`.
    - `playhead_time_widget_placement_sample_count=68`,
      `playhead_time_widget_applied_width_min=92.0`,
      `subtitle_preview_widget_applied_width_min=220.0`,
      min-width violation counts `0`.
    - `playhead_handle_line_desync_px_max=0.0`,
      `playhead_grip_line_desync_px_max=0.0`,
      `playhead_handle_y_out_of_rail_count=0`,
      `playhead_grip_detached_while_idle_count=0`.
    - visual snapshots captured: basic `4`, NLE playback `2`.

- `Playhead time/frame widget placement guard`
  - 완료: 플레이헤드 왼쪽의 frame/time popup이 줌/viewport 측정 레이스 중
    오른쪽으로 날아가지 않도록 `PlayheadUnifiedOverlayPlacementPolicy`를 추가해
    widget width와 origin을 viewport 안으로 clamp했다.
  - 완료: UI 깨짐 재발을 잡기 위해 narrow viewport, oversized measurement,
    left-of-playhead placement focused tests를 추가했고, 용어 사전에
    `타임위젯 / 프레임/시간 팝업` owner mapping을 추가했다.
  - owner files:
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
    - `docs/project_reference/term_mapping.md`
  - Jammini handoff 판정: 수정채택. dynamic bounds clamp와 false-confidence
    gate 제안은 채택했고, 최종 owner는 `TimelinePlayheadView.swift` /
    `PlayheadUnifiedOverlayPlacementPolicy`로 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`
    - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-playhead-widget -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-action-consolidation build -quiet`
  - note: focused test/build still emit existing GoogleMobileAds umbrella header
    warnings. Public no-ads release cleanup remains in `ACTION_ITEMS.md`.

- `Whisper C11 full-replacement drag guard`
  - 완료: `applySpeechAutoCaptionSegments(_:sourceLabel:)` full-replacement STT
    path가 active timeline drag 중 `subtitles`를 즉시 덮지 않도록
    latest-only defer guard를 추가했다. Drag finish는 방금 확정된 사용자 edit을
    보호하고, drag cancel은 latest replacement를 적용한다.
  - source of truth:
    `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`
  - 검증:
    - focused simulator tests:
      `speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive`,
      `finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit`,
      `cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

- `Exit red-box visual cleanup`
  - 완료: compact overflow Exit button의 destructive role source를 제거하고,
    shared bottom-menu presentation에 neutral exit chrome policy를 명시했다.
    종료 동작 자체는 바꾸지 않고, Debug/Beta device proof에는 최소 assertion만
    추가했다.
  - owner files:
    - `ios/Taption/UX/Release/BottomMenuPresentation.swift`
    - `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `ios/Taption/test/BetaDeviceTestRunner.swift`
    - `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`
    - `ios/Scripts/run_changed_feature_device_validation.py`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && python3 Scripts/run_changed_feature_device_validation.py --repo-root .. --run-id current-exit-red-box-dry-run --dry-run`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/FocusedTestDerivedData-exit-red-box -parallel-testing-enabled NO -only-testing:TaptionTests/BottomMenuPresentationTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-exit-red-box-device-v2/changed-feature-device-validation-manifest.json`
      with selected plans `basic_features`, `device_regression`, `unmapped_files=[]`,
      `status=passed`.
  - 핵심 assertion:
    `exit_red_box_visual_cleanup`, `exit_chrome_policy=neutral`,
    `exit_uses_destructive_role=false`, `red_box_present=false`,
    `preserves_exit_action=true`.
  - note: current connected iPad proof covers the first-release iPad surface plus
    shared role policy. If a future iPhone compact visual issue is reported,
    run an iPhone/compact visual proof as a separate surface.

- `Recognition menu naming: Auto Caption / 자동자막`
  - 완료: user-facing automatic-caption menu naming을 English `Auto Caption`,
    Korean `자동자막`으로 정리했고, internal `WhisperRecognition*` type/file/log
    vocabulary는 안정성을 위해 유지했다.
  - proof:
    - `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`
    - `ios/Taption/Resources/ko.lproj/Localizable.strings`
    - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
    - `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
    - `docs/project_reference/COMPATIBLE_DEVICES.md`
  - 검증:
    - `rg -n "자막인식" ios/Taption ios/TaptionTests ios/TaptionUITests` -> no matches
    - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AppUIStringsTests/projectBrowserAndSTTStringsStayActionable -only-testing:TaptionTests/AppUIStringsTests/voiceSpeechStringsStayEnglishAndActionable -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - connected iPad changed-feature proof:
      `ios/Reports/BetaDeviceTest/current-auto-caption-naming-device/changed-feature-device-validation-manifest.json`
      with selected plan `device_regression`, `unmapped_files=[]`, `status=passed`.

- `Auto Caption progressive one-line generation proof`
  - 완료: connected iPad progressive proof에서 Auto Caption 진행 바가 보이고,
    생성 자막이 한 줄로 유지되며, 여러 progressive draft snapshot이 최종 완료 전
    기록되는 것을 확인했다.
  - proof:
    `ios/Reports/WhisperProgressiveProof/current-auto-caption-vad-touch-progressive/whisper-progressive-proof-current-auto-caption-vad-touch-progressive.jsonl`
  - 핵심 필드: `status=ok`, `progress_visible=true`,
    `first_visible_draft_latency_sec=29.93`, `one_line_violation_count=0`,
    `snapshot_count=4`, `progressive_update_count=3`.

- `Subtitle [x] blank-state regeneration proof`
  - 완료: video+SRT pair가 로드된 STT menu proof에서 subtitle `[x]` 경로로
    자막을 닫아 blank subtitle state를 만든 뒤 Auto Caption/STT 흐름을 진행하는
    전제를 검증했다.
  - 테스트 규칙: `docs/quality_validation/test_case.md`에도 video+SRT로 시작한
    STT/Auto Caption 검증은 먼저 subtitle editor `[x]`로 `No subtitles loaded.`
    상태와 video-preserved state를 확인한 뒤 Auto Caption Start를 누르도록
    명시했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_pair_subtitles_closed_before_generation`,
    `close_required=true`, `used_paired_subtitle=true`,
    `subtitle_count_before_close=4`, `subtitle_count_after_close=0`,
    `video_still_loaded=true`, `blank_state_status=blank_state_ready`.

- `Subtitle/video close controls for regeneration workflow`
  - 완료: subtitle editor `[x]`는 STT/Auto Caption 재생성을 위한 blank subtitle
    state를 만들고, video player `[x]`는 현재 video/player/waveform만 닫으면서
    subtitle rows와 selected subtitle/SRT state를 보존하는 경로를 검증했다.
  - STT 테스트 규칙: 영상+자막 세트로 시작한 STT/Auto Caption 검증은 반드시
    subtitle editor `[x]`로 자막을 먼저 닫아 `No subtitles loaded.` / video
    preserved 상태를 확인한 뒤 처음부터 새 Auto Caption 생성을 시작한다.
    video `[x]`는 새 영상 로드 경로 검증에만 사용하고, STT blank-state 전처리로
    사용하지 않는다.
  - proof:
    - subtitle `[x]`:
      `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
    - video `[x]` connected iPad manifest:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device/changed-feature-device-validation-manifest.json`
    - video `[x]` basic proof:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/beta-device-test-basic_features.jsonl`
    - video `[x]` app log:
      `ios/Reports/BetaDeviceTest/current-video-close-proof-device-basic_features/automation-latest.jsonl`
  - 핵심 fields: `assertion=video_closed`, `source=beta_device_video_x_close`,
    `selected_video_cleared=true`, `player_cleared=true`,
    `video_state_empty=true`, `waveform_cleared=true`,
    `subtitle_count_before=24`, `subtitle_count_after=24`,
    `subtitles_preserved=true`, `selected_subtitle_preserved=true`,
    `is_video_loaded_after=false`, `waveform_load_state_after=idle`,
    `waveform_cache_empty=true`.

- `Use STT2 fixed candidate menu proof`
  - 완료: `Use STT2` on/off control이 fixed candidate metadata를 노출하고,
    current runtime이 `single_whisperkit_progressive` / STT2 `not_run`으로
    솔직하게 기록되는 것을 connected iPad `stt_menu_actions`에서 검증했다.
  - proof:
    `ios/Reports/BetaDeviceTest/current-stt2-toggle-device-stt_menu_actions/beta-device-test-stt_menu_actions.jsonl`
  - 핵심 assertion: `stt_menu_use_stt2_toggle_on`,
    `compact_ensemble_status=STT1 off · STT2 on · VAD on`,
    `stt2_candidate_source_model_id=openai/whisper-large-v3-turbo`,
    `stt2_candidate_model_id=large_multilingual`,
    `stt2_candidate_source_license=mit`, `stt2_runtime_status=not_run`,
    `stt_menu_use_stt2_toggle_off`.

- `change-scoped connected iPad auto verification runner`
  - 완료: 변경 파일 기준으로 관련 real-device validation plan을 선택하고,
    connected iPad에서 해당 plan들을 실행하는 changed-feature runner proof를
    확보했다.
  - dry-run proof:
    `ios/Reports/BetaDeviceTest/current-auto-caption-vad-touch-dry-run/changed-feature-device-validation-manifest.json`
  - connected iPad proof:
    `ios/Reports/BetaDeviceTest/current-stt2-blank-state-device/changed-feature-device-validation-manifest.json`
  - 핵심 필드: selected plans `basic_features`, `editor_workflow`,
    `speech_recognition`, `stt_menu_actions`, `nle_playback`,
    `device_regression`; all `status=passed`; `unmapped_files=[]`.

- `v01.00.19 TestFlight release closeout`
  - 완료: 앱 버전을 `01.00.19`, 빌드 번호를 `75`로 올리고
    `docs/release_notes/RELEASE_v01.00.19.md`를 추가했다.
  - 완료: Release archive/export/upload가 성공했고 App Store Connect에서
    `VALID` / `INTERNAL_ONLY`로 확인했다.
  - proof:
    - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
    - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
  - 검증:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`

- `docs action queue consolidation`
  - 완료: `docs/planning_queue/ACTION_ITEMS.md`에서 완료된 NLE/Whisper/STT/AV1
    proof 항목을 제거하고, live queue에는 release blocker, NLE remaining
    guard, subtitle-video audio export, real-device automatic validation proof,
    Recognition release work, post-release roadmap만 남겼다.
  - 완료: NLE/Whisper 설계 문서는 reference로 유지하고, 실행 항목의 source
    of truth는 `docs/planning_queue/ACTION_ITEMS.md`로 고정했다.
  - 완료: `docs/README.md`, `docs/project_reference/PROJECT_STRUCTURE.md`,
    `docs/quality_validation/VALIDATION.md`, `docs/quality_validation/test_case.md`,
    `docs/real_device_testing/README.md`에 실기기 검증 문서 라우팅을 반영했다.
  - 완료: 루트 `implementation_plan.md`, 루트 `ORIGINAL_REQUEST.md`,
    `ios/ORIGINAL_REQUEST.md`를
    `docs/archive_legacy/root_docs_20260628/` 아래로 보존 이동하고,
    active docs/scripts는 `docs/nle_engine/optimize.md`와
    `docs/planning_queue/ACTION_ITEMS.md`를 보도록 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_av1_current_path.py`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`

- `Debug/Beta real-device validation harness`
  - 완료: `ios/Scripts/run_real_device_validation.sh`를 추가하고, 기존
    `run_beta_device_test.sh`에 video+same-basename SRT staging을 연결했다.
  - 완료: `real_device_basic_validation` / `real_device_full_validation` 플랜을
    `ios/Taption/test/BetaDeviceTestRunner.swift`에 추가했다.
  - 완료: UI state log, assertion log, visual snapshot copy-back, post-test
    termination flow를 Debug/Beta 경로에 연결했다.
  - 완료: Release generic iOS build가 통과하여 release compile surface를 깨지
    않는 것을 확인했다.
  - 남은 증거: 실제 iPad run은 기기 잠금 때문에 실행되지 못했으며, 잠금 해제
    후 `ACTION_ITEMS.md`의 `real-device automatic validation proof`로 닫는다.

- `NLE / AV1 / software codec proof archive`
  - 완료: C71-C88 계열 NLE runtime, visual ROI, diagnostics final-gate, AV1 route,
    AV1 cancellation cleanup, 90s soak, codec route table, validation matrix,
    binary-size observation, owner decision, and software-codec release gate
    proof를 완료 증거로 보존했다.
  - 대표 proof:
    - `docs/nle_engine/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
    - `docs/nle_engine/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
    - `docs/archive_legacy/nle_checkpoints_20260628/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
    - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
    - `docs/validation_evidence/software_codec_release_gate.json`

- `Whisper/STT C09 proof archive`
  - 완료: post-v1 correction contract, progressive real-device proof, STT menu
    model management proof, generated subtitle fluorescent-cyan style proof를 완료
    증거로 보존했다.
  - 대표 proof:
    - `docs/archive_legacy/whisper_checkpoints_20260628/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
    - `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/whisper-progressive-proof-20260627T-final-whisper-progressive.jsonl`
    - `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`

## 2026-06-29

- `C116 retained static subtitle text raster layer`
  - 완료: non-editing static subtitle timeline text를 retained raster tile cache로
    이동하고, editing/drag/long-press/merge/selection 예외와 hit-test shell은
    기존 SwiftUI 경로로 보존했다.
  - 완료: C116 compact automation fields를 추가했다:
    `is_c116_retained_static_text_layer_active`,
    `c116_retained_static_text_layer_primitive_count`,
    `c116_swiftui_static_text_body_count`,
    `c116_static_text_raster_layer_cache_hit_count`,
    `c116_static_text_raster_layer_cache_miss_count`,
    `c116_static_text_raster_layer_rebuild_count`,
    `c116_static_text_raster_layer_fallback_render_count`,
    `c116_static_text_raster_layer_stability_key`.
  - 완료: subtitle preview widget bootstrap/minimum width를 `240pt`로 올려
    measured max `227.5pt` 한 줄 텍스트가 초기 샘플에서도 잘리지 않게 했다.
  - 완료: analyzer가 C116 evidence와 compact playhead-widget diagnostics를
    구분해 검증하도록 확장했다. playhead_widget은 C108에서 0개면 실패하되,
    coalesced diagnostics를 고려해 correlation ratio failure에서는 제외한다.
  - owner files:
    - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    - `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlock.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
    - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`
    - `ios/Scripts/run_nle_text_visible_playback_probe.sh`
  - 검증:
    - `git diff --check`
    - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    - `cd ios && Scripts/validate_version.sh`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected-iPad proof:
    - install/launch: `ios/Reports/Logs/c116-device-install-launch.log`
    - changed-feature final:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`
      with `basic_features` and `nle_playback` passed.
    - text-visible C116 snap-on:
      `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`
  - 핵심 device fields:
    - app version/build `01.00.31 (87)`, failures `[]`,
      display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
      rebuilds `0`, render packet samples `16`, SwiftUI publish events `0`.
    - C116 raster: playback cache hit max `48`, miss max `0`, rebuild max `0`,
      fallback max `0`, stability-key changes `0`, retained static text primitive
      max `48`, SwiftUI static text body max `0`.
    - widget guard: time widget applied-below-measured `0`, subtitle preview
      applied min `240.0`, measured max `227.5`, applied-below-measured `0`.
    - CPU p95 `93.5`; remaining text-visible CPU is no longer explained by
      static text raster misses or SwiftUI static text bodies.
