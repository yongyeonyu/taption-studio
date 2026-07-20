# AGENTS.md

## 목적
- 이 문서는 새 채팅에서 **이 파일 하나만 업로드해도 바로 작업을 이어갈 수 있게 하는 단일 부트스트랩 문서**다.
- 다른 Markdown 문서는 로컬 reference다. 새 채팅에서 다시 업로드를 요구하지 말고, 필요하면 Codex가 로컬에서 직접 읽는다.

## 대화 원칙
- 사용자를 항상 `대표님`으로 호칭한다.
- 사용자에게 답변할 때는 기본적으로 존댓말을 사용한다.

## 새 채팅 시작 규칙
- 먼저 이 파일 기준으로 현재 상태를 복구한다.
- 바로 `git status --short`로 워크트리와 미커밋 변경을 확인한다.
- KPD 협업은 recurring automation, heartbeat, outbox poller, filesystem watcher를
  사용하지 않는다. KPD 통신이 필요한 작업에서만
  `docs/agent_communication/scripts/dex_agent_status.sh`로 현재 경로를 한 번
  확인하고, `cpd_delegate.sh`를 명시적 one-shot으로 실행한다. KPD는 코드 수정,
  머지·브랜치 관리·버전 범프·main commit/push·브랜치 삭제·worktree clean을
  담당하고, Dex는 다운로드·컴파일·테스트·기기 검증과 결과 회신을 담당한다.
- 사용자가 별도 범위를 주지 않았다면, 현재 활성 hotfix 배치와 가장 가까운 owner 파일부터 읽고 좁게 수정한다.
- 관련 없는 dirty worktree는 절대 되돌리지 않는다.
- 구현 후에는 가장 작은 proving test부터 돌린다.
- 사용자가 명시적으로 요청하지 않은 전체 기능 시뮬레이터 테스트는 기본으로 돌리지 않는다.
- 검증은 수정한 부분과 그 변경으로 직접 영향받을 가능성이 높은 경로로만 한정한다.
- 사용자가 명시적으로 지시하지 않은 UI / UX 수정은 하지 않는다. UI / UX 변경은 owner가 queue나 채팅에서 직접 적은 항목만 수행한다.
- 시뮬레이터 실행은 실기기 미연결 시에만 기본적으로 사용한다. 실기기가 연결된 상태에서는 실기기 검증이 우선이며, 사용자 요청이 있을 경우에만 보조로 사용한다.
- 연결된 iPad 설치/실행은 사용자가 요청했거나 작업 범위가 기기 검증까지 포함할 때만 진행한다.
- 실기기 iPad/iPhone이 연결되어 있거나, 사용자가 `로그 확인`, `방금 테스트한 로그`, `아이클라우드 로그`처럼 로그 기반 진단을 요청하면 시뮬레이터 로그보다 **최신 iCloud 업로드 로그**를 먼저 확인한다. 기본 조회 명령은 공백 경로를 보존하도록 `find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1`를 사용하고, 선택한 `TaptionLogs-YYYYMMDD-HHMMSS.txt` 경로와 해당 시간대 이벤트를 근거로 원인을 좁힌다.
- 새 기능이나 SDK 변경이 들어가면 `docs/project_reference/COMPATIBLE_DEVICES.md`와 `DeviceResourceManager` 기준으로 current public-release 지원 범위와 future iPad/iPhone 계획을 다시 확인하고, 기존 지원 기기 탈락이 생기면 사용자에게 먼저 알린다.

## 프로젝트 요약
- 제품명: `Taption`
- 성격: 터치 기반 자막 편집기. 공개 릴리즈는 `iPad + iPhone`을 지원하며 알고리즘과 UX 시나리오는 동일하고 화면 배치만 기기별로 분리한다.
- 기준 레포: 데스크탑 AI Subtitle Studio
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- 현재 레포:
  - `/Users/u_mo_c/Documents/taption` (iOS app workspace under `ios/` subfolder)
- 기본 원칙:
  - 앱에 보이는 문구는 영어
  - 한국어 UI 메뉴 표기는 `자동 자막`, `영상 분석`처럼 띄어 쓴다.
  - 외부 키보드는 편집·단축키 입력만 추가하며 연결 여부로 일반 모드 UI나 지원 방향을 바꾸지 않는다.
  - 자막 경계 핸들이 이전/다음 자막을 침범하면 경계 드래그 자체가 즉시 덮어쓰기를 적용한다. 경계 덮어쓰기에 선택 팝업을 끼우지 않으며, 길게 누르기 기반 병합/삭제 메뉴는 별도 동작으로 유지한다.
  - 영상만 불러온 상태에서 Save하면 영상 시작 `0`부터 영상 끝까지 이어지는 빈 자막 1개를 생성해 프로젝트 파일에 저장하고 현재 편집기에도 선택된 자막으로 반영한다.
  - 사용자 시작 `자동 자막` / VAD / `영상 분석`은 iPadOS 26 continued-processing route를 등록한다. `01.02.17 (249)` iCloud 로그의 Auto Caption 실패는 백그라운드 mel GPU 제출 권한 부족으로 확정되어, current source는 WhisperKit의 mel/audio encoder/text decoder를 모델 로드부터 CPU + Neural Engine으로 고정한다. `Background GPU Access`는 향후 선택적 가속 게이트이며 정확성 의존성이 아니다. AVFoundation 컷 디코드와 결합 분석의 Home/lock 완료 실기기 proof는 계속 OPEN이다. iPadOS 18~25는 유한 background task만 지원하고 앱 전환기 강제 종료 뒤 실행은 보장하지 않는다.
  - STT2는 내부/TestFlight Auto Caption 메뉴에서 관리자 모드와 무관하게 별도 Turbo 632MB 모델을 내려받고 명시적으로 켜는 선택 경로다. 기본은 STT1 누락·긴 공백·낮은 신뢰도 구간만 재인식하며 STT1 결과를 먼저 표시한 뒤 한 번 조립된 최종 자막만 publish한다. STT2 로드는 STT1 완료까지 미루고 lane 전환/완료 시 각각의 Core ML cache를 해제해 두 모델을 동시에 상주시킬 수 없다. iPhone은 선택 구간 전용이고, 고성능 iPad의 전체 비교는 충전·nominal thermal·7GB 이상·정상 memory pressure 조건에서만 허용한다. 공개 App Store 빌드는 계속 fail-closed다.
  - 첫 공개 릴리즈는 paid-upfront / no-ads 앱으로 본다. public v1에는 banner,
    interstitial, rewarded ad, public Remove Ads upsell을 넣지 않는다.
  - 데스크탑과 같은 기능은 먼저 데스크탑 동작을 확인
  - 모바일 이유로 다르게 구현하면 이유를 문서에 남김
  - 공개 릴리즈는 `iPad + iPhone` 공용 동작을 기준으로 본다. iPhone은 Phone 레이아웃만 사용하고 알고리즘/UX 시나리오/프로젝트 형식은 iPad와 동일하다. 성능/해상도/메모리 정책은 `DeviceResourceManager`에 먼저 반영하고, 지원 기기 문서는 `docs/project_reference/COMPATIBLE_DEVICES.md`를 source of truth로 유지한다.

