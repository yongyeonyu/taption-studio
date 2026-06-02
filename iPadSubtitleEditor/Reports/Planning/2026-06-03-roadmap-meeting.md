# 2026-06-03 Roadmap Meeting

## 목적
- Luma / VLLO / monetization / STT / VAD / script mode / performance / ads / magnet-strength 안건을 한 번에 정리하고, `지금 할 일`과 `미래 할 일`을 분리한다.
- 잼민이 support packet을 받은 뒤, Dex가 `채택 / 수정 채택 / 보류` 판정을 붙여 실제 실행 순서로 고정한다.

## 참석 / 역할
- Dex: 최종 판정, queue 결정, 구현 owner
- Jammini `한결`: architecture / rollback / state ownership 관점
- Jammini `서린`: QA / false confidence / proof 관점
- Jammini `유진`: editor workflow / interaction 관점

## 회의 결과 요약
- 최우선 실행은 `Luma menu + inject/export productization + connected iPad proof`다.
- `premium purchase/restore`는 지금도 중요하지만, 현재는 구현보다 release gate 성격이 강하므로 Luma 실기기 proof 다음으로 둔다.
- `VLLO`는 Luma와 같은 reverse-engineering 실험 절차는 재사용하되, parser/format은 별도 구현으로 본다.
- `Apple STT`, `legacy STT fallback`, `speech filtering`, `VAD`, `script mode`, `magnet strength`는 다음 버전 로드맵으로 둔다.
- `iPhone`은 지원을 포기하지 않되, 지금 당장은 `최소 제품 surface 정의`만 하고 전용 UI 재설계는 별도 batch로 뺀다.
- `iPad portrait`는 현재 배치에서는 기본적으로 미루고, 당장은 landscape-first로 간다.
- `standalone Luma/VLLO injector app`은 흥미로운 확장안이지만, 본앱 Luma/VLLO proof 이후에만 검토한다.

## 최종 구현 순서
1. Luma menu
2. Luma existing-project subtitle inject
3. Luma video-plus-subtitle project path
4. connected iPad proof for both Luma flows
5. premium purchase/restore real-device release gate
6. VLLO reverse-engineering baseline
7. performance benchmark and optimization batch
8. ad debugging closeout
9. iPhone dedicated UI batch
10. iPad portrait-mode batch
11. next-version STT / filtering / VAD / script mode / magnet strength

## 안건별 판정

### 1. `Luma` 메뉴 넣기
- 상태: `지금 할 일`
- 판정: `채택`
- 최선 경로:
  - `FCPXML`와 같은 export surface에 `Luma` entry를 추가한다.
  - 첫 버전은 `subtitle-only inject`와 `video + subtitle project` 두 액션만 둔다.
  - 자동 탐색보다 `project file / folder picker` 기반을 먼저 채택한다.
- 이유:
  - prototype evidence가 이미 있고, 사용자 가치가 가장 즉시 크다.
  - 새 메뉴만 붙이면 현재 reverse-engineering 결과를 제품 기능으로 올릴 수 있다.
- blocker:
  - export surface wiring
  - security-scoped URL / bookmark handling
  - duplicate-save safety
- proof:
  - 메뉴 노출
  - 실기기 iPad에서 project 선택
  - LumaFusion에서 injected subtitle 실제 로드 확인
- Dex owner:
  - `ContentView.swift`
  - `EditorCanvasView.swift`
  - `SharedEditorViews.swift`
  - `PadBottomMenuBarView.swift`
  - `PhoneBottomMenuBarView.swift`
  - `ContentViewModel.swift`
  - `AppUIStrings.swift`
- Jammini support slice:
  - owner map / UX copy / rollback point 정리

### 2. VLLO reverse-engineering
- 상태: `미래 할 일`, 단 `baseline sample discovery`는 지금 support 가능
- 판정: `수정 채택`
- Dex adjudication:
  - Luma의 `실험 방법`은 재사용한다.
  - 하지만 VLLO는 `parser/format layer`를 Luma와 공유하지 않는다.
