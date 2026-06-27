# ACTION_ITEMS.md

## 운영 규칙

- 이 파일은 현재 해야 할 live queue만 유지한다.
- 완료된 작업과 proof 요약은 `complete_action_item.md`로 옮긴다.
- 기각된 실험과 잘못된 검증법은 `waste_action_item.md`로 옮긴다.
- NLE 설계/증거 컨텍스트는 `docs/nle_engine/optimize.md`에 두고, 실행 항목만 이 파일에 둔다.
- Whisper/STT 설계/증거 컨텍스트는 `docs/speech_stt/Whisper_STT.md`에 두고, 실행 항목만 이 파일에 둔다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.
- 완전 NLE 전환 실행은 `docs/nle_engine/NLE_GOAL_PROTOCOL.md`와
  `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`를 따른다.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest release checkpoint: `01.00.19 (75)`
- latest TestFlight result: build `75`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `7919fed2-fa94-433b-8ee8-44d4b6384376`
- latest release tag: `v01.00.19`
- release baseline UI/UX contract: `v01.00.15`
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라
  AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다.
- completed NLE/Whisper/STT/AV1 proof summary is archived in
  `docs/planning_queue/complete_action_item.md`.

## P0. Release Ship Blockers

### `release monetization / paid-first policy decision`

- Decide whether the first public release is paid-upfront/no-ads or free/ad-supported.
- Current docs still contain both older ad-supported roadmap language and newer
  paid-first Recognition release direction.
- After owner decision:
  - align `ProductManager`, `MonetizationManager`, Help, App Store copy, privacy copy, and screenshots.
  - remove or hide any release-surface conflict between ads, paid app, Remove Ads, and Recognition value claims.
  - prove free/paid/internal surfaces with focused logs or screenshots.

### `App Store closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, and review notes.
- Keep input/output support claims code-backed.
- Re-check open-source notices for WebRTC/libfvad and any speech/codec dependency used by the release candidate.
- Next release requires build number bump and `cd ios && Scripts/validate_version.sh`.

### `real-device automatic validation proof`

- Latest clean proof:
  - `2026-06-28` silence-segment UI validation reran connected iPad `basic`
    then `full` on `01.00.19 (75)` after adding full assertions and minimal
    UI trace fields for normal silence `+`, subtitle-editor silence row `Add`,
    subtitle-editor silence row `Del`, and subtitle-editor text input.
  - Basic clean run:
    `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/`
    (`assertion_count=15`, `assertion_failure_count=0`, `completed_status=ok`).
  - Full clean run:
    `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/`
    (`assertion_count=25`, `assertion_failure_count=0`, `completed_status=ok`).
  - P0 proof details are recorded in `docs/real_device_testing/debug.md`.