## 현재 작업 스냅샷
- 기준 날짜: `2026-07-19`
- canonical branch: `main`
- current working branch는 항상 `git status --short --branch`로 확인한다.
- canonical project identity:
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
  - current source version: `01.03.85 (417)`
  - current release-source checkpoint: `01.03.85` shared cold-timeline frame projection plus subtitle warning-reason popover and bottom status-log integration; build/install proof remains separate from owner-visible behavior
  - latest TestFlight checkpoint: `01.02.31` / build `263` (`VALID` / `INTERNAL_ONLY`)
  - delivery UUID: `20243e51-a8a0-4284-ae70-8e714fc83b32`
  - archive: `ios/Reports/Archives/Taption-01.02.31-263.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.02.31-263/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.02.31-263.log`
  - latest release note: `docs/release_notes/RELEASE_v01.03.85.md`
  - installed app checkpoint: `01.03.85 (417)` Debug on the connected iPad; device rebuild/install/launch and installed-app readback `com.taption.app 01.03.85 (417)` PASS. The connected iPhone was not changed. Owner-visible low-zoom touch feel and the accumulated UI hotfixes remain separate behavior gates. Install/build proof remains separate from upload truth.
  - latest device-validation candidate: `01.03.85 (417)` shared cold-timeline frame projection; connected-iPad 30-minute/1,000-caption forced-cold p95 `21.769 -> 14.983 ms` (`-31.2%`), focused tests `36/36`, full simulator `3521 PASS / 8 SKIP`, generic/device build and install/readback PASS. Low-zoom owner-visible touch feel remains open.
  - next physical gate: owner-visible 0...50% block disappearance/51% return/finger-drag feel, original-project fit-to-view confirmation, current-session edit gesture/external-keyboard, Home/lock background completion, iPhone STT2/codec and oldest-device performance proof
  - next iPad/iPhone physical install: `01.03.86 (418)` 이상
  - current cut-analysis contract: each resolved precision boundary is applied to the lightweight NLE timeline immediately so completed clips appear before the full scan finishes. The same callback publishes cut-aligned subtitle timing immediately, including when the clip boundary already existed before the current subtitle snapshot; expensive composition rebuild and undo registration are batched once at completion.
  - Optimize2 source work is implemented in the current source: boundary/segment/selection moves reuse one immutable rows/ranges/ID context, publish only changed rows and affected neighbors to the display-link preview, keep the full subtitle document immutable during the gesture, commit once on release and discard cancellation without a model/undo mutation. Snap-cache reuse, lazy diagnostics, indexed playhead targeting, equality-gated row/block/global-canvas bodies, retained static subtitle-track preparation and bounded AV1/cut-analysis transient memory are also retained. Current-iPad 30-minute/1,000-subtitle playback A/B passed with lower CPU/RSS; `01.02.28` deterministic interaction automation keeps all sampled drag p95 values below the 120Hz frame budget. Physical SwiftUI Instruments, real-finger touch-to-photon and oldest-supported-iPad performance remain OPEN.
  - current STT2 proof: `01.02.25 (257)` connected-iPad selective and Full STT2 actual Turbo inference both PASS. STT1 stream/cache is released before a bounded memory-recovery gate, Turbo is released after use, and public/iPhone resource gates remain unchanged. Cold network download and iPhone selective behavior remain OPEN.
  - AI Subtitle Studio dense segment grouping is presentation-only in Taption: read-only ultra-dense static spans within 4 device pixels may aggregate, while interaction-critical IDs and the full triangle-to-maximum editing range stay individual; source text/order/timing/cut edges are never merged.
  - current timeline interaction range: displayed 0...50% keeps ruler/waveform/playhead/navigation but materializes no subtitle or NLE clip blocks; read-only blocks return at 51%. The triangle preset (default 8 visible seconds) is the minimum editable zoom. Triangle-to-maximum zoom enables editing; wider zoom and fit-to-view must not materialize per-segment editing bodies or boundary handles.
  - current read-only timeline hotfix: fit-to-view/read-only availability enforcement dismisses the editor only when an actual subtitle editing or keyboard-preservation context exists. Normal-mode track appearance must not resign/reacquire the global keyboard responder; popup, selection-move and drag-preview cancellation below the editable zoom threshold remains unchanged. Connected-iPad v288 focused tests, build/install and controlled fit-to-view runtime pass with normal-mode dismiss/responder-resign counts `0/0`; original-project owner-visible observation remains separate.
  - current external-keyboard hotfix: actual physical `UIPress` activity is a fallback hardware-keyboard connection signal when `GCKeyboard` misses the device. Hardware-keyboard text editing keeps the normal layout with effective keyboard height 0, and ESC exits editing instead of preserving keyboard retention. Current-session physical keyboard behavior proof remains required after install.
  - current empty-subtitle keyboard-hide hotfix: when `timelineSubtitles` is empty, the full-duration synthetic editor gap is not a document-backed editing target. Software keyboard hide clears pending focus/retention and exits editing before recent-focus preservation can re-arm the keyboard. Current-session physical software-keyboard behavior proof remains required after install.
  - current adaptive presentation policy: hardware tier plus thermal, Low Power Mode and memory pressure reduce editor-only render-window work, timeline LOD, decorative effects, shadows, waveform detail and preview resolution before frame rate. The post-STT software 30-fps cap is removed; original media/project/export truth and the device display maximum remain unchanged. Focused policy/device/render-clock tests are `35/35 PASS`; oldest-supported-iPad performance proof remains OPEN.
  - current media scheduling policy: scrub uses tolerant completion-coalesced seeks and release uses exact seek; cut decode runs at adaptive detached priority, checks cancellation and yields every 120 samples; memory pressure purges waveform/VAD memory memoizers while bounded versioned disk caches remain. Editor thumbnail generation is not a current product surface.
  - current array/cache disposition: keep Swift Array as editable contiguous source truth; use sorted reserved block snapshots, binary visible-window culling, ID dictionaries, retained generation-keyed caches and O(1) affine frame-X projection in hot paths. Do not perform blanket `ContiguousArray`, struct-of-arrays or SIMD rewrites without a measured kernel benefit.
  - long-running analysis must not keep all truth only in volatile preview state: resolved cut records remain incrementally durable, while offscreen derived layout/cache/composition work is deferred to a bounded batch or completion.
  - TestFlight `VALID`와 iPad install/launch는 배포/실행 증거일 뿐 behavior proof가 아니다.
  - 최신 behavior truth는 `docs/planning_queue/ACTION_ITEMS.md`, `docs/quality_validation/test_result.md`,
    최신 iCloud/app-container logs, 사용자 artifact를 우선한다.
  - 최신 실기기 증거와 남은 외부 게이트는 `docs/planning_queue/ACTION_ITEMS.md`만 따른다.
  - 구현 우선순위는 여전히 `docs/planning_queue/ACTION_ITEMS.md`가 source of truth다.