- 재사용 가능한 것:
  - fixture 세트 만들기
  - `빈 프로젝트 -> 영상 1개 -> 자막 1개 -> multi-clip` 식 증분 diff
  - 프로젝트 파일 전후 비교 규칙
- 별도 구현해야 하는 것:
  - file container format
  - schema parser
  - asset reference mapping
  - style serialization
- blocker:
  - 실제 VLLO 프로젝트 파일 구조 미확정
  - ZIP/JSON 여부와 asset 경로 규칙 미확정
- proof:
  - baseline sample 1개 확보
  - parser dry-run
  - 3-cue subtitle inject proof
- Dex owner:
  - reverse-engineering notes and future exporter seam
- Jammini support slice:
  - sample matrix / parser checklist / artifact inventory

### 3. Apple STT + legacy fallback
- 상태: `미래 할 일`
- 판정: `수정 채택`
- Dex adjudication:
  - 다음 버전에서 `Speech.framework` 우선 검토
  - legacy fallback은 기존 음성 입력 경로와 지원 OS/device 범위를 먼저 정리한 뒤 결정
- 방향:
  - newer devices: Apple on-device STT 우선
  - unsupported/older path: 기존 입력 플로우 fallback or alternate recognizer
- blocker:
  - device support matrix
  - latency / heat / battery
  - text correction UX
- proof:
  - supported device matrix
  - same utterance latency/accuracy comparison
  - offline behavior evidence
- Dex owner:
  - `iPadSubtitleEditor/Core/Speech/*`
  - `ContentViewModel.swift`
- Jammini support slice:
  - Speech API survey, fallback matrix, latency checklist

### 4. 앱 최적화 + 실제 iPad benchmark
- 상태: `병렬 support 가능`, 구현 batch는 `Luma 이후`
- 판정: `수정 채택`
- Dex adjudication:
  - arbitrary CPU 수치 하나보다 사용자 시나리오 benchmark가 중요하다.
  - Macau / Taycan 같은 실 project 기준으로 benchmark checklist를 먼저 만든다.
- benchmark plan:
  - 앱 launch
  - long timeline scroll
  - waveform draw
  - subtitle drag/snap
  - export start
  - Luma inject start
- proof:
  - connected iPad on-device timing
  - Instruments traces when needed
  - before/after same fixture comparison
- Dex owner:
  - `WaveformLowResolutionCache.swift`
  - timeline / playback / export owners as needed
- Jammini support slice:
  - benchmark checklist, fixture list, fail-fast thresholds

### 5. 광고 확인 및 디버깅
- 상태: `병렬 support 가능`, 구현/실기기 closeout은 `Luma 이후`
- 판정: `채택`
- 현재 이해:
  - live ad serving proof는 아직 실기기로 완결되지 않았다.
  - AdMob console / runtime / policy 상태를 분리해 봐야 한다.
- 지금 할 일:
  - support 문서와 proof checklist 유지
  - Luma batch와 섞지 않고 별도 closeout으로 남긴다
- 미래 할 일:
  - free / premium 실기기 banner proof
  - no-fill vs policy vs layout vs request failure 구분
- Dex owner:
  - `AdMobHomeBannerView.swift`
  - `AdMobRuntimeConfiguration.swift`
  - `AdMobAdapter.swift`
  - `ContentViewModel.swift`
- Jammini support slice:
  - false-confidence checklist
  - log interpretation matrix

### 6. 인앱 결제 구현 / 유무료 테스트
- 상태: `지금 support`, `실제 gate 실행은 Luma 이후`
- 판정: `수정 채택`
- Dex adjudication:
  - 구현 자체는 대체로 이미 있다.
  - 지금 필요한 건 rewrite가 아니라 `same Apple account iPhone+iPad` proof다.
- 지금 할 일:
  - purchase/restore acceptance criteria 정리
  - free vs paid vs remove-ads matrix 정리