- Rerun command pattern for future Debug/Beta real-device validation:
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh full`
- 잼민이(서린)가 실기기 자동화 테스트 진행과 1차 검사 owner다.
- Future `full` runs should still follow a passing `basic` gate unless explicitly
  overridden for exploratory evidence.
- Required evidence:
  - proof JSONL copied from app container
  - `automation-latest.jsonl`
  - `automation-input.jsonl` when available
  - visual snapshots under `device-test-output/`
  - post-test app termination status
- Basic mode must verify video+SRT pair loading, zoom widget, touch widget drag,
  global canvas drag, playhead drag, playback frame/time changes, video info
  popup, subtitle-editor edit focus, special buttons, repeat playback, and
  layout visual probes.
- Full mode must also verify subtitle boundary resize, overwrite, diamond merge,
  split/delete, normal silence `+` -> subtitle-editor text input, subtitle-editor
  silence row `Add`, subtitle-editor silence row `Del`, precise playhead scrub,
  undo, and redo.

## P0. NLE Migration Remaining Work

### `cut-boundary candidates`

- Goal: stitched video cut boundary에 subtitle boundary resize가 정확히 snap.
- Current policy:
  - sidecar/project metadata -> `cut_exact`
  - low-resolution background pre-scan -> `cut_detected`
  - drag 중 PySceneDetect/OpenCV-style analysis 금지, 후보 binary search만 허용
- Remaining actions:
  1. visual/performance proof에서 snap jump가 보이면 drag-session candidate snapshot lock 적용.
  2. playback 중 scan CPU/GPU 경합이 보이면 playback-aware defer scheduler 적용.
- Owner focus:
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/Core/Files/*`
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/*`

### `runtime optimization / validation guard`

- Goal: NLE owner 변경이 120Hz visual cadence, AVPlayer observer-source
  decoupling, render-packet evidence, cache rebuild budget, and SwiftUI publish
  budget을 깨지 않게 유지.
- Remaining actions:
  1. playback / playhead / global canvas / subtitle segment regression이 보고되면 최신 beta-device
     `automation-latest` / `automation-input` 로그와 strict NLE analyzer 결과를 먼저 수집한다.
  2. NLE owner를 건드리는 변경은 validation matrix coverage basic features / editor workflow /
     UI visual proof / performance trace / Whisper STT / AV1 route를 유지한다.
  3. build/install/TestFlight success를 behavior proof로 말하지 않는다.

## P1. Release-Adjacent Backlog

### `subtitle video export includes source audio`

- 자막 출력 진행 중 자막영상을 만들 때 원본 비디오의 음성 트랙을 함께 포함한다.
- export path별 오디오 트랙 유지 여부, 무음/무오디오 소스 fallback, 싱크 drift,
  파일 크기/코덱 로그를 자동 테스트와 실기기 로그로 검증한다.

### `beta basic_features cut-boundary sampling truth`

- simulator `basic_features`에서 `background_cut_detection`이
  `sample_count=0` / `empty_no_detected_cuts`로 실패하는 경로를 분리한다.
- final status가 실패 assertion을 숨기지 않도록 유지하고,
  `AVAssetImageGenerator` 실패 원인/샘플 실패 카운트/환경 차이를 로그로 남긴다.
- Reference proof:
  `ios/Reports/BetaDeviceTest/20260627T134529Z-sim-video-info-strict/beta-device-test.jsonl`

### `first-release feature gating / internal-vs-release surface`

- hidden/disabled/upsell surface proof
- Help/App Store/popup wording conflict check
- Internal settings vs release surface check
- Debug/Beta-only automation, diagnostics, model-management, and test harness entries must stay out of App Store release behavior.
- Modernize TestFlight/internal-channel detection away from deprecated
  `Bundle.main.appStoreReceiptURL` without breaking sandbox/TestFlight routing.

### `edit-mode stabilization watchlist`

- Analyze latest iPad automation/input logs when owner reports regression.
- Split keyboard hide, overwrite popup, playback hitch by owner path.
- Preserve the current subtitle-editor edit focus contract unless owner changes it.

## P1. Recognition / STT Release Work

### `Recognition quality release gate`

- Prove on-device Recognition quality with Korean, English, noisy/low-volume,
  mixed silence/dialogue, medium, and long clips.
- Required evidence:
  - real iPad/iPhone logs, not simulator performance
  - subtitle count and duration distribution
  - first stable draft latency and total elapsed time
  - memory, battery, thermal, cancellation latency
  - playback/scrubbing/edit responsiveness while Recognition runs
  - user-edited draft overwrite protection

### `Recognition model lifecycle hardening`

- Keep model selection/download/delete behavior aligned with the STT menu proof.
- Add checksum, rollback, partial-download repair, disk cleanup, and storage-pressure behavior before public release.
- Help and App Store review notes must say downloaded models are local ML resources, not executable code.

### `Recognition backend alternatives benchmark`

- WhisperKit remains the current primary path.
- Alternative backend candidates can become release candidates only if they match or beat WhisperKit on quality, speed,
  memory, battery, storage, privacy, App Review risk, timestamp support, and subtitle packaging.
- Candidate families:
  - Apple SpeechAnalyzer / SpeechTranscriber
  - Apple SFSpeechRecognizer on-device
  - whisper.cpp
  - sherpa-onnx / sherpa-ncnn
  - Vosk
  - Speech Swift / Soniqo
  - Picovoice Leopard/Cheetah

## P2. Post-Release Roadmap

### `iPad portrait refinement and iPhone support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit for timeline/footer controls
- low-memory iPhone Recognition/AVPlayer peak guard
- iPhone touch-target and 2D gesture arbitration proof for timeline scroll vs boundary handles

### `high-tier STT1/STT2/VAD ensemble`

- Keep single-model Recognition as default.
- For eligible high-tier devices, benchmark optional `STT1 + STT2 + VAD` quality mode.
- Do not expose as public release UI until real-device memory/thermal/performance proof passes.

### `external AI subtitle review`

- First path: beta-only manual SRT AI review round trip.
- Future path: structured API provider mode for OpenAI/Gemini/Claude only after privacy, cost, provider-key,
  rollback, and UI review.
- Never send source media by default; subtitle text leaves device only after explicit user action and disclosure.

### `desktop-to-mobile recognition profile bridge`

- Import only schema-valid, checksum-valid, source-versioned Taption recognition profile packs.
- Use distilled static policies, not desktop LLM/LoRA runtime.

### `RNNoise audio noise reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