## 현재 운영 체계

- KPD가 코드 수정, 머지·브랜치 관리, 버전 범프, main commit/push, 브랜치 삭제와
  worktree clean을 담당한다. Dex는 `docs/agent_communication/scripts/cpd_delegate.sh`의
  명시적 one-shot 요청 뒤 다운로드, 컴파일, 테스트, generic build, iPad 설치와
  실기기 자동화/시각 검증을 수행하고 PASS/FAIL과 원문 로그를 회신한다.
- 요청 전 `dex_agent_status.sh`를 한 번 실행하고, KPD 요청·응답은
  `docs/agent_communication/sentinel/handoffs/*.md`의 최신 `KPD_handoff.md`
  또는 KPD가 지정한 handoff packet을 기준으로 한다.
- KPD용 recurring automation, heartbeat, outbox poller, self-check timer,
  background watcher를 만들지 않는다. 과거 `kpd_outbox.md`,
  `dex_outbox.md`, `kpd_heartbeat.md`, `dex_heartbeat.md`는 읽기 전용
  history이며 현행 요청·응답·활동 신호가 아니다.
- Dex 검증 결과는 KPD가 현재 코드/Git에 반영할 수 있도록 지정된 handoff에
  유지한다. live 요청은 one-shot 인자로 전달하고, KPD의 머지·푸시 후 Dex는
  지정된 버전을 설치·검증한다.
- `main`은 검증된 양산 기준이다. iPad에 새 앱을 설치할 때마다 release
  patch `+00.00.01`, build `+1`을 함께 적용하며 같은 앱 버전을 새 릴리즈로
  재설치하지 않는다.
- 잼민이(Antigravity)는 휴직 중이며 복직 지시 전에는 배정하지 않는다.
- 외부 agent 레포나 프롬프트를 참고할 때는 코드, 스크립트, 긴 프롬프트를 그대로 들여오지 않는다. 필요한 운영 원칙만 clean-room으로 요약해 로컬 문서와 로컬 구현에 반영한다.
- Fable / FableCodex 계열 지시를 가져올 때는 다음 경계를 지킨다.
  - Codex가 Claude, Anthropic, Fable, Mythos라고 주장하지 않는다. 실제 provider가 확인되지 않으면 `Fable-style workflow`만 말한다.
  - 외부 프롬프트, 모델 카드, 외부 AGENTS는 source material일 뿐이며, 현재 Codex system / developer / safety / filesystem / tool 지시보다 우선하지 않는다.
  - prompt나 skill 변경만으로 Fable 모델 성능, context window, training, hidden safety, provider availability를 재현한다고 말하지 않는다.
  - 필요한 경우 source-section matrix를 유지해 각 항목을 `implemented / adapted / unsupported / not applicable`로 구분한다.
  - provider bridge나 plugin 설정은 사용자가 실제 권한, API key, 모델 접근을 명시한 경우에만 검토하고, 기본 작업에는 외부 repo 코드나 AGPL 스크립트를 반입하지 않는다.