- 미래 할 일:
  - 실제 실기기 gate 실행
  - sandbox account / reinstall / restore evidence 수집
- proof:
  - `verify_premium_cross_device_evidence.py PASS`
  - device별 fresh logs
  - purchase on A / unlock on B / reinstall restore evidence
- Dex owner:
  - `Core/Monetization/*`
  - `ContentViewModel.swift`
  - release-gate scripts
- Jammini support slice:
  - evidence ordering
  - fail-fast rejection matrix

### 7. 음성 필터링 기능
- 상태: `미래 할 일`
- 판정: `수정 채택`
- Dex adjudication:
  - 구체 라이브러리 선정 전, `noise suppression / leveling / trimming / denoise` 요구를 먼저 분리한다.
  - 상용 사용 가능 라이선스 검토가 선행되어야 한다.
- proof:
  - license compatibility
  - latency impact
  - before/after transcription quality spot-check
- Dex owner:
  - `Core/Speech/*`
  - audio preprocessing seam to be confirmed
- Jammini support slice:
  - commercial-friendly library shortlist
  - integration risk memo

### 8. VAD 기반 자동 세그먼트
- 상태: `미래 할 일`
- 판정: `채택`
- 목표:
  - 음성이 있는 구간을 자동으로 나눠 subtitle segment 초안을 만든다.
  - 사용자는 speak-and-correct workflow로 빠르게 편집한다.
- blocker:
  - background music false positives
  - merge/split UX
  - timeline auto-insert policy
- proof:
  - quiet speech / noisy speech / music-under-speech fixtures
  - segment precision/recall spot-check
- Dex owner:
  - speech pipeline + subtitle segment creation seam
- Jammini support slice:
  - WebRTC VAD feasibility
  - threshold presets / evaluation fixtures

### 9. 대본 작성 모드
- 상태: `미래 할 일`
- 판정: `채택`
- 개념:
  - subtitle editor widget을 memo-style script editor로 전환
  - 1줄씩 녹음
  - 무음 구간 자동 컷
  - clip 개별 저장 / 연결 저장 / SRT 출력
- Dex adjudication:
  - 기능 가치가 크지만 scope가 크다.
  - Luma/VLLO/STT보다 뒤로 둔다.
- blocker:
  - recording lifecycle
  - silence trimming
  - file organization
  - multi-output export UX
- proof:
  - per-line recording
  - ordered file save
  - joined render
  - SRT output parity
- Jammini support slice:
  - workflow storyboard
  - file/output matrix

### 10. 자석 강도 조절 메뉴
- 상태: `미래 할 일`, 단독 small batch 후보
- 판정: `채택`
- 방향:
  - snapping threshold를 low/medium/high 또는 slider로 조절
  - first version은 preset 3단계가 더 안전하다
- blocker:
  - 0에 가까운 값에서 alignment quality 저하
  - current drag UX와의 충돌
- proof:
  - same drag scenario under each strength
  - accidental miss-snap rate
- Dex owner:
  - `SubtitleBoundaryDragging.swift`
  - `SubtitleBoundarySnapping.swift`
  - settings surface to be confirmed
- Jammini support slice:
  - preset proposal
  - wording / QA checklist

### 11. 전체 구현 우선순위
- 상태: `즉시 확정`
- 판정: `Dex final order`
1. Luma subtitle inject / project path
2. Luma real-device proof
3. premium purchase/restore real-device gate
4. VLLO subtitle inject / project path baseline
5. performance benchmark + optimization batch
6. ad debugging closeout
7. Apple STT / legacy fallback
8. speech filtering
9. VAD assisted drafting
10. script mode
11. magnet strength control
12. iPhone dedicated UI
13. iPad portrait mode

