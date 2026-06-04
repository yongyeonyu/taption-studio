# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 queue만** 유지한다.
- 기본값은 상단 미완료 1개만 처리하는 것이다.
- 완료 항목은 `complete_action_item.md`로 옮긴다.
- 사용자가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.
- 모든 recurring timer, self-spawned heartbeat, idle nag task를 금지하고 타이머를 가동하지 않는다.
- active 상태에서는 ACK, WORKING, DONE, BLOCKED 등 기계 규격만 짧게 출력한다.
- 새 일감 요청은 진짜 idle일 때만 최소 10분 이상의 간격으로 수행한다.

## Current Queue

2026-06-04 note: the planning items below remain live queue carry-overs. Taption rename/identity cleanup is handled in the current git history and should not be treated as an open future queue item.
2026-06-04 release-scope note: the first public release is now fixed to `iPad landscape only`. The next device roadmap after release is `iPad portrait` first, then `iPhone support`.

- waveform lane에 desktop-style speech region overlay를 추가하기 위한 `VAD research -> mobile architecture -> implementation plan`을 최우선 planning item으로 올린다
  - 목표:
    - imported video/audio의 waveform 위에 `speech` / `non-speech` 구간을 시각적으로 표시할 수 있는 VAD path를 설계한다.
    - 1차 목표는 `실시간 mic transcription`이 아니라 `이미 연 비디오/오디오 asset`에 대해 offline 또는 near-offline VAD를 돌려 waveform lane에 speech coverage overlay를 그리는 것이다.
    - 이번 item에서는 코드 구현보다 `오픈소스 후보`, `논문 근거`, `iOS packaging/runtime cost`, `우리 앱 seam`을 먼저 확정한다.
  - Dex owner:
    - source of truth를 `open-source primary sources + papers + 현재 repo seam` 기준으로 정리한다.
    - 모바일 1차 후보를 `BSD WebRTC-family VAD/libfvad`, 정확도 비교 후보를 `Silero VAD`, offline quality ceiling reference를 `pyannote.audio VAD`로 놓고 장단점을 표로 정리한다.
    - pure open-source 도입이 맞는지, 또는 우리가 `energy + zero-crossing + hangover + smoothing` 계열 heuristic fallback을 직접 구현해도 되는지 decision frame을 만든다.
    - 현재 owner seam을 `AudioWaveformExtractor` / `WaveformAsyncLoader` / `ContentViewModel` / waveform rendering surface 기준으로 좁히고, `speech region cache`를 waveform cache와 분리할지 함께 결정한다.
    - first release 범위에는 넣지 않고, release 직후 next-priority research/prototype batch로 고정한다.
  - Jammini owner:
    - 한결:
      - waveform/VAD state ownership, cache boundary, background task model, rollback point 정리
      - imported media VAD와 live microphone VAD를 같은 engine으로 묶을지 분리할지 architecture draft 작성
    - 서린:
      - false confidence 없는 acceptance criteria 작성
      - `speech false positive`, `music-only`, `crowd/noise`, `29.97 long video`, `battery/latency`, `cache staleness` 위험 checklist 작성
    - 유진:
      - waveform lane에서 speech region overlay가 현재 playhead/segment/color system과 충돌하지 않게 UX draft 작성
      - speech region을 `dim band`, `accent fill`, `outline` 중 무엇으로 보여줄지 우선안 정리
  - 참고 기준:
    - 현재 repo license baseline: `Docs/VAD_LICENSE_REVIEW.md`
    - WebRTC license / patents:
      - [WebRTC License](https://webrtc.github.io/webrtc-org/license/)
    - open-source candidates:
      - [libfvad](https://github.com/dpirch/libfvad)
      - [Silero VAD](https://github.com/snakers4/silero-vad)
      - [pyannote.audio](https://github.com/pyannote/pyannote-audio)
    - paper references:
      - [pyannote.audio: neural building blocks for speaker diarization](https://arxiv.org/abs/1911.01255)
      - [rVAD: An Unsupervised Segment-Based Robust Voice Activity Detection Method](https://arxiv.org/abs/1906.03588)
  - owner files:
    - `Taption/Core/Media/AudioWaveformExtractor.swift`
    - `Taption/Core/Media/WaveformAsyncLoader.swift`
    - `Taption/UI/Editor/ContentViewModel.swift`
    - `Taption/UI/Editor/VideoTimelinePanels.swift`
    - `Taption/UI/Editor/TimelineViewportCanvas.swift`
    - `Taption/UX/Editor/EditorInterfaceSettings.swift`
    - `Docs/VAD_LICENSE_REVIEW.md`
    - `Docs/MOBILE_RELEASE_ROADMAP.md`
  - 추천 실행 순서:
    1. `Source review`
       - open-source/license/paper 기준을 정리한다.
       - 모바일 first-pass 후보와 accuracy benchmark 후보를 나눈다.
    2. `Seam definition`
       - waveform peak cache와 별개로 speech-region cache를 어디에 둘지 결정한다.
       - import 시점 background extraction인지, open-file 완료 후 deferred analysis인지 결정한다.
    3. `UX contract`
       - waveform lane speech overlay 시각 언어와 editor toggle 기본값을 정한다.
       - long-file performance budget과 cancel/reload policy를 정한다.
    4. `Prototype plan`
       - candidate A: WebRTC-family BSD path
       - candidate B: Silero offline/ONNX benchmark path
       - candidate C: in-house heuristic fallback
       - 세 후보의 proof dataset과 acceptance metric을 정한다.
  - 지금 할 일:
    1. `Research brief`
       - 후보 3개와 논문 2개 기준으로 mobile feasibility note를 만든다.
       - license / runtime / accuracy / binary size / iOS bridging 난이도를 비교한다.
    2. `Architecture brief`
       - waveform overlay용 speech-region cache와 background extraction seam을 정한다.
       - import/open/reload/clear lifecycle에 VAD state가 어떻게 붙는지 정한다.
    3. `Prototype gate`
       - first prototype의 success criteria를 `speech region visible`, `long file no main-thread hitch`, `cache reuse`, `music-only false positive control`로 고정한다.
  - 미래 할 일:
    - waveform speech region overlay prototype
    - editor toggle for speech overlay visibility
    - VAD-assisted silence/speech boundary draft tools
    - VAD-assisted subtitle auto-segmentation draft
    - shared evaluation set for desktop/mobile parity
  - 최소 검증:
    - 이번 turn에서는 queue/planning/doc update만 한다.
    - 구현 전에는 sample media set, cache policy, cancellation policy, battery/latency ceiling을 먼저 정한다.
    - open-source 도입 시 `LICENSE` / `PATENTS` / notice 범위를 먼저 문서화한다.
  - 상태:
    - queue only
    - top priority planning item
    - implementation not started

- ProductManager / MonetizationManager / FeatureAccessResolver 분리와 first-release feature gating 구조를 먼저 확정하고, 첫 릴리즈 제외 기능을 disable한 상태에서 컴파일/검증 가능한 surface를 만든다
  - 회의록:
    - `Reports/Planning/2026-06-03-roadmap-meeting.md`
    - 특히 `Addendum B. First Release Cutline And Gating Architecture`
  - Dex owner:
    - 유료/무료 판단과 release cutline 판단을 분리하는 `ProductManager -> MonetizationManager -> FeatureAccessResolver` 구조를 문서와 코드 owner 기준으로 확정한다.
    - 한 코드베이스로 `release + internal` 두 채널을 운영하는 기본 모델을 채택하고, 별도 helper app 대신 같은 앱 내부의 admin/debug mode switch harness를 우선 설계한다.
    - `내부 빌드` 요청은 `internal admin/test harness build`를 의미하도록 운영 용어를 고정한다.
    - `PaymentManager`를 별도 transport/billing 계층으로 두고, StoreKit/restore/transaction listening이 product gating이나 UI gating으로 새어 나오지 않게 경계를 고정한다.
    - 첫 릴리즈 제외 기본안:
      - `Luma Tools`
      - speaker sticker / preset customization
      - custom font import
    - 첫 릴리즈 보류 기본안:
      - `Speech Recognition`
      - `Voice Input`
      - `Live VAD`
      - `Script mode`
      - `FCPXML Export`
      - `video + subtitles export`
    - 위 기능은 코드 삭제가 아니라 `compile 유지 + release surface hidden/disabled` 원칙으로 처리한다.
    - release gate가 없는 실험 기능, 유료 기능, device support 기능을 한 곳에서 판정하도록 seam을 만든다.
    - 첫 공개 릴리즈 device scope는 `iPad landscape only`로 고정하고, iPhone support는 release surface에서 제외한 뒤 future roadmap으로 넘긴다.
    - phase가 늘어나도 manager끼리 서로 침범하지 않게 dependency direction과 forbidden coupling 규칙을 같이 확정한다.
    - free / paid / beta-hidden 상태를 오가며 테스트할 수 있도록 `internal channel`에서만 보이는 mode switch surface를 둔다.
    - 이 surface는 `release build`에는 절대 남기지 않고, `internal build`에서만 `Settings > Internal` 추가 메뉴로 연다.
  - Jammini owner:
    - 한결:
      - `ProductManager`, `MonetizationManager`, `FeatureAccessResolver`의 책임 분리와 migration step 5개 이하 draft
      - 현재 owner chain에서 feature flag/source-of-truth 후보를 좁게 정리
    - 서린:
      - first-release cutline 기준으로 Help/App Store/popup wording에서 같이 내려야 하는 노출 surface checklist 작성
      - hidden / disabled / upsell 상태를 혼동하지 않게 QA skeptical checklist 작성
    - 유진:
      - 사용자 flow 기준으로 release-hidden 기능이 보이지 않거나 잘못 탭되지 않도록 메뉴/entry/copy 정리
      - future release에서 다시 여는 순서를 `Luma -> FCPXML or Export -> STT/VAD` 관점으로 draft
      - `PaymentManager -> MonetizationManager -> FeatureAccessResolver <- ProductManager` dependency 방향과 금지 결합 항목 정리
      - separate helper app 대신 in-app admin/debug switch가 더 나은 이유와 QA 주의점 정리
  - owner files:
    - `Taption/Core/Monetization/RemoveAdsStoreKit.swift`
    - `Taption/Core/Monetization/PremiumEntitlementBackend.swift`
    - `Taption/Core/Monetization/PremiumFeature.swift`
    - `Taption/Core/Monetization/MonetizationState.swift`
    - `Taption/Core/Utilities/DeviceResourceManager.swift`
    - `Taption/Core/Utilities/AppEnvironment.swift`
    - `Taption/Core/Utilities/DebugLaunchArguments.swift`
    - `Taption/UI/Editor/ContentViewModel.swift`
    - `Taption/UI/Editor/EditorCanvasView.swift`
    - `Taption/UI/Editor/SubtitleStylePanelView.swift`
    - `Taption/UI/Editor/Pad/PadBottomMenuBarView.swift`
    - `Taption/UI/Editor/Phone/PhoneBottomMenuBarView.swift`
    - `Taption/Core/Help/HelpContent.swift`
    - `Taption/Core/AppStore/AppStoreProductPageCopy.swift`
    - `Docs/MOBILE_RELEASE_ROADMAP.md`
  - 추천 실행 순서:
    1. `Architecture phase`
       - `ProductManager`와 release channel/cutline source-of-truth를 정한다.
       - `release`와 `internal` 두 채널을 한 코드베이스에서 운영하는 기본 정책을 고정한다.
       - `PaymentManager`, `MonetizationManager`, `FeatureAccessResolver`의 책임 경계를 고정한다.
    2. `Surface phase`
       - internal 전용 `Settings > Internal` mode switch 테스트 surface를 설계한다.
       - release-hidden / disabled / upsell 상태 정의를 UI 표면과 문구 기준으로 고정한다.
    3. `Cutline phase`
       - `Luma`, speaker customization, custom font import를 release1 hidden으로 내린다.
       - `Speech/Voice/VAD/Script`, `FCPXML`, `video + subtitles export`의 release1 기본값을 hidden 또는 disabled로 정한다.
    4. `Proof phase`
       - compile/build/test로 release surface와 internal surface가 서로 오염되지 않는지 확인한다.
       - Help/App Store/popup copy가 새 cutline과 충돌하지 않는지 확인한다.
    5. `Future reopen phase`
       - 그 다음 Luma/VLLO/STT 등 future-release feature를 같은 구조 아래에 다시 매단다.
  - 지금 할 일:
    1. `Architecture`
       - `ProductManager`, `PaymentManager`, `MonetizationManager`, `FeatureAccessResolver` 도입 owner files를 확정한다.
       - `release + internal` channel 정책과 source-of-truth를 고정한다.
       - dependency direction과 forbidden coupling 규칙을 문서/코드 양쪽에 고정한다.
    2. `Surface`
      - internal 전용 mode switch harness가 별도 helper app보다 우선이라는 운영 원칙을 문서화한다.
      - `Settings > Internal` 진입점 기본안을 고정한다.
      - 1차 항목을 `Product Surface: Release/Beta`, `Access Mode: Free/Paid`, `Reset to Channel Defaults`로 고정한다.
      - release-hidden / disabled / upsell 상태 정의를 먼저 고정한다.
    3. `Cutline`
       - 첫 릴리즈 제외 기능 목록을 문서와 owner files 기준으로 동결한다.
       - `Luma`, speaker customization, custom font import를 release1 hidden 후보로 반영한다.
       - `Speech/Voice/VAD/Script`, `FCPXML`, `video + subtitles export`의 release1 기본값을 hidden 또는 disabled로 정한다.
    4. `Proof prep`
       - release build와 internal build에서 확인할 proof checklist를 다시 정렬한다.
       - Help/App Store/popup copy sync 범위를 확정한다.
  - 잼민이 재배치:
    - 한결:
      - architecture boundary / owner-file seam / migration step만 담당
      - internal/release channel source-of-truth 후보만 정리
    - 서린:
      - hidden / disabled / upsell proof order
      - release build와 internal build의 false-confidence 방지 checklist
    - 유진:
      - `Settings > Internal` flow/copy
      - `Release/Beta`, `Free/Paid`, `Reset` 1차 정보구조
      - future reopen 순서와 support-only task split
  - 미래 할 일:
    - first public release 직후 `iPad portrait-mode batch`
    - 그 다음 `iPhone dedicated editing/export UI batch`
    - product gating 구현 후 `Luma Tools` 재오픈
    - product gating 구현 후 `FCPXML Export` 재오픈 여부 결정
    - product gating 구현 후 `Speech Recognition` / `Live VAD` / `Script mode` 재오픈 여부 결정
    - same-app internal admin/debug switch UI under `Settings > Internal`
    - 필요 시에만 별도 beta bundle id 검토
    - `PaymentManager`와 add-on entitlement 확장 시 billing transport 변경이 UI gating으로 번지지 않는지 점검
    - `iPhone support` 이후 same Apple account `iPhone + iPad` premium purchase/restore release gate
    - VLLO reverse-engineering baseline
    - right-top app-icon watermark overlay batch for `video + subtitles export`
    - watermark-free rewarded export cooldown and real-device proof
    - Apple STT + legacy fallback roadmap
    - speech filtering / post-processing evaluation
    - VAD auto-segmentation assisted subtitle drafting
    - script mode / recording / export workflow
    - magnet strength control
    - standalone Luma/VLLO injector app strategy
  - 최소 검증:
    - 첫 구현 turn에서는 `기능이 사라져야 할 곳에서 정말 안 보이는지`, `기능이 남아야 할 곳은 그대로 보이는지`를 먼저 확인한다.
    - hidden / disabled / upsell 세 상태가 Help, App Store copy, popup copy와 충돌하지 않는지 확인한다.
    - compile 유지 상태에서 generic iOS build와 관련 테스트가 통과해야 한다.
    - Luma/FCPXML/STT feature code는 삭제하지 않고 release surface만 막는다.
    - UI가 manager들을 임의로 직접 조합하지 않고 `FeatureAccessResolver`를 통해 같은 판단을 재사용하는지 확인한다.
    - internal channel에서 free / paid / hidden-beta 상태를 안전하게 전환해도 release channel 코드/상태가 오염되지 않는지 확인한다.
  - 상태:
    - queue only
    - planning confirmed in this turn
    - implementation not started in this item yet

- Luma export/inject launch path를 FCPXML 옆 메뉴로 올리고 실기기 proof까지 먼저 완료, 그 다음 premium release gate와 VLLO로 넘어가는 실행 계획 확정
  - Dex owner:
    - 현재 FCPXML export owner chain을 기준으로 `Luma` 메뉴를 같은 export surface에 추가할 실제 owner files를 확정하고, 구현 순서를 `menu wiring -> export/inject backend seam -> existing project inject flow -> project+subtitle flow -> connected iPad proof`로 고정한다.
    - `Luma`는 이미 reverse-engineering/prototype proof가 있는 만큼 먼저 제품화하고, 실제 연결 iPad에서 `existing Luma project + subtitle inject`와 `video + subtitle project export`를 각각 확인한다.
    - premium purchase/restore는 여전히 future release gate로 유지하되, Luma 메뉴 구현과 병렬 가능한 support/review/audit만 먼저 준비하고 실구매/복원은 사용자 승인과 실기기 availability가 맞을 때 진행한다.
    - VLLO는 모든 권한이 준비됐더라도 launch blocker가 아니라 post-Luma 착수 항목으로 두고, `project file discovery -> 1 video baseline -> text style probe -> multi-clip + subtitle probe` 순서로 시작한다.
  - Jammini owner:
    - 한결:
      - `FCPXML` 옆 `Luma` 메뉴 추가 시 owner file map, rollback point, existing export path와 shared seam 후보를 좁게 정리
      - premium release gate는 code/config churn 없이 evidence collection 순서와 blocker 분리표만 유지
    - 서린:
      - Luma 실기기 proof checklist를 `existing project inject`, `project + subtitle export`, `subtitle label correctness`, `position/background parity`, `stale project overwrite risk` 기준으로 정리
      - premium cross-device proof는 false confidence 없는 acceptance criteria와 fail-fast 증거 포맷만 유지
    - 유진:
      - 사용자 flow 관점에서 `Luma` 메뉴 entry, `subtitle only` vs `video + subtitle`, existing project selection, duplicate-save safety, post-export next step copy를 draft
      - VLLO는 권한이 이미 있는 상태를 전제로 최소 friction baseline flow만 정리
  - owner files:
    - `Taption/ContentView.swift`
    - `Taption/UI/Editor/EditorCanvasView.swift`
    - `Taption/UI/Editor/SharedEditorViews.swift`
    - `Taption/UI/Editor/Pad/PadBottomMenuBarView.swift`
    - `Taption/UI/Editor/Phone/PhoneBottomMenuBarView.swift`
    - `Taption/UI/Editor/ContentViewModel.swift`
    - `Taption/Core/Utilities/AppUIStrings.swift`
    - future backend seam owner to confirm before implementation:
      - `Taption/Core/Export/FinalCutProjectExport.swift`
      - `Taption/Core/Media/VideoFileMetadata.swift`
      - prototype reference only: `/Users/u_mo_c/Downloads/LumaFusionReverseEngineeringSnapshots/calibration/*`
  - 추천 실행 순서:
    1. `Luma` 메뉴/entry/feature gating owner 확정 및 wiring
    2. existing Luma project에 subtitle-only inject를 앱 flow로 연결
    3. `video + subtitle project` path를 같은 메뉴 아래 보조 액션으로 연결
    4. connected iPad에서 Luma 두 경로 실기기 proof
    5. same Apple account iPad purchase/restore release gate 실행
    6. VLLO reverse-engineering baseline 착수
  - 회의 결과 / Dex adjudication:
    - Jammini planning meeting은 release-risk 관점에서 `premium gate -> Luma menu -> Luma 실기기 proof -> VLLO`를 추천했다.
    - Dex final queue는 사용자 우선순위와 현재 prototype maturity를 반영해 `Luma menu + inject/export productization -> connected iPad Luma proof -> premium release gate -> VLLO baseline`로 확정한다.
    - 이유:
      - Luma는 이미 reverse-engineering/prototype evidence가 있어 지금 제품 surface로 올릴 수 있다.
      - premium purchase/restore는 launch gate이지만, 현재 시점에서는 구현 blocker보다 proof gate 성격이 더 강하다.
      - VLLO는 권한이 준비됐더라도 launch blocker가 아니라 Luma proof 이후로 미룬다.
    - extended roadmap meeting notes:
      - `Reports/Planning/2026-06-03-roadmap-meeting.md`
  - 지금 할 일:
    1. `Luma` 메뉴를 `FCPXML` 옆 export surface에 붙인다.
    2. existing project `subtitle-only inject`를 앱 플로우로 연결한다.
    3. `video + subtitle project` path를 같은 메뉴의 보조 액션으로 연결한다.
    4. 연결된 iPad에서 Luma 두 경로를 실기기 proof 한다.
    5. 병렬 support만 허용:
       - premium real-device gate checklist / evidence ordering
       - VLLO baseline sample discovery plan
       - real-device benchmark checklist
       - iPad portrait follow-up checklist
       - iPhone minimal product surface plan
       - watermark output policy and proof checklist
  - 미래 할 일:
    - iPad portrait-mode batch
    - iPhone dedicated editing/export UI batch
    - `iPhone support` 이후 same Apple account `iPhone + iPad` premium purchase/restore release gate
    - VLLO reverse-engineering baseline
    - right-top app-icon watermark overlay batch for `video + subtitles export`
    - watermark-free rewarded export cooldown and real-device proof
    - Apple STT + legacy fallback roadmap
    - speech filtering / post-processing evaluation
    - VAD auto-segmentation assisted subtitle drafting
    - script mode / recording / export workflow
    - magnet strength control
    - standalone Luma/VLLO injector app strategy
  - 최소 검증:
    - queue/planning turn에서는 owner file 확정, 위험 분리, proof order만 정하고 구현은 하지 않는다.
    - 구현 turn부터는 `Luma` 메뉴 노출 proof, feature gate proof, connected iPad inject/export proof를 먼저 요구한다.
    - premium release gate는 기존 runbook/verifier/helper를 그대로 쓰고, Luma proof와 혼합하지 않는다.
    - iPad portrait는 첫 공개 릴리즈 직후 다음 device-surface batch로 고정한다.
    - iPhone UI는 iPad portrait 다음 단계에서 `현재 화면이 최소 제품 surface로 성립하는지`를 판단하고, 본격 재설계는 별도 batch로 뺀다.
    - watermark 정책 구현 시에는 `앱 아이콘`, `오른쪽 상단 고정`, `720p/1080p/FHD aspect-safe placement`, `rewarded cooldown`, `실기기 픽셀 proof`를 같이 확인한다.
  - 상태:
    - queue only
    - deferred behind release1 product gating
    - do not productize for first release

- Same Apple account iPad purchase/restore 실기기 proof를 current release gate로 유지하고, iPhone+iPad cross-device proof는 iPhone support 이후로 미룬다
  - Dex owner:
    - StoreKit backend가 기본 모드인 현재 빌드 기준으로, 연결된 iPad에서 같은 Apple 계정 purchase/restore entitlement가 실제로 동작하는지 실기기 증거를 남긴다.
    - current release proof 범위는 `fresh free install -> purchase -> restore after reinstall` 3단계다.
    - older iPhone+iPad cross-device notes are kept only as post-iPhone-support prep history.
    - 실기기 proof 전에는 구현/설정 변경을 하지 말고 현재 shipping path 그대로 검증한다.
  - Jammini owner:
    - 서린: false confidence 없는 device proof checklist와 failure modes를 먼저 정리
    - 한결: entitlement/state ownership risk와 rollback point 정리
    - 유진: 사용자 관점 purchase/restore UX 확인 포인트 정리
  - 상태:
    - queue only
    - do not execute in this turn
    - Dex preflight 2026-06-02:
      - 연결된 iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`와 iPhone `C44AF739-127D-572D-AD83-417C7E879045`가 모두 `available (paired)` 상태임을 확인했다.
      - release gate runbook: `Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md`
      - 실제 purchase/restore proof는 앱 삭제/재설치, Apple 계정 또는 sandbox tester 확인, 구매/복원 prompt 조작이 필요하므로 사용자 승인 전에는 실행하지 않는다.
      - DEBUG local unlock fallback은 false-positive가 될 수 있어 cross-device proof로 인정하지 않는다.
    - Dex prep 2026-06-02:
      - runbook 기준을 `app_launched`의 `premium_backend_mode=storekit`, 실제 `remove_ads_storekit_result` context, device별 automation log bundle, screenshot/recording evidence로 보강했다.
      - 현재 연결된 iPad debug install은 build/install/launch proof로만 인정하고, cross-device StoreKit entitlement sharing proof로 인정하지 않는다.
      - `Docs/AUTOMATION_LOGGING.md`의 StoreKit context 값도 실제 코드의 `manual_purchase` / `manual_restore` / `launch` / `transaction_update` 기준으로 맞췄다.
    - Dex evidence-helper prep 2026-06-02:
      - `Scripts/collect_device_automation_log.sh`를 추가해 connected device app metadata, automation file listing, current temp-path `latest.jsonl`을 `Reports/Automation/<timestamp>-<device-label>-*`로 수집할 수 있게 했다.
      - `Scripts/preflight_premium_cross_device_gate.sh`를 추가해 사용자 승인 전에도 runbook/helper/verifier/test 실행권한, verifier regression, connected device visibility, 승인 체크리스트를 비파괴로 확인할 수 있게 했다. 이 preflight는 앱 설치/삭제/구매/복원을 하지 않으며 StoreKit cross-device proof로 인정하지 않는다.
      - `Scripts/preflight_premium_cross_device_gate.sh` 실행 결과 local gate tooling PASS, verifier regression 7개 PASS, iPad/iPhone `available (paired)` visibility 확인. 이 결과는 approval-ready 상태만 의미하며 purchase/restore/cross-device entitlement proof는 여전히 미실행이다.
      - iPad read-only smoke는 legacy `Documents/Reports/Automation` path의 오래된 log를 복사했으므로 cross-device proof나 current path proof로 인정하지 않는다.
      - 실제 proof 시에는 updated helper default path `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation`를 사용하고, 각 단계 직후 fresh timestamp와 current `app_launched` / StoreKit event를 다시 확인해야 한다.
      - iPhone read-only smoke로 Taption `00.00.03` build `2` 설치는 확인했지만, legacy `Documents/Reports/Automation` 기준 log copy는 실패했다. 실제 proof 시에는 iPhone에서 현재 앱을 먼저 launch해 fresh temp-path log를 만든 뒤 helper를 다시 실행해야 한다.
      - helper 실패 메시지를 보강해 automation log directory가 없거나 unreadable하면 앱 launch 후 재수집하라는 안내를 내도록 했다.
      - `Scripts/verify_premium_cross_device_evidence.py`를 추가해 승인 후 수집한 5개 JSONL/app-metadata evidence가 stale log, missing `premium_backend_mode=storekit`, DEBUG fallback, single-file reuse, same-device purchase/cross-device reuse, wrong app metadata, wrong context/source/product, missing transaction listener, missing fresh-free state를 포함하면 release gate evidence로 거부하도록 했다.
      - `Scripts/test_verify_premium_cross_device_evidence.py`를 추가해 실제 purchase/restore 실행 없이 verifier가 valid fixture는 통과시키고 same-file reuse, same-device cross-device proof, stale role event, app metadata version mismatch, DEBUG fallback, second-device fresh-free 누락을 거부하는지 반복 검증할 수 있게 했다.
    - Dex preflight refresh 2026-06-02:
      - `Scripts/preflight_premium_cross_device_gate.sh` PASS: required files executable, verifier regression 7개 PASS, and local release-gate tooling ready.
      - Latest `devicectl` visibility now shows both iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone `C44AF739-127D-572D-AD83-417C7E879045` as `unavailable`, so no install/delete/purchase/restore proof was attempted.
      - This refresh supersedes earlier availability observations for current execution, but still does not change the queue-only/user-approval requirement.

- Top banner가 계속 안 나오는 문제를 Google AdMob 콘솔까지 포함해 확인
  - Dex owner:
    - 앱 내부 `HomeBannerAdSurfaceView` / `AdMobRuntimeConfiguration` / `HomeBannerAdPresentation` 경로와 Google AdMob 콘솔 설정을 같은 표로 대조한다.
    - AdMob 콘솔에서 Taption iOS app, app ID, `Home Top Banner` ad unit ID, ad unit format/banner type, ad unit status, app approval/review status, account policy warning, serving limit, payment/account hold 여부를 확인한다.
    - 코드 쪽에서는 `GADApplicationIdentifier`, `TaptionHomeBannerAdUnitID`, bundle id `com.taption.app`, Google Mobile Ads SDK 초기화, UMP consent readiness, `BannerView.load(Request())` 호출 여부, `adViewDidReceiveAd`/failure callback logging gap을 확인한다.
    - 실기기에서 Free/Premium 상태 모두 top banner가 reserved area만 있고 실제 광고 view가 비어 있는지, 아니면 request 자체가 실패하는지 automation log와 Xcode console log로 분리한다.
    - AdMob 콘솔 화면/로그에는 계정 이메일, 지급/세금/민감 정책 세부정보가 보일 수 있으므로 사용자 승인 전에는 콘솔 조작/스크린샷 수집을 하지 않는다.
  - Jammini owner:
    - 서린: AdMob live ad false confidence checklist 작성. Test ad unit, sample ad, no-fill, account review pending, policy hold, consent block, rootViewController nil을 서로 다른 failure mode로 분리
    - 한결: AdMob config ownership 점검. Info.plist/build setting/runtime configuration이 AdMob 콘솔 app/ad unit과 불일치할 rollback point 정리
    - 유진: 사용자 관점 banner failure 상태 UX 확인. reserved blank area, placeholder, loading/no-fill 상태를 혼동하지 않게 로그/diagnostic copy 제안
  - owner files:
    - `Taption/UI/Editor/AdMobHomeBannerView.swift`
    - `Taption/Core/Monetization/AdMobRuntimeConfiguration.swift`
    - `Taption/Core/Monetization/AdMobAdapter.swift`
    - `Taption/Core/Monetization/AdMobConsentManager.swift`
    - `Taption/UI/Editor/ContentViewModel.swift`
    - `Taption/Info.plist`
    - `Docs/MONETIZATION_AND_HELP_POLICY.md`
    - `Docs/AUTOMATION_LOGGING.md`
  - 최소 검증:
    - AdMob 콘솔 app/ad unit 상태를 확인한 뒤, 같은 app ID/ad unit ID가 build artifact/Info.plist/runtime log에 찍히는지 확인한다.
    - 실기기에서 `panel.ad.banner`가 visible 상태인지, banner request가 실행됐는지, 실패 시 error code/domain/message가 log에 남는지 확인한다.
    - AdMob 계정/정책/no-fill 문제와 앱 코드 rootViewController/layout/consent 문제를 분리해 report한다.
  - 상태:
    - Google AdMob console verification approved by user and read-only checked with Computer Use on 2026-06-02.
    - Dex console check 2026-06-02:
      - AdMob Home shows account approved and `requests=120`, `impressions=0`, `match rate=0.00%`.
      - Taption iOS app exists with app ID `ca-app-pub-9754025737691277~3682622535`, matching `GADApplicationIdentifier`.
      - App status is `검토 필요`; App Store details are empty and the home checklist still asks to connect the app store before app approval/review.
      - `Home Top Banner` ad unit exists, format is banner, and ad unit ID `ca-app-pub-9754025737691277/7833620535` matches `TaptionHomeBannerAdUnitID`.
      - Policy Center shows no current policy violation and no disapproved app.
      - Console evidence points away from app/ad-unit ID mismatch and toward app review/App Store connection or live no-fill as the likely live-ad blocker.
    - Dex diagnostic prep 2026-06-02:
      - Added top banner SDK automation events for blocked/request/loaded/failed/impression so physical-device proof can separate consent/rootViewController/request failure/no-fill from reserved blank layout.
      - Actual App Store connection, app verification, and review submission are account-state changes and were not clicked.
      - Still needs physical-device Free/Premium evidence after building/installing the diagnostic patch.
    - Dex implementation/proof 2026-06-02:
      - `HomeBannerAdSizing` now falls back to standard banner sizing after physical-device logs showed larger adaptive/leaderboard requests being rejected as `Ad size will not fit on screen`.
      - Latest validated request path logs `admob_home_banner_request/failed` with `ad_slot_width` / `ad_slot_height` so SDK request size and reserved layout size can be compared.
      - `git diff --check` and generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` passed after the sizing change.
      - Connected iPad install succeeded once, but the post-sizing reinstall could not be launched because the iPad was locked, then both iPad and iPhone became `unavailable`; Free/Premium physical banner evidence remains open.
    - Dex premium-banner policy proof 2026-06-02:
      - Fixed the Remove Ads policy path so active Premium suppresses Home/Help banners and all export gates instead of keeping the top banner presentation visible.
      - Updated Help, App Store copy, privacy/ATT/automation/export docs, and related tests so `Remove Ads` consistently means banner ads are hidden.
      - Verified stale text search for old `top banner remains/stays visible` wording; the only remaining top-banner visibility wording is scoped to the free plan.
      - Simulator was used only because iPad/iPhone were `unavailable`; `MonetizationStateTests` passed 12 tests, the focused ContentViewModel + AdMobAdapter + HelpContent + AppStoreProductPageCopy bundle passed 26 tests, and generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` passed.
      - This proves the Premium hidden-banner policy locally, but does not prove live Free banner serving or real-device Premium/Free banner behavior; those still require available physical devices and fresh automation/Xcode logs.

## 현재 hotfix 묶음 메모
- touch-widget completion / sensitivity / edge drag focus
- waveform / ruler direct scrub
- paired video + subtitle import recovery
- voice retry suppression
- split subtitle preview parity
- undo / redo focus follow
- subtitle boundary drag playhead snapping