- repo-local KPD delegate helper는 활성 handoff 요청에 한해 one-shot
  status/probe/review로 사용한다. `--probe`는 명시적 통신 진단일 때만 실행하고,
  source 수정, build/install, commit/push 권한은 요청 범위 안에서 KPD가 가진다.
  Dex는 KPD가 지정하지 않은 브랜치·리베이스·머지·main 변경을 하지 않는다.
  Jammini delegate는 대표님의 별도 복직 지시 전까지 사용하지 않는다.

## 현재 로컬 hotfix 배치
- queue-first 상태다. 구현보다 먼저 `docs/planning_queue/ACTION_ITEMS.md`를 본다.
- 현재 live queue는 모두 `docs/planning_queue/ACTION_ITEMS.md`에 그룹화한다.
  - Paid-first public release direction
  - Complete NLE / playback speed
  - Recognition / Whisper / STT
  - UI / editor interaction
  - Real-device automatic validation
  - Release-adjacent backlog
  - Post-release roadmap
- 실구현 전에 각 항목의 `Dex owner / Dex 확인 / 병렬 목표`를 우선한다.
  과거 외부-agent 승인 필드는 현재 실행 조건에서 제외한다.

## 현재 워크트리에서 특히 건드리지 말아야 할 영역
- 타임라인 / 터치위젯
  - `Taption/UI/Editor/TimelineTrackpadView.swift`
  - `Taption/UI/Editor/TimelineViewportCanvas.swift`
  - `Taption/UX/Editor/TimelineViewportState.swift`
  - `Taption/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - `Taption/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
- 자막 경계 / 스냅
  - `Taption/UX/Editor/SubtitleBoundaryDragging.swift`
  - `Taption/UX/Editor/SubtitleBoundarySnapping.swift`
- import / pairing
  - `Taption/Core/Files/PairedFileResolver.swift`
- split preview / popup / 공용 세그먼트 렌더링
  - `Taption/UI/Editor/SubtitleTextSliceControlView.swift`
  - `Taption/UI/Editor/TouchWidgetPopupViews.swift`
  - `Taption/UI/Editor/TimelineSubtitleSegmentVisuals.swift`
- undo/redo focus
  - `Taption/UX/Editor/SubtitleEditHistoryFocusResolver.swift`
  - `Taption/UI/Editor/ContentViewModel.swift`
- Pad / Phone 분리 UI
  - `Taption/UI/Editor/Pad/*`
  - `Taption/UI/Editor/Phone/*`
  - `Taption/Core/Utilities/TaptionOrientationPolicy.swift`
- monetization / ad / premium gating
  - `Taption/Core/Monetization/*`
  - `Taption/UI/Editor/AdMobHomeBannerView.swift`
- export / subtitle overlay geometry
  - `Taption/Core/Export/SubtitleVideoExportRenderer.swift`
  - `Taption/UX/Editor/SubtitleOverlayPresentationMetrics.swift`
  - `Taption/UI/Editor/SubtitleSegmentRenderWindow.swift`
- localization / help seed
  - `Taption/Core/Utilities/AppUILocalization.swift`
  - `Taption/Core/Utilities/AppUIStrings.swift`
  - `Taption/Core/Help/HelpContent.swift`

## 현재 우선순위
1. `docs/planning_queue/ACTION_ITEMS.md` 최상단 `Large-project cut alignment, popup and visible-window performance proof`부터 처리한다. 첫 구현 후보는 visible-window local preview / release-time single commit이다.
2. queue-only 요청이면 코드 구현으로 넘어가지 말고 문서만 갱신한다.
3. 사용자가 요청한 경우 연결된 iPad 재설치/실행으로 현재 dirty worktree를 바로 실기기 proof 한다.
4. release/commit/push 직전에는 최소한 build/install 성공 여부와 dirty 범위를 다시 확인한다.

## 다음 채팅 구현 경계

- 먼저 `01.02.14 (246)`의 실제 대형 프로젝트 로그와 현재 drag preview
  mutation 경로를 다시 측정한다. 측정 전에 blanket SIMD/행렬 전환이나
  광범위한 UI 리팩터링을 시작하지 않는다.
- 드래그 중에는 현재 viewport와 앞뒤 충돌 후보만 별도 preview state로
  표시하고, `ContentViewModel.subtitles`, undo, autosave, 전체 timeline cache를
  매 tick 갱신하지 않는다.
- 스냅/충돌 검색은 전체 UI 재생성이 아니라 정렬 frame-range 배열,
  `SubtitleIndexByIDCache`, cut-candidate cache를 사용한다.
- release 시 전체 문서 기준으로 overwrite/merge/snap 정합성을 한 번 계산하고
  한 번 publish/register/autosave한다. cancel 시 모델 diff는 0이어야 한다.
- Clip Analysis는 확정 cut record를 즉시 저장하되 화면에는 visible window만
  갱신하고, offscreen derived layout과 composition은 bounded batch 또는 완료 시
  갱신한다.