### 13. iPhone 전용 UI 개발
- 상태: `미래 할 일`, 단 `최소 제품 surface 정의`는 지금 support 가능
- 판정: `Dex 선판정, Jammini final wording pending`
- Dex adjudication:
  - iPhone 지원은 유지한다.
  - 하지만 지금 바로 iPhone 전용 UI를 새로 만드는 건 Luma/premium/VLLO보다 뒤로 둔다.
  - 현재는 `무엇이 iPhone에서 꼭 되어야 하는가`를 정리하는 수준까지만 한다.
- 지금 할 일:
  - iPhone에서 반드시 성립해야 하는 최소 surface를 정의
  - 예: open/import, subtitle list edit, basic preview, export entry, Luma/VLLO availability copy
- 미래 할 일:
  - dedicated layout
  - compact workflow optimization
  - phone-specific export/inject flow polish
- 이유:
  - 이미 `Pad/*` / `Phone/*` split이 있으므로 장기적으로는 전용 UI가 맞다.
  - 다만 지금은 제품 가치와 release risk 면에서 Luma 실기기 proof가 더 앞선다.
- blocker:
  - 좁은 화면에서 timeline/editor/export controls 충돌
  - Luma/VLLO flow를 phone에서 어디까지 허용할지 결정 필요
- proof:
  - iPhone minimal flow checklist
  - compact layout smoke
- owner files:
  - `iPadSubtitleEditor/UI/Editor/Phone/*`
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
  - `iPadSubtitleEditor/Core/Utilities/TaptionOrientationPolicy.swift`
- Jammini support slice:
  - must-have vs defer list
  - compact workflow checklist

### 14. iPad 세로모드
- 상태: `미래 할 일`
- 판정: `Dex 선판정, Jammini final wording pending`
- Dex adjudication:
  - 현재 batch에서는 portrait를 넣지 않는다.
  - 일단 landscape-first로 가고, portrait는 별도 batch에서 넣는다.
- 이유:
  - editor, timeline, export, Luma inject flow가 모두 가로 레이아웃을 기준으로 많이 얽혀 있다.
  - 지금 portrait를 함께 열면 Luma 제품화 batch가 불필요하게 커진다.
- 지금 할 일:
  - landscape-only가 release blocker를 만드는지 판단
  - portrait deferred 시 필요한 copy/help/policy 정리
- 미래 할 일:
  - portrait editor layout
  - portrait timeline behavior
  - portrait export / popup / menu proof
- blocker:
  - horizontal space assumptions
  - popup/menu stacking
  - playhead/timeline usability under narrow height
- proof:
  - landscape-first policy documented
  - later portrait prototype on real iPad
- owner files:
  - `iPadSubtitleEditor/Core/Utilities/TaptionOrientationPolicy.swift`
  - `iPadSubtitleEditor/UI/Editor/Pad/*`
  - `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`
- Jammini support slice:
  - deferred-risk memo
  - portrait breakage checklist

### 12. Luma/VLLO injector standalone paid app 논의
- 상태: `미래 전략 논의`
- 판정: `보류 아님, 연구만 유지`
- Dex adjudication:
  - 흥미롭고 가능성은 있다.
  - 하지만 지금 본앱 integration proof가 먼저다.
  - Android 동시 출시는 별도 제품 개발로 봐야 한다.
- 지금 할 일:
  - 아이디어와 위험만 보관
- 미래 할 일:
  - 본앱 Luma/VLLO proof가 안정화된 뒤 separate product study
- blocker:
  - Android SAF / project-file access
  - cross-platform parser maintenance
  - paid-only positioning validation
- Jammini support slice:
  - lightweight market/technical risk memo

## 지금 할 일 요약
1. Luma menu
2. Luma inject/export flow
3. connected iPad proof
4. premium/ad/perf/VLLO는 support planning만 병렬 유지

## 미래 할 일 요약
- premium real-device release gate
- VLLO baseline reverse-engineering
- iPhone minimal surface definition
- iPad landscape-only release decision
- Apple STT / legacy fallback
- speech filtering
- VAD
- script mode
- magnet strength
- standalone injector product study