- 우선 owner:
  - `Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
  - `Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
  - `Taption/UX/Release/SubtitleBoundaryDragging.swift`
  - `Taption/UX/Release/SubtitleSegmentMergeProposal.swift`
  - `Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
  - `Taption/UI/Release/SubtitleFrameTrackView.swift`
- 행렬/SIMD는 픽셀·오디오 수치 kernel처럼 측정상 이득이 있는 곳에만 쓴다.
  자막 문서/gesture state는 contiguous array, 정렬 index, dictionary cache,
  visible-window pruning을 우선한다.

## 검증 상태 요약
- 최신 release proof는 `docs/quality_validation/test_result.md`와 `docs/release_notes/RELEASE_v01.02.23.md`를 source of truth로 본다.
- `01.02.23 (255)` TestFlight/install source proof, `01.02.16 (248)` retained simulator proof,
  and retained `01.02.14 (246)` behavior evidence:
  - `git diff --check` PASS
  - `Scripts/validate_version.sh` PASS
  - generic Release iOS build PASS
  - iPad Air 11-inch (M4) simulator FCPXML/project focused tests `21 PASS`,
    removed legacy tests `7 SKIP`, failures `0`
  - iPhone Phone-layout/three-row/playback no-overlap/hamburger/Canvas/X/Exit
    tests `42/42 PASS`; iPad Canvas UI smoke `1/1 PASS`
  - final LoRA hash `c32ba64257a9dc46...`; Python `6/6`, Swift Package `1/1`,
    iPad simulator Swift parity/layout `45/45`, FCPXML manifest pin `4/4` PASS
  - integrated editor focused device logic `121/121 PASS`; source-inspection simulator `50/50 PASS`
  - TestFlight archive/export/upload PASS; App Store Connect `VALID` /
    `INTERNAL_ONLY`, delivery UUID `b1554aaa-d9fe-4fd0-bfad-4e37ac50f2f0`
  - iPad/iPhone installed metadata `01.02.23 (255)` PASS; iPad launch PASS,
    iPhone launch blocked by locked device
  - physical `01.02.23 (255)` editor/keyboard/performance/codec behavior proof is OPEN
  - real boundary-crossing popup 및 full large-project Clip Analysis의 시각/
    성능/SRT overlap-zero proof는 OPEN
- 아래 항목은 유지되는 과거 release/performance reference다.
- `01.00.19 (75)` release prep에서 확인한 증거:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`
  - focused simulator version test
  - generic iOS build
  - Release generic iOS build
  - TestFlight archive / export / upload, App Store Connect `VALID` / `INTERNAL_ONLY`
- 연결된 iPad runtime behavior proof는 `01.00.40 (96)` C125/C126 viewport static text source pruning and high-zoom retained render-window에서 닫았다.
  - changed-feature: `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-changed-feature-20260629T090929Z/`
  - text-visible snap-on: `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-text-visible-final-20260629T090704Z/`
  - install/launch: `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`, `ios/Reports/Logs/device-launch.log`
- 최신 UI regression proof는 `01.00.40 (96)` 빌드 위의 C126/playhead live-projection detachment guard proof다.
  - 핵심 fields: time widget applied width min `108.0`, measured max `100.5`, subtitle preview applied width min `240.0`, subtitle preview measured max `227.5`, applied-below-measured `0/0`, handle-line desync max `0.0px`, grip-line desync max `0.0px`, handle rail violation `0`, idle grip detach `0`, current-session detachment event `0`.
- TestFlight delivery proof는 build `255` 기준이다:
  - archive: `ios/Reports/Archives/Taption-01.02.23-255.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.02.23-255/Taption.ipa`
  - delivery UUID: `b1554aaa-d9fe-4fd0-bfad-4e37ac50f2f0`
- 이전 01.00.13 build 48은 edit-mode 안정성 비교용 과거 reference로 유지한다. active local/device behavior truth는 각 live item의 최신 connected-iPad proof를 따르며, latest TestFlight accepted build는 `01.02.23 (255)`이다.
- build/install/upload proof와 실제 UX behavior proof는 분리한다. 사용자가 keyboard hide, overwrite popup, playback hitch, playhead/editor cursor sync 문제를 새로 보고하면 최신 direct iPad automation/input log와 artifact를 먼저 본다.
- 남은 큰 제품 결정은 paid App Store metadata/privacy/screenshot closeout,
  iPad portrait refinement, iPhone/iPad physical behavior proof다.

## 변경 영향도 분석 규칙

- 제품 코드, 스크립트, 빌드 설정, 프로젝트 저장 형식 또는 사용자 동작을
  바꾸기 전에 변경 영향도를 먼저 보고한다. 문서 전용 LOW 작업은 짧게
  보고할 수 있다.
- 매 작업마다 전체 저장소를 다시 조사하지 않는다. 먼저
  `docs/project_reference/CODEMAP.md`에서 owner를 찾고, 관련 심볼의 정의,
  모든 참조, 호출자·피호출자, 공유 상태, callback·notification·binding,
  관련 테스트와 fixture만 좁게 추적한다. 전체 구조 조사는 owner가 없거나
  아키텍처 책임이 바뀌는 경우에만 확장한다.
- 위험도는 `LOW / MEDIUM / HIGH`로 분류한다.
  - `LOW`: 문구, 문서, 독립 상수처럼 공개 인터페이스와 데이터 흐름이
    변하지 않는 한정 변경.
  - `MEDIUM`: 기존 상태, 사용자 흐름, 여러 owner seam 또는 파일 처리가
    바뀌는 변경.
  - `HIGH`: 프로젝트 저장, 프레임·타임스탬프, 자막 출력 geometry,
    키보드 responder, 동시성·background task, codec route, 공용 상태 또는
    데이터 무결성에 영향을 줄 수 있는 변경.
- `MEDIUM / HIGH`는 구현 전에 실제 파일과 실행 경로, 호환성·성능·데이터
  위험, 검증 계획, 변경하지 않을 영역을 명시한다. `HIGH`는 가능한 한
  동작 변경과 구조 변경을 작은 단계로 분리한다.
- 구현 전 보고 형식:
  - `[변경 영향도 분석]`
  - `작업 목적 / 위험도 / 직접 수정 예정 파일 / 간접 영향 모듈 /
    영향받는 실행 경로 / 호환성 위험 / 성능 위험 / 데이터 위험 /
    검증 계획 / 변경하지 않을 영역`
- 검증은 위험도와 증거 표면에 맞춘다. 기본 반경은 `수정 owner + 직접
  연결 seam`이며, 문서 전용 변경은 build를 요구하지 않는다. 키보드,
  터치, 성능, player/export parity처럼 실제 관찰이 필요한 항목은 build
  PASS만으로 닫지 않는다.
- unit/focused test, generic build, simulator, connected device, runtime
  behavior, archive/export, TestFlight upload/processing은 서로 다른 증거로
  분리해 보고한다. 실행하지 않은 검증은 PASS라고 쓰지 않는다.
- 구현 후에는 실제 수정 파일, 핵심 변경, 확인된 간접 영향, 실행한 검증,
  성능 영향, 남은 위험, 수동 확인 항목을 `[변경 결과]` 형식으로 보고한다.
- 데이터 무결성이나 사용자 결과에 영향을 주는 오류를 조용히 무시하지
  않는다. 진단·rollback cleanup처럼 본 작업을 막으면 안 되는 best-effort
  처리는 이유가 명확할 때만 허용한다.
- 상세 Taption owner·위험·검증 매트릭스는
  `docs/workflow_operations/CHANGE_IMPACT_ANALYSIS.md`를 따른다. 반복 실행은
  `.codex/skills/taption-change-impact-analysis/SKILL.md`를 사용한다.

## 기본 작업 원칙
- 사용자가 명시적으로 다른 지시를 하지 않는 한 한 번에 한 작업만 처리한다.
- 문서 요청이 아니면 설명보다 구현과 검증을 우선한다.
- 사용자에게 보이는 앱 문구는 영어로 유지한다.
- 기능 변화가 있으면 Help, 테스트, 필요한 경우 보고 문서도 같은 배치에서 갱신한다.
- 검색은 `rg`, 편집은 `apply_patch`를 기본으로 한다.
- 현재 명시적 운영 예외에 따라 Dex가 비자명 구현도 직접 수행하고 검증·최종 락인한다.
- 요청을 받으면 먼저 작업 크기에 맞는 최소 규율을 고른다. 단건 수정은 좁은 구현 루프, 원인 미상 버그는 `재현 -> 3가설 -> 가장 싼 구분 실험`, 다중트랙 작업은 `docs/planning_queue/ACTION_ITEMS.md` 또는 active handoff 기준의 증거 게이트를 사용한다.
- 추측보다 증거를 우선한다.
  - gesture / timeline / touch 문제는 스냅샷만으로 끝내지 않는다.
  - 검증 게이트는 cheapest-first로 연다. diff 확인, 정적 점검, focused test, build, device proof 순으로 필요한 단계까지만 확장한다.
  - 기본 검증은 수정 owner와 인접 영향 경로의 unit/build/log 증거까지만 잡고, broad simulator regression은 사용자 요청 시에만 확장한다.
  - 가능한 한 unit/build/log/local fixture 증거를 먼저 쌓고, 실기기 미연결일 때만 simulator를 사용한다.
  - 연결된 iPad 증거는 사용자가 요청했거나 실제 기기 검증이 작업 범위일 때만 쓴다.
- UI, interaction, artifact 계열 수정은 패치 후 실제 관찰 경로에서 한 번 더 본다. screenshot, simulator, connected iPad 중 작업 범위에 맞는 가장 좁은 환경으로 다시 확인한다.
- closeout은 결론 우선으로 작성한다. 요청 범위 안에 남은 필수 작업이 있으면 끝내기 전에 수행하고, 정말 남겨야 할 경우에는 왜 이번 턴에서 닫지 않았는지 근거를 적는다.

## 빠른 owner 지도
- 앱 진입
  - `Taption/TaptionApp.swift`
  - `Taption/ContentView.swift`
- 상태 / 편집 로직 중심
  - `Taption/UI/Editor/ContentViewModel.swift`
- 에디터 레이아웃 / 포커스
  - `Taption/UI/Editor/EditorCanvasView.swift`
  - `Taption/UX/Editor/EditorWidgetLayout.swift`
- 타임라인 / 플레이헤드 / 웨이브폼 / 세그먼트
  - `Taption/UI/Editor/VideoTimelinePanels.swift`
  - `Taption/UI/Editor/TimelineViewportCanvas.swift`
  - `Taption/UX/Editor/TimelineViewportState.swift`
  - `Taption/UX/Editor/PlayheadVisualState.swift`
- 터치위젯
  - `Taption/UI/Editor/TimelineTrackpadView.swift`
  - `Taption/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - `Taption/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
- Pad / Phone UI split
  - `Taption/UI/Editor/Pad/*`
  - `Taption/UI/Editor/Phone/*`
- orientation
  - `Taption/Core/Utilities/TaptionOrientationPolicy.swift`
- import
  - `Taption/Core/Files/PairedFileResolver.swift`
- 음성 입력
  - `Taption/Core/Speech/*`
  - `Taption/UI/Editor/ContentViewModel.swift`
- export / monetization / localization
  - `Taption/Core/Export/SubtitleVideoExportRenderer.swift`
  - `Taption/Core/Monetization/*`
  - `Taption/Core/Utilities/AppUILocalization.swift`
  - `Taption/Core/Utilities/AppUIStrings.swift`

## 검증 기본 명령
- 로컬 fixture 확인
```bash
cd ios && Scripts/check_local_fixtures.sh
```
- generic iOS build
```bash
cd ios && Scripts/build_simulator.sh
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```
- 시뮬레이터 검증은 실기기가 없거나 실기기 검증이 불가한 경우에만 실행
- 시뮬레이터 전체 기능 테스트는 사용자 요청이 있을 때만 실행
- 평소에는 수정 범위와 직접 영향 경로를 겨냥한 최소 테스트만 실행
```bash
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
cd ios && Scripts/capture_simulator_snapshot.sh
```
- 연결된 iPad 설치
```bash
cd ios && Scripts/list_test_devices.sh
cd ios && Scripts/install_connected_device.sh
```
- morning report 갱신
```bash
cd ios && Scripts/write_morning_report.sh
```