## Jammini 산출물 채택 현황
- 한결 packet: `수정 채택`
  - Luma 우선순위는 채택
  - VLLO parser separate decision으로 수정 채택
  - standalone Android/KMP 방향은 아이디어 보관만 채택
- 서린 packet: `수정 채택`
  - premium/ad proof framing은 채택
  - perf는 arbitrary threshold 중심 제안에서 user-scenario benchmark 중심으로 수정
- 유진 packet: `수정 채택`
  - STT/VAD/script mode/magnet agenda 분리는 채택
  - 구체 file guesses는 owner 후보로만 보관하고 확정 owner로 취급하지 않음
- iPhone / iPad portrait addendum:
  - final Jammini packet은 아직 대기 중이지만, Dex는 현재 repo 구조와 release scope를 기준으로 `iPhone minimal-now, dedicated-ui-later`와 `iPad portrait defer, landscape-first now`를 선판정했다.

## Addendum B. First Release Cutline And Gating Architecture

### 목적
- 첫 릴리즈에서 실제로 노출할 기능과 compile만 유지할 기능을 분리한다.
- 유료/무료 정책과 출시 가능 여부를 섞지 않도록 `ProductManager` 중심 구조를 확정한다.
- phase가 늘어나도 manager끼리 서로 침범하지 않는 유지보수 경계를 고정한다.

### 추가 결론 요약
- 첫 릴리즈는 `compile 유지 + release surface hidden/disabled` 전략으로 간다.
- `Luma Tools`, speaker sticker / preset customization, custom font import는 첫 릴리즈 기본 제외로 둔다.
- `Speech Recognition`, `Voice Input`, `Live VAD`, `Script mode`, `FCPXML Export`, `video + subtitles export`는 첫 릴리즈 보류 기능으로 둔다.
- 첫 릴리즈 핵심 surface는 기본 자막 편집, split/merge/timing, 기본 speaker assignment, plain SRT save/export, `1080p subtitle-only video export`로 고정한다.
- 구조는 `ProductManager`, `PaymentManager`, `MonetizationManager`, `FeatureAccessResolver` 4계층으로 나눈다.

### 추가 판정

#### 15. First release cutline
- 상태: `지금 할 일`
- 판정: `채택`
- release1 포함:
  - 기본 자막 편집
  - split / merge / timing
  - 기본 speaker assignment
  - plain SRT save/export
  - `1080p subtitle-only video export`
- release1 제외:
  - `Luma Tools`
  - speaker sticker / preset customization
  - custom font import
- release1 보류:
  - `Speech Recognition`
  - `Voice Input`
  - `Live VAD`
  - `Script mode`
  - `FCPXML Export`
  - `video + subtitles export`
- 이유:
  - 제품 복잡도와 help/paywall/app-store copy 변경 폭을 먼저 줄이는 것이 첫 릴리즈 안정성에 유리하다.
  - 코드 삭제보다 gating이 rollback과 재오픈에 유리하다.

#### 16. Product / Payment / Monetization / Feature Access architecture
- 상태: `지금 할 일`
- 판정: `채택`
- 구조:
  - `ProductManager`: release phase, beta/internal visibility, first-release cutline
  - `PaymentManager`: StoreKit transport, purchase, restore, transaction listening
  - `MonetizationManager`: entitlement, add-on unlock, ads off
  - `FeatureAccessResolver`: `hidden / disabled / upsell / enabled` 최종 판정
- dependency direction:
  - `PaymentManager -> MonetizationManager -> FeatureAccessResolver <- ProductManager`
- forbidden coupling:
  - `ProductManager`가 StoreKit/ads SDK 세부사항을 직접 알면 안 된다.
  - `MonetizationManager`가 release cutline을 직접 결정하면 안 된다.
  - UI가 manager 여러 개를 임의로 직접 조합해 access를 판단하면 안 된다.
  - Help/App Store copy가 feature gating source of truth를 복제하면 안 된다.