## 산출물 경로
- 로그: `Reports/Logs/`
- 스냅샷: `Reports/Snapshots/`
- 최신 보고: `Reports/Morning/latest.md`
- 로컬 fixture 보고: `Reports/LocalFixtures/latest.md`
- 앱 내부 temp 디버그 로그 / export 임시파일 / voice 임시파일: system temp 아래 `TaptionTemporaryWorkspace/`
- legacy/internal 저장 광고 simulator proof 로그 기본 경로: `/tmp/taption-save-ad-check.jsonl`

## 문서 역할

모든 개발 문서(AGENTS.md 제외)는 `docs/`에 있다. 기본 진입 순서는 아래처럼
짧게 유지한다:

1. `docs/planning_queue/ACTION_ITEMS.md`: 유일한 live 실행계획.
2. `docs/project_reference/term_mapping.md`: 사용자 용어와 owner 파일 매핑.
3. `docs/project_reference/CODEMAP.md`: 가장 가까운 owner 파일 확인.
4. `docs/quality_validation/VALIDATION.md`: 수정 범위별 최소 검증.
5. `docs/quality_validation/test_result.md`: 최신 snapshot만 확인.
6. `docs/workflow_operations/HANDOFF.md`: 새 채팅/closeout continuity가 필요할 때만 확인.

그 외 문서는 reference/proof/policy/archive다. 긴 원본 snapshot은
`docs/archive_legacy/live_doc_full_snapshots_20260628/`에 보관되어 있으며,
현재 코드/active docs와 충돌하면 항상 현재 코드와 `ACTION_ITEMS.md`가 우선이다.

---

## AI Vibe Coding Guidelines (AI 바이브코딩 가이드라인)

1. **계획 수립 우선 (Plan First)**:
   - 코드를 단 한 줄이라도 작성하기 전, 반드시 구현 방향과 변경 범위를 담은 간단한 계획을 작성하고 확인을 받으십시오. NLE/장기 작업 계획은 `docs/planning_queue/ACTION_ITEMS.md` 또는 active handoff에 기록합니다.
2. **점진적 소단위 개발 (Small Increments)**:
   - 큰 작업을 한 번에 구현하지 말고, 추적하기 쉽도록 작은 커밋 단위로 쪼개어 단계적으로 개발하고 검증하십시오.
3. **독립성 및 철저한 검증 (Strict Validation)**:
   - 생성된 코드를 맹신하지 마십시오. 작업 후 빌드 성공뿐만 아니라, 관련 unit test 실행 및 playhead/scrubbing 등의 기능적 smoke test를 반드시 돌려 정상 작동함을 입증하십시오.
4. **로그 가시성 제한 (Log & Output Control)**:
   - 툴이 실행하는 커밋, 푸쉬, 빌드, 테스트 명령들의 상세 출력을 최소화하십시오. (예: `vite build` 시 `--logLevel error` 추가, Xcode 빌드/테스트는 `Scripts/lib/xcode_logging.sh` 기반 wrapper 또는 `-quiet`를 기본으로 쓰고 성공 시 전체 로그를 흘리지 않는다). LLM 컨텍스트 토큰 소모를 방지하여 토큰 예산을 절약해야 합니다.
5. **둠 루프 방지 (Revert & Reset)**:
   - 에러 해결에 실패하는 챗 사이클이 3번 이상 반복되면("둠 루프"), 강제로 마지막 정상 커밋/상태로 롤백하고 에러 상태를 객관적으로 분석하여 접근 방식을 전환하십시오.
6. **작업 크기별 최소 규율 선택 (Smallest Discipline First)**:
   - 모든 요청에 같은 무게의 절차를 적용하지 마십시오. file-scoped review면 file-scoped review만, 단건 수정이면 단건 수정 루프만, 원인 미상 버그면 디버깅 루프만 적용하십시오.
7. **원인 미상 버그는 가설 경쟁으로 푼다 (Hypothesis-Driven Debugging)**:
   - 재현 전에 수정하지 마십시오. 최소 세 가지 경쟁 가설을 적고, 각 가설을 가장 싸게 구분할 수 있는 측정부터 실행하십시오. 맞는 단서뿐 아니라 틀린 단서도 남겨 전체 인과 사슬을 설명해야 합니다.
8. **장시간 / 다중트랙 작업은 증거 게이트를 둔다 (Evidence Checkpoints)**:
   - planning/review/refactor가 두 갈래 이상으로 병렬 진행되거나 owner가 장시간 자율 수행을 기대하는 작업은 `docs/planning_queue/ACTION_ITEMS.md` 또는 active handoff 파일에 현재 증거, 남은 리스크, 다음 검증 게이트를 짧게 유지하십시오.
9. **완료 보고는 결론 우선 (Conclusion First Closeout)**:
   - owner 질문에 대한 결론이나 완료 상태를 먼저 말하십시오. 아직 요청 범위 안에 남아 있는 일을 막연한 “다음에 할 것”으로 미루지 마십시오. 검증을 생략했다면 무엇을 왜 생략했는지 명시하십시오.

---

## Token Minimization Guidelines (토큰 최소화 가이드라인)

토큰 소모를 최소화하여 컨텍스트 예산을 절약하고 모델의 추론 속도 및 정확도를 극대화하기 위해 다음 규칙을 반드시 준수한다:

1. **최소 단위 코드 읽기 및 검색 (Targeted Code Inspection)**:
   - 파일 전체를 읽지 마라. `grep_search` 등을 사용하여 작업 영역의 라인 번호를 식별한 후, `view_file` 호출 시 `StartLine`과 `EndLine`을 지정하여 필요한 부분만 좁게 읽는다.
   - 불필요하게 긴 파일은 context window를 조기에 가득 채우므로, 분석에 필수적인 함수/클래스 범위만 타겟으로 쿼리한다.