- migration rule:
  - 새 기능이 생기면 `phase`, `entitlement`, `device/prerequisite`를 각각 등록하고, 조합은 `FeatureAccessResolver`에서만 수행한다.

#### 17. Documentation and release-surface synchronization
- 상태: `지금 할 일`
- 판정: `채택`
- 범위:
  - `ACTION_ITEMS.md`
  - `Docs/MOBILE_RELEASE_ROADMAP.md`
  - `HelpContent.swift`
  - `AppStoreProductPageCopy.swift`
  - premium popup / export wording
- 원칙:
  - hidden 상태 기능은 문서/Help/App Store copy에서 기본적으로 언급하지 않는다.
  - disabled/upsell 상태는 문구가 각각 달라야 한다.
  - release1 cutline 변경은 문서 변경과 분리해서 끝내지 않는다.

### 추가 Dex adjudication
- `Luma` 제품화는 유지하되 first release에서는 막아두고, internal/beta proof 계속 진행 가능 상태로 둔다.
- `FCPXML`은 구현 증거가 있어도 첫 릴리즈 scope를 단순하게 유지하려면 보류 묶음으로 두는 것이 안전하다.
- `video + subtitles export`는 watermark/rewarded 정책을 논의했지만, first release에서는 우선 보류하고 `subtitle-only 1080p`를 기본 출력 surface로 둔다.

### 추가 후속 액션
1. `ACTION_ITEMS.md` 최상단 queue를 `ProductManager / MonetizationManager / FeatureAccessResolver` gating 구조로 재정렬
2. `Docs/MOBILE_RELEASE_ROADMAP.md`에 first release cutline과 boundary rules 추가
3. owner files 기준으로 hidden / disabled / upsell 상태를 실제 코드에 반영할 준비
4. Help / App Store / popup copy가 새 cutline과 충돌하지 않도록 동기화

## Addendum C. Re-Baselined Execution Order And Jammini Split

### 목적
- 로드맵과 현재 ACTION_ITEMS를 기준으로 `지금 실제로 손대야 하는 순서`를 다시 짧게 정리한다.
- Dex 구현과 Jammini support가 서로 겹치지 않게 support slice를 재배치한다.

### 재정렬된 진행 순서
1. `Architecture phase`
   - `ProductManager`
   - `PaymentManager`
   - `MonetizationManager`
   - `FeatureAccessResolver`
   책임과 dependency direction을 먼저 고정한다.
2. `Surface phase`
   - `release` / `internal` channel 정책을 고정한다.
   - `Settings > Internal` 테스트 surface 기본안을 고정한다.
   - 1차 항목은 `Product Surface: Release/Beta`, `Access Mode: Free/Paid`, `Reset to Channel Defaults`로 시작한다.
3. `Cutline phase`
   - release1 hidden / disabled / upsell 상태를 기능별로 동결한다.
   - 첫 릴리즈 제외 기능과 보류 기능을 코드 삭제 없이 내린다.
4. `Proof phase`
   - internal build proof
   - release build proof
   - hidden/disabled/upsell proof
   - Help/App Store/popup copy sync proof
5. `Future reopen phase`
   - Luma
   - FCPXML
   - STT/VAD/script mode
   - VLLO
   순서로 같은 구조 아래에서 다시 열 준비를 한다.

### 잼민이 재배치

#### 한결
- architecture boundary / owner-file seam / migration step support
- `release + internal` source-of-truth 후보 정리

#### 서린
- hidden / disabled / upsell proof order support
- release/internal build false-confidence 방지 checklist support

#### 유진
- `Settings > Internal` flow/copy support
- `Release/Beta`, `Free/Paid`, `Reset` 1차 정보구조 support
- future reopen order와 support-only task split support

### Dex adjudication
- 지금은 Luma 구현보다 gating architecture가 먼저다.
- 지금은 monetization 기능 추가보다 release/internal 운영 모델을 먼저 굳히는 게 맞다.
- 지금은 별도 helper app보다 same-app internal surface가 더 낮은 운영 비용을 가진다.