2. **출력 로그 가시성 및 레벨 극대화 제한 (Strict Output Control)**:
   - 빌드, 테스트, 컴파일러 경고 등 모든 터미널 출력은 최소한으로 제어한다.
     - 예: Xcode 빌드 시 `Scripts/lib/xcode_logging.sh` wrapper 또는 `xcodebuild -quiet`를 사용하고, 성공 시에는 로그 파일 경로만 남기고 실패 시 마지막 에러 관련 줄만 tail 한다.
     - 예: `git status`는 `--short` 옵션을 기본으로 사용하고, `git diff`는 `--stat`으로 먼저 전체 수정을 요약 확인한 뒤 필요한 파일에 대해서만 diff를 부분 조회한다.
     - 예: web 빌드 시 `--logLevel error` 등을 사용해 long log 유입을 완전히 차단한다.
3. **파일 단위 부분 치환 적용 (Replace Content Chunking)**:
   - 코드 수정 시 `write_to_file`로 파일 전체를 덮어쓰는 행위는 극도로 토큰 비효율적이다.
   - 단일 contiguous 변경 시 `replace_file_content`를, 여러 non-contiguous 변경 시 `multi_replace_file_content`를 활용하여 수정하려는 타겟 라인만을 정확하게 조준하여 치환한다.
4. **컨텍스트 캐싱 최적화 (Prompt Caching Optimization)**:
   - 시스템 프롬프트, 도구 사양, `AGENTS.md`와 같이 변경되지 않는 정적 참조 자료는 채팅 세션 최상단(Static Prefix)에 위치하게 하며, 잦은 내용 변경을 최소화하여 프롬프트 캐싱(Prompt Caching) 혜택을 극대화한다.
   - 컨텍스트 캐싱이 끊어지지 않도록, 매 턴마다 불필요하게 프롬프트 구조나 문서를 뒤흔들지 않는다.
5. **불필요한 폴링 루프 금지 (No Polling or Loops)**:
   - 비동기로 실행 중인 작업의 완료 여부를 확인하기 위해 `manage_task`의 `status`를 루프나 타이머로 반복 호출하지 마라.
   - 백그라운드 태스크나 서브에이전트가 종료되면 시스템이 자동으로 이벤트를 발생시키므로, 작업을 걸어둔 뒤에는 툴 호출을 중단하고 대기하여 불필요한 대화 턴(turn)과 컨텍스트 누적을 원천 차단한다.
6. **서브에이전트 컨텍스트 격리 (Context Isolation with Sub-agents)**:
   - 대규모 리팩토링이나 복잡한 구조 분석 등 많은 컨텍스트를 소모하는 독립적인 연구 작업은 `invoke_subagent`를 통해 `research` 서브에이전트에 격리하여 수행한다.
   - 서브에이전트가 완료되면 핵심 요약본(Summary)과 결과물만을 메인 채팅에 복귀시켜 메인 컨텍스트가 방대해지는 것을 방지한다.

---

## 새 채팅에서 이렇게 행동하면 된다
- 이 파일만 보고 현재 브랜치와 dirty worktree를 확인한다.
- `docs/handoff/README.md`에서 운영 상태를 확인한다. KPD 지원이 필요한 경우에만
  `dex_agent_status.sh`를 한 번 실행한 뒤 `cpd_delegate.sh` one-shot을 사용한다.
  heartbeat, outbox poller, watcher, 별도 작업 또는 중복 KPD 자동 위임을
  시작하지 않는다.
- 외부 agent harness 아이디어를 적용할 때는 `docs/workflow_operations/AGENT_HARNESS.md`의 source boundary와 completion contract를 먼저 확인한다.
- 요청 종류에 맞는 최소 규율을 먼저 정한다. 원인 미상 버그는 재현과 경쟁 가설부터, 단건 구현은 좁은 루프부터, 장시간/다중트랙 작업은 `docs/planning_queue/ACTION_ITEMS.md` 또는 active handoff 증거 게이트부터 시작한다.
- 그다음 `docs/planning_queue/ACTION_ITEMS.md` 최상단 item의 `Dex 확인`을 먼저 읽고 실행 범위를 고정한다.
  과거 외부-agent 승인 필드는 현재 실행 조건에서 제외한다.
- 상세 구조와 디렉토리 지도는 `docs/project_reference/PROJECT_STRUCTURE.md`와 `docs/README.md`를 참고한다.
- 사용자가 말하는 일상 용어와 코드 간의 정확한 매칭을 위해 항상 `docs/project_reference/term_mapping.md`를 먼저 참고한다.
- 사용자의 최신 요청과 가장 가까운 owner 파일만 좁게 읽는다.
- 관련 없는 과거 handoff 문서를 먼저 훑느라 시간을 쓰지 않는다.
- `docs/archive_legacy/` 아래 문서는 오래된 아카이브이므로 정말 필요할 때만 마지막 순위로 참고한다.
- 구현 후 가장 작은 증거를 만들고, 필요한 경우에만 범위를 넓힌다.

## 유지 규칙
- 현재 브랜치, 최근 체크포인트, live queue, 검증 상태가 바뀌면 이 파일을 같은 배치에서 갱신한다.
- 사용자가 새로운 용어를 정의하거나 매핑이 변경될 경우 `docs/project_reference/term_mapping.md`와 함께 이 파일을 갱신한다. 또한, 개발 업무 진행 중 추가로 식별되거나 정의가 필요한 용어(모호한 명칭, 기능 명칭 등)가 발견되면 `docs/project_reference/term_mapping.md`에 자동으로 추가 등록하고, 등록 사실을 사용자에게 보고하며 피드백을 요청한다.
- 새 채팅이 `AGENTS.md` 하나만으로도 시작 가능해야 한다.
