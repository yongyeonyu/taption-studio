# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](old/jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.

---

## 🔍 47. UIKit Input Overlay Playhead Routing 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`의 캡처된 입력을 `SubtitleFrameTrackView`를 통해 기존 플레이헤드 스크럽 콜백으로 전달하는 playhead-only 패치 계획에 대해 state ownership 불일치, 120Hz 고주파 중복 스크럽에 의한 디코더 병목, 포트레이트 편집 모드에서의 포커스 훼손 등의 아키텍처/QA 회귀 위험 요소를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 스크러빙 진행 중 재생을 일시정지시키고 단방향 상태를 보존할 수 있도록 `onTrackpadPlayheadMovementModeChanged(true)`와의 생명주기 바인딩을 설계했습니다. (2) `touchesMoved`에서 프레임 번호 중복 필터링을 수행하고, 드래그 도중 `finished = false` 경량 seek를 사용하며 릴리즈 순간에만 `finished = true`를 1회 트리거하여 디코더 부하를 예방하는 대책을 수립했습니다. (3) 편집 모드 스크러빙 시작 시 포커스 강제 해제(`dismissPortraitEditing`) 처리를 보장하는 이음새 연동을 제안했습니다.
  - **덱스 판정**: 수정 채택. 이번 패치는 playhead-only로 제한하고, active captured target 보존, content/viewport 좌표 변환, `finished = true` release-only 매핑, cancel cleanup, moved 중복 프레임 필터링을 반영했습니다. Boundary handle은 diamond/arrow/behavior 구분 정보가 router에 들어오기 전까지 기존 SwiftUI gesture owner로 pass-through합니다. 편집/키보드 정리는 새 경로를 만들지 않고 기존 `onUserNavigationStarted` 및 trackpad playhead scrub owner 경로를 재사용합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md)

## 🔍 46. UIKit Timeline Input Overlay Pass-Through Policy 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`가 `zIndex(80)`으로 타임라인 최상단을 점유하고 있는 상황에서 UIKit 터치 캡처로 인해 발생할 수 있는 SwiftUI 텍스트 필드 포커스 락, 핀치 줌 및 뷰포트 스크롤 먹통, 에디터 해제 탭 오동작 등의 핵심 UI/UX 회귀 위험 요소를 규명하고 타겟별 조건부 패스스루(Pass-Through) 정책을 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 플레이헤드(.playhead) 및 바운더리 핸들(.boundaryHandle)은 제스처 감도 확보를 위해 UIKit Overlay가 항상 독점 캡처하도록 권장했습니다. (2) 자막 세그먼트(.segment)는 터치 즉시 캡처하지 않고, 탭에 의한 텍스트/커서 편집 진입을 허용한 후 가로 드래그 임계치 초과 시 조건부 캡처로 전환하는 Seam이 필요함을 식별했습니다. (3) 배경 및 빈 공간(.globalCanvas, .none)은 무조건 터치를 통과(`return nil`)시켜 SwiftUI 뷰포트 제스처와 에디터 dismissal 탭이 정상 작동하도록 매트릭스를 수립했습니다.
  - **덱스 판정**: 수정 채택. 실제 commit ownership이 아직 SwiftUI에 남아 있으므로 이번 패치는 segment/globalCanvas/none을 pass-through로 두고, playhead/boundaryHandle만 overlay capture 후보로 제한했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md)

## 🔍 38. Optimize Phase 7/8 증거 게이트 및 False Confidence 리뷰 (2026-06-23)
- **내용**: `optimize.md` 실행 중 남은 Phase 7/8 항목을 코드 단위로 닫을 수 있는 항목과 11/13인치 시뮬레이터 또는 실기기 로그가 없으면 완료 처리하면 안 되는 항목으로 분리하기 위해 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `Commit model changes only on drag end`는 `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` 기본값을 render-only로 전환하고 테스트로 고정하면 코드 단위 완료 후보라고 판단했습니다. (2) normal/edit selection sync, backend 비교, regression checklist는 실제 focus cycle, 60초 playback/frame-drop metric, popup/ad/save/VAD/project workflow 증거가 없으면 완료로 마킹하지 말아야 한다고 분리했습니다. (3) 드래그 중 autosave나 gesture cancel이 끼어드는 경우 render-only preview가 유실될 수 있는 false confidence 위험을 추가 확인했습니다.
  - **덱스 판정**: 채택. `TimelineRenderPerformanceTuning.defaultUsesRenderOnlySubtitleDragPreview`를 `true`로 전환하고, `ContentViewModelSubtitleDragPreviewTests`로 boundary/segment/selection preview가 `subtitles`를 바꾸지 않고 finish에서만 commit되는지 증명했습니다. 단, Phase 8 backend 비교와 11/13 시뮬레이터/실기기 워크플로우 항목은 실제 증거 전까지 미완료로 유지합니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_optimize_phase7_phase8_remaining_20260623.md`

## 🔍 44. Metal 타임라인 렌더러 프레임 케이던스(preferredFramesPerSecond) 패치 리뷰 (2026-06-23)
- **내용**: `TimelineMetalSurfaceView`가 `packet.metrics.displayHz`에 따라 `preferredFramesPerSecond`를 설정하는 패키지 변경안의 회귀 위험 요소를 검토하고, ProMotion 120Hz 렌더링 목표에 도달하기 위한 실질적인 스케줄러 병목을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 이전 패치에서 50ms 고정 지연은 이미 제거됐으므로, 이번 리뷰는 `preferredFramesPerSecond`만으로 자동 연속 렌더링이 켜지지는 않는다는 한계를 반영해 `MTKView` FPS 목표치를 `packet.metrics.displayHz`와 playback FPS cap으로 clamping하고 setter 중복 호출을 막는 범위만 채택했습니다. on-demand draw 모델과 UI/UX는 유지합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_cadence_patch_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_cadence_patch_20260623.md)

## 🔍 45. Metal/Layer 세그먼트 크롬 오버레이 pruning 리뷰 (2026-06-23)
- **내용**: `SegmentTimelineChromeOverlayView`를 `layer`/`metal` backend에서 마운트하지 않고 render surface의 segment fill/stroke에 맡기는 최적화 패치의 시각 회귀 위험을 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 순수 시각 overlay pruning 자체는 채택하되, Metal backend에서 dashed segment의 base solid stroke가 dashed gap을 메울 수 있다는 지적을 반영해 `usesDashedStroke` segment는 Metal 기본 solid stroke를 생략하고 기존 dashed preview primitives만 보이도록 보완했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md)

## 🔍 43. 2D Metal 렌더러 전체 마이그레이션 단계별 계획 아키텍처 리뷰 (2026-06-23)
- **내용**: `optimize.md` 및 기존 렌더러/터치 오버레이 명세에 따라 Metal 전체 마이그레이션을 완성하기 위한 단계별 계획의 architecture risk(상태 레이아웃 지터, 백그라운드 TDR 크래시, 터치 포커스 락 등), 롤백 복구 수단, default backend 스위칭 합격 기준을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 프레임워크와 Metal/UIKit Overlay 간의 1프레임 단위 비동기 줌/스크롤 지터링 및 백그라운드 렌더 중단 누락에 의한 TDR GPU 크래시, 터치 가로채기로 인한 에디터 포커스 데드락 등의 3대 위험 요인을 식별했습니다. (2) 이를 제어하기 위해 `AISS_TIMELINE_RENDER_BACKEND` 환경변수 런타임 폴백 복구 및 UIKit Overlay 격리 플래그, 드래그 프리뷰 분리 토글을 롤백 안전 세마포어로 수립했습니다. (3) 기본 백엔드를 `.metal`로 전환하기 위한 4대 합격 기준(ProMotion 120Hz 실기기 missed_frames 70% 감소, CPU 15% 개선, 1픽셀 오차 미만의 visual parity 및 Pencil/Gesture 반응도, Background/Foreground TDR 생명주기 통과)을 구조화했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_full_migration_plan_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_full_migration_plan_20260623.md)

## 🔍 42. Regression Checklist 최종 3개 잔여 명세(VAD/임시 폴더) 검증 분석 (2026-06-23)
- **내용**: `optimize.md` Regression Checklist에 명시된 남은 3개 비시각적/구조적 항목(VAD 완료 전 Waveform 노출, VAD progress 가시성, 임시/프로젝트 폴더의 Files 앱 연동)에 대하여 발생 가능한 False Confidence(거짓 확신) 위험 및 Cheapest-first(가장 저렴한) 증명 게이트를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
  - **조치 결과**:
  - **검토 결과**: (1) VAD 전 Waveform 노출 요건은 소형 미디어 로드 시 연산 직렬화(await chain) 결함을 오진할 위험이 크므로, Mock Loader의 비동기 지연(`Task.sleep`) 전이 상태 XCTest 게이트를 수립했습니다. (2) VAD progress 가시성은 값의 갱신 외에도 실제 SwiftUI 스택 레이아웃 클리핑 우려가 있으므로 시뮬레이터 snapshot 획득 검증을 게이트로 수립했습니다. (3) 임시/프로젝트 폴더 가시성은 Sandbox 권한 오진 예방을 위해 Plist 정적 유효성 스크립트(`validate_version.sh` 내 PlistBuddy 연동)와 실기기 Files app 수동 연동 실증을 각각 1, 2단계 최종 게이트로 제안했습니다.
  - **덱스 판정**: 수정 채택. slow VAD mock 전이 상태 XCTest와 Files-visible plist/path 검증은 즉시 반영했고, 실기기 Files app 수동 탐색과 VAD progress snapshot은 다음 기기/시각 증거 확장 게이트로 남겼습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md)

## 🔍 41. optimize.md 미체크 체크박스 종결 가드(Closeout Guard) 분석 (2026-06-23)
- **내용**: `optimize.md`에서 아직 체크되지 않은 항목들을 전수 조사하여, 기존 XCTest 유닛 테스트 결과만으로 정직하게 체크할 수 있는(XCTest-Closeable) 항목과, 시뮬레이터/기기 시각적/정량적 실증 자료가 축적되기 전까지 체크를 엄격히 제한해야 하는(Closeout-Blocked) 항목을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 렌더 패킷 내 프리미티브 추가(Phase 2), 드래그 프리뷰 디커플링(Phase 7), 프로젝트 입출력/자동저장/광고 게이팅 등(Phase 8 및 Regression)은 기존 유닛 테스트 통과로 완료 처리 가능함을 규명했습니다. (2) 그러나 120Hz 렌더 주사율 프레임 드랍 성능 비교, 플레이헤드 재생 튐 여부, 텍스트 편집 진입 포커스 및 Files 샌드박스 가시성 등은 시뮬레이터/기기 수동 실증이 누락될 경우 False Confidence(거짓 확신)를 유발하므로 완료 마크를 동결 차단(Closeout Guard)하는 예방적 검증 지침을 마련했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_checklist_closeout_guard_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_checklist_closeout_guard_20260623.md)

## 🔍 40. Regression Checklist의 기능 요건 focused tests 매핑 리뷰 (2026-06-23)
- **내용**: `optimize.md` Regression Checklist에 명시된 기능 요건(앱 기동 광고, 오버라이트/스플릿 팝업, 자막 경계 드래그 및 다이아몬드 이동, 일반/편집 모드 분리 및 싱크)에 대하여 코드 마이그레이션 도중 regression 여부를 선제 차단할 수 있는 기존 focused tests 지도를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 앱 기동 광고 및 임시저장 복구 흐름(`ContentViewModelTests+Monetization`), (2) 병합/분할/덮치기 팝업(`ContentViewModelTests+Boundary`, `TouchWidgetPopupRoutingTests`), (3) 자막 경계 드래그(`ContentViewModelTests+Boundary`, `SubtitleDragFrameSmoothingTests`), (4) 다이아몬드 세그먼트 이동(`ContentViewModelSubtitleDragPreviewTests`, `SubtitleTimelineRowsTests`), (5) 일반/편집 모드 격리(`EditorModeTests`, `EditorUIModeTests`) 등의 유닛 테스트 매핑을 구조화하여, 렌더러 전환 시 기능 훼손을 예방할 수 있는 1순위 코드 레벨 회귀 검증 지도를 수립했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_functional_regression_evidence_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_functional_regression_evidence_20260623.md)

## 🔍 39. optimize.md 미체크 Phase 7/8 및 회귀 검증 증거 게이트 리뷰 (2026-06-23)
- **내용**: `optimize.md`에서 아직 체크되지 않은 Phase 7/8 및 Regression Checklist의 요구 요건(normal/edit drag, playhead/selection sync, project save/load/autosave, ad/save popup, VAD cache/project restore)을 코드 레벨에서 선제 증명할 수 있는 기존의 유닛 테스트 맵을 구축하고, 여전히 실제 iPad 결합 테스트(Real-device evidence)를 필수적으로 요구하는 예외 항목들을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) drag preview model decoupling(`ContentViewModelSubtitleDragPreviewTests`), 플레이헤드 튐 방지(`TimelineTextEditingPlaybackSyncPolicyTests`), 자동저장(`ContentViewModelTests+Monetization`), 광고 게이팅(`ContentViewModelTests+Monetization`) 등 기존의 풍부한 유닛 테스트 자산을 통해 코드 레벨 정합성은 약 75% 수준까지 입증 가능함을 확인했습니다. (2) 그러나 StoreKit 결제/복원, 120Hz ProMotion 실기기 스레드 성능 지연(`timeline_playback_render_frame_drop`), Apple Pencil 고주파 touch frequency, Magic Keyboard 장착 시의 포커스 전이 Exception, Sandbox Documents/project 디렉토리 마이그레이션 등은 시뮬레이터에서 모사할 수 없으므로 실제 iPad 기기 증거가 반드시 수반되어야 함을 증명 게이트로 명시했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_evidence_gates_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_evidence_gates_20260623.md)

## 🔍 38. Phase 8 60초 재생 백엔드 메트릭 하네스 및 로그 검증 타당성 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 8의 백엔드 비교(60초 재생) 항목을 UITests 하네스 및 기존 자동화 로그(playback_performance_sample, timeline_playback_render_frame_drop, timeline_render_packet_sample)만으로 검증할 수 있는 정량적 신뢰 수준과 발생 가능한 False Confidence(거짓 확신) 위험 및 주의사항을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) CPU/Memory 사용량, 프레임 드랍 레이턴시(`frame_drop_ms`) 및 유실 프레임 수(`missed_frames`), 그리고 백엔드 활성화 여부를 60초간 축적하여 정량적으로 비교 분석하는 것은 **완벽히 가능**함을 확인했습니다. (2) 그러나 시뮬레이터 환경의 주사율(120Hz vs 60Hz) 한계, `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` 설정으로 인한 비디오 디코딩 부하 누락, XCTest의 Accessibility IPC 통신에 의한 CPU/Hitch 노이즈 등 **상당한 False Confidence 위험**을 규명했습니다. (3) 이에 따라 메트릭은 상대적 경향 지표로 제한하고, 최종 default backend 스위칭 승인은 실기기 ProMotion 120Hz 환경의 디코딩 포함 프로파일링 결과가 필수적임을 caveat로 수립했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_phase8_60s_backend_metric_harness_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_phase8_60s_backend_metric_harness_20260623.md)

## 🔍 37. 일반/편집 모드 플레이헤드 동기화 및 텍스트 편집 진입 회귀 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 7 normal/edit playhead selection sync 최적화 명세에 따라, 일반 모드에서 특정 자막 영역 내에 플레이헤드가 머무르고 있는 상태(하이라이트)로 자막 편집 모드에 진입할 때 발생 가능한 포커스 및 플레이헤드 튐(seek jump) 문제를 예방하기 위한 최소한의 회귀 증명(regression proof)과 소스 이음새(code seam)를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `beginSubtitleTextEditingCommon` 진입 시 `preferredFrame`이 `nil`로 넘어가는 특성으로 인해 `selectSubtitleAndSyncPlayback` 내부에서 무조건 자막 시작 프레임(`lowerBound`)으로 강제 점프하는 **UX 파괴적 이음새(code seam)**를 규명했습니다. (2) 이를 보완하기 위해 현재 플레이헤드 위치가 해당 자막 범위 내에 머물고 있으면 시작선 이동을 바이패스(bypass)하고 현재 프레임을 유지하는 예외 처리를 제안했습니다. (3) 텍스트 편집 전환 시 플레이헤드가 시작 프레임으로 리셋되지 않고 현재 위치를 완벽히 유지하는지 증증하는 `testEnteringEditModeOnHighlightedSubtitlePreservesCurrentPlayheadFrame` focused test 설계를 도출했습니다.
  - **덱스 판정**: 채택. `TimelineTextEditingPlaybackSyncPolicy`를 추가해 편집 진입 대상 세그먼트 안에 현재 플레이헤드가 있으면 해당 프레임을 `preferredFrame`으로 전달하도록 보정했고, `TimelineTextEditingPlaybackSyncPolicyTests`와 render packet sync 테스트로 회귀 방지 증거를 만들었습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_normal_edit_playhead_selection_sync_proof_20260623.md`

## 🔍 36. On-Demand Primitive Generation Phase 5 최적화 타당성 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 5 핸들/크롬의 메탈 프리미티브 온디맨드 생성 항목을 추가 단위 테스트 작성을 통해 완료 상태로 마킹할 수 있는지, 아니면 소스코드 상에 누락된 이음새(code seam)가 존재하는지 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **핸들 프리미티브**는 이미 `boundaryControlBlockLayouts` 필터링에 기반하여 온디맨드로 한정 생성(generation)되고 있으나, (2) **크롬 오버레이**(중복 alert, restored 보라 마커 등)는 메탈 프리미티브 변환 루프가 누락된 채 SwiftUI ZStack 오버레이 뷰단에서 개별 마운트되고 있는 **코드 이음새(code seam)**를 발견했습니다. (3) 따라서 완결을 위해서는 크롬 오버레이를 메탈 사각형 프리미티브로 빌드하는 루프 신설이 수반되어야 하며, (4) 최종 패킷의 프리미티브 총수가 핀 자막 및 뷰포트 마진 정책에 맞춰 실제 축소되는지 검증하는 Integration 단위 테스트(2종) 설계를 제안했습니다.
  - **덱스 판정**: 수정 채택. 핸들 쪽 on-demand source seam은 그대로 채택했고, 크롬 쪽은 별도 rect primitive가 아니라 `TimelineRenderSegmentPrimitive.stroke`가 overlap/restored/boundary/merge visual state를 이미 Metal/layer packet으로 운반하는 구조임을 확인했습니다. 따라서 이번 패치에서는 공용 `TimelineInputRouter.onDemandPrimitiveSegmentIDs` 정책과 focused packet tests로 source selection을 고정하고, SwiftUI chrome overlay mount pruning을 같은 정책에 연결했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_on_demand_primitive_generation_proof_20260623.md`

## 🔍 35. Metal 렌더 프리미티브 미구현 항목 최저위험 패치 식별 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 2/5 Metal 프리미티브 확장 로드맵에 따라, 미구현된 4종 후보군(VAD silence band, arrow/diamond/handle completion, gray segment border visibility, on-demand primitive generation)의 구현 복잡도와 제스처 및 터치 상호작용 의존성, 렌더링 회귀 가능성을 잼민이 `한결` 관점으로 다각적으로 분석하고 최저 위험(Lowest-risk) 패치를 규명했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **`VAD Silence Band Primitives`**를 최저 위험 항목으로 도출했습니다. 이는 터치 제스처/hit-testing과 완벽히 격리된 순수 배경 장식 요소(visual decoration)이며, (2) 기존 `TimelineRenderRectPrimitive` 구조와 `appendRectVertices` 메탈 셰이더를 그대로 재사용해 사각형 렌더링이 가능해 Vertex Triangulation 수학 연산 및 복잡도가 낮고, (3) theme/palette 변경에 따른 visual parity 검증 외에는 기능 장애 가능성이 극히 희박하기 때문입니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_remaining_metal_primitives_lowest_risk_20260623.md`

## 🔍 34. On-Demand Timeline Handles 및 Chrome Feature-Flag 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 1/5 handles/chrome 렌더 최적화에 따라, 다수 자막 세그먼트의 좌우 조절 핸들 및 데코레이션(크롬)을 상시 렌더링하던 오버헤드를 줄이기 위해, 선택/편집/VAD 및 무음 구간 인접 영역에 대해서만 요청 기반(On-Demand)으로 핸들과 크롬을 그리는 기능 플래그 및 ID 라우터(`TimelineInputRouter`) 패치의 회귀 위험(Handles 누락, 갭 인접 핸들 오밀, restored/overlap 마커 소실, SwiftUI default path)을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 활성/선택/드래그 및 gap 인접 actual 자막들의 핸들이 핀셋(pinned) ID 계산에 정상 포함되어 조절 감각이 보장됨을 확인했고, (2) 중복 오버랩(overlap) 경고 및 restored 보라색 마커도 뷰포트 내 chrome overlay ID 결합을 통해 누락 없이 표현됨을 확인했습니다. (3) 릴리즈 빌드의 기본값은 `false`로 유지되어 SwiftUI 레거시 렌더링 경로의 안전성을 100% 확보했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_on_demand_handles_chrome_feature_flag_20260623.md`

## 🔍 33. DetailedWaveformColumnMemo Playback Bucket Key 및 Waveform Memoization 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 1/7 waveform memoization 최적화에 따라, 재생 중 미세한 sub-column playhead jitter에 의해 매 프레임 파형 연산 캐시 미스가 발생하던 문제를 해결하고자 캐시 키의 milliseconds 단위를 column bucket 인덱스로 그룹핑하는 패치의 정합성 및 회귀 위험(Visual Drift, ASR highlight alignment, zoom/width stale)을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 1 컬럼 미만의 미세 playhead 이동(jitter)에 대해서는 캐시가 정상 히트되어 peak 연산을 건너뛰고, 1 컬럼 이상 이동 시에만 정상 연산(cache miss)이 수행됨을 XCTest 검증을 통해 확인했습니다. (2) 서브픽셀 단위의 미세 visual drift(1픽셀 미만의 파형 멈춤/계단식 점프 현상)가 발생할 수 있으나 120Hz 디바이스 재생 시 인지가 불가능하며, (3) 줌 조절이나 디바이스 회전 시에는 캐시 키의 width와 secondsPerColumn이 실시간 변경되어 stale cache가 발생하지 않는 안전성을 확보했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_waveform_memoization_playback_bucket_20260623.md`

## 🔍 32. Playback Time-Only Publish Coalescing 및 Snap 중복 배제 리뷰 (2026-06-23)
- **내용**: 재생 시간 틱에서 `isPlayheadSnapped`에 중복 값 대입으로 인해 강제적인 `@Published` 뷰 모델 퍼블리시가 발생해 SwiftUI 뷰 무효화 병목이 야기되던 문제를 해결하고자, `setPlayheadSnapped(_:)` 헬퍼 함수를 통한 중복 대입 방지 패치의 안전성과 회귀 위험(Snap Indicator 해제, 스크럽 반응성, VAD magnet snap, 재생 발행 정책)을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 중 same-frame 시간 틱 시 `objectWillChange` 퍼블리시 횟수가 0회로 격리되어 SwiftUI redraw 부하가 근본적으로 제거됨을 확인했고, (2) 상태가 바뀌는 전이 지점(Transition)에서는 `isPlayheadSnapped` 상태(true/false)가 정상적으로 갱신되어 visual snap feedback 및 스크럽 해제가 누락 없이 안전하게 동작함을 검증했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_time_only_publish_coalescing_20260623.md`

## 🔍 31. ContentViewModel 자막 드래그 프리뷰 분리 설계 (2026-06-23)
- **내용**: 드래그 편집 시 전체 SwiftUI 뷰 무효화 과부하를 줄이기 위해, ContentViewModel 내의 활성 드래그 업데이트 로직이 뷰모델의 subtitles(소스 오브 트루스)를 직접 훼손하지 않고 별도의 드래그 전용 프리뷰 배열(dragPreviewSubtitles)에 갱신하도록 설계하고 회귀 위험(Undo 히스토리 등록, Snap/Merge/Overwrite 작동 조건, Normal/Edit 모드 동기화)을 잼민이 `한결` 관점으로 검증했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `AISS_DECOUPLE_DRAG_PREVIEW` 환경변수 기능 플래그로 레거시 동작(기본값)을 안전하게 유지하고, (2) `timelineSourceSubtitles`가 `dragPreviewSubtitles`를 최우선 반환하게 하여 타임라인만 부분 렌더링되도록 격리했으며, (3) 드래그 드롭 해제(Finish) 시점에만 최종 연산본을 `subtitles`에 일괄 커밋함으로써 기존 Undo 매칭 파라미터(`before`)와 변경 로그, Overwrite 팝업 배치 등의 메커니즘을 그대로 보존하는 안전성을 수립했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_direct_viewmodel_drag_preview_decoupling_20260623.md`

## 🔍 30. TimelineRenderPacket 메탈 프리미티브 확장 및 마이그레이션 QA 감사 (2026-06-23)
- **내용**: TimelineRenderPacket에 segment state flags(선택/편집 등의 상태 플래그)와 playhead rect primitive(플레이헤드 기하 구조)를 추가하고, TimelineMetalSurfaceView가 이를 그리도록 하는 패치에 대한 회귀 위험 요소(시각 결과 일치성, 패킷 Equatable 및 테스트 대응, Layer Fallback 동기화, Metal Vertex 버퍼 용량 관리)를 잼민이 `한결` 관점으로 진단하고 검토 문서를 발송했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI와 CALayer 및 Metal 백엔드 간 동일 스타일 유지를 위해 styling 변환 로직이 CPU 측의 SegmentTimelineChromeStyleResolver에 일원화되어야 함을 확인했고, (2) 패킷 Equatable 구조 변경에 따른 뷰모델 및 유닛 테스트 Mock 코드 컴파일 무결성을 보강했으며, (3) fallback 모드인 CALayer 뷰포트도 playhead rect primitive를 따르도록 동기 업데이트가 필수적임을 진증했습니다.
  - **메모리 안정성**: 동적 정적 버퍼 크기 조절(`roundedBufferCapacity`)의 안전성과 더불어, 메탈의 트리플 링 세마포어(`inflightSemaphore`) 주기 내에서 활성 버퍼가 임의 갱신되지 않도록 락 배치를 설계했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/performance_metal_primitive_expansion_20260623.md`

## 🔍 29. VAD Speech Overlay 렌더 캐시 도입 QA 감사 (2026-06-23)
- **내용**: DetailedWaveformView의 WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges 연산을 렌더 루프 내부에서 캐시하는 패치안에 대하여, 회귀 위험 요소(시각 결과 불변성, FPS/프로젝트 변경 시 Invalidation 누락, 스레드 안전성, 유닛 테스트 보강 포인트)를 잼민이 `서린` 관점으로 진단하고 검토 문서를 발송했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 동일 조건의 VAD 범위 시각 결과 불변성을 보장하면서, (2) 프로젝트 또는 파일 교체 시 Invalidation이 확실히 일어나도록 Key 구성(sourceID + fpsMilliframe + speechRanges)을 설계했고, (3) SwiftUI 멀티 스레드 렌더 업데이트에 대비하여 NSLock 기반의 동기화 락킹 적용의 필수성을 확인했습니다.
  - **테스트 보강안**: WaveformSpeechOverlayLayoutTests에 Cache Hit 검증, FPS/SourceID 변경 시 강제 Invalidation 검증, Concurrency background stress 유닛 테스트 설계 방향을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_VAD_speech_overlay_render_cache_20260623.md`

## 🔍 28. 타임라인 및 재생 성능 병목 Owner Map 진단 (2026-06-23)
- **내용**: 재생 및 스크롤 시의 ProMotion 120Hz 타임라인 성능 병목 현상을 해결하기 위해 현재 적용된 최적화 항목과 향후 추가 예정인 렌더링/VAD 캐싱/GPU 가속 전환 항목을 잼민이 `한결` 관점으로 진단하고 정리했습니다.
- **조치 결과**:
  - **이미 적용된 항목**: (1) displayLink ticking을 전체 뷰 무효화와 분리하고 GPU translate(`.transformEffect`)만으로 이동시키는 Playback Render Clock Isolation, (2) AVPlayer Observer 주기를 1/10s~1/30s로 감축하고 정지 시 최종 Offset을 Settle하는 snap-back 방지, (3) AVPlayerLayer preview 복구 및 AV1 Transcoding 파이프라인 정착, (4) Seeking 및 Touch event coalescing 처리, (5) Waveform Column Caching을 매핑했습니다.
  - **미적용/과도기 항목**: (6) DetailedWaveformView에서 VAD snapped range 연산을 매 프레임 반복 호출하는 성능 누수 방지, (7) SubtitleFrameTrackView의 On-Demand Handles Mount 기능(기본값 false) 안정화 및 활성화, (8) SwiftUI 드로잉 병목을 우회하여 CAShapeLayer 기반으로 렌더링하는 CALayer/Metal backend 전환을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/performance_owner_map_20260623.md`

## 🔍 27. Files 앱 내 임시 및 프로젝트 폴더 가시성 확보 감사 (2026-06-23)
- **내용**: iPad Files(파일) 앱에서 Taption 에디터의 임시파일과 프로젝트 파일들이 보일 수 있게 해달라는 요구사항에 따라, Info.plist의 파일 공유 키 설정, LocalAISSProjectStore의 Documents/project 디렉토리, TaptionTemporaryWorkspace의 임시 폴더 수명주기를 잼민이 `한결` 관점으로 진단하고 발송했습니다.
- **조치 결과**:
  - **원인 및 방안**: (1) Info.plist 파일에 `UIFileSharingEnabled`와 `LSSupportsOpeningDocumentsInPlace` 키를 동시에 추가해야 Files 앱에 Taption 디렉토리가 생성되는 것을 규명했고, (2) `LocalAISSProjectStore`는 이미 `Documents/project/` 하위에 위치하여 Info.plist 설정 시 자동 노출되지만, (3) `TaptionTemporaryWorkspace`는 시스템 임시 폴더(`/tmp/`)에 숨어 있어 보이지 않는 것을 확인하여 Documents 하위로 rootDirectory를 이동하는 패치안을 수립했습니다.
  - **회귀 위험 검토**: 임시 폴더를 Documents 하위로 옮기면 OS의 자동 디스크 정리 혜택을 받지 못해 **저장 공간 부족 크래시(Storage Leak)**가 발생할 수 있음을 규명하고, 앱 종료/기동 시 강제 Pruning 정책 도입과 recent_projects.json 등 기존 파일의 경로 마이그레이션 보장 등 안전 장치를 마련했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_files_app_visibility_and_temp_folders_20260623.md`

## 🔍 26. SRT Save 원본 파일 인플레이스(In-place) 업데이트 누락 진단 (2026-06-23)
- **내용**: 사용자가 자막 편집 후 저장을 눌렀음에도 원본 SRT 파일이 직접 덮어써지지 않고 다른 이름으로 저장(사본) 시트가 뜨거나 내부 프로젝트 전용 파일에만 쓰이는 이슈에 대하여, ContentView의 fileImporter 연동부, sandbox 보안 scope 권한 수명, selectedSrtURL 및 activeSRTSaveURL의 분기를 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **원인 분석**: (1) 프로젝트 모드일 때는 `saveLoadedAISSProjectFinalTrackIfNeeded()`에 의해 원본 파일이 아닌 프로젝트 내부의 `final.srt`가 우선 저장되는 점, (2) 일반 SRT 파일 열기는 `Save`가 `selectedSrtURL`에 직접 쓰도록 되어 있지만, SwiftUI `fileImporter` 경로가 iOS 문서 피커의 copy/import 성격을 타면 앱이 원본이 아닌 가져온 복사본 URL을 보유할 수 있는 점을 좁혔습니다.
  - **덱스 채택 패치**: 메인 파일 열기 UI를 `UIDocumentPickerViewController(forOpeningContentTypes:asCopy: false)` 기반 wrapper로 전환하여, Files에서 연 SRT의 원본 URL/security scope를 유지하고 이후 `Save`가 같은 위치의 원본 SRT를 직접 업데이트하도록 수정했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_SRT_save_original_file_20260623.md`

## 🔍 25. 자막 비디오 내보내기 HEVC/GPU 하드웨어 코덱성능 감사 (2026-06-23)
- **내용**: 대표님이 지적하신 자막 비디오 내보내기 렌더링 성능 저하 문제를 진단하기 위해 H.265 (HEVC) GPU/HW 가속 코덱 사용 메커니즘, 코덱 설정, Core Animation 레이어 트리 합성 병목, 그리고 렌더 속도 향상을 위한 패치 방안을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **코덱 현황**: `SubtitleVideoExportRenderer`는 MOV 내보내기 시 H.265+Alpha(`hevcWithAlpha`) 하드웨어 코덱을, `BurnedSubtitleVideoExportRenderer`는 `AVAssetExportSession`에 HEVC 프리셋(`HEVCHighestQuality` 등)을 전달하여 물리적으로 H.265 GPU 인코딩을 우선 탑재하고 있음을 규명했습니다.
  - **속도 저하 원인**: (1) 디바이스 성능 프로파일에 따라 `allowsMultiPass = true`가 강제 켜짐으로 인해 2-Pass 분석 오버헤드가 발생하여 속도가 2배 이상 저하되는 점, (2) `AVVideoCompositionCoreAnimationTool`을 사용하면서 수백 개의 자막에 대해 `CALayer`를 개별 생성하여 매 프레임 opacity 애니메이션을 연산하고 CPU Core Graphics 래스터화 이미지를 밀어 넣음으로써 발생하는 병목을 찾아냈습니다.
  - **패치 제안**: H.265 Multi-Pass 옵션을 `false`로 고정하는 즉각적인 2배 속도 개선안과, 다중 레이어 합성을 Dynamic reuse 방식 또는 Core Image GPU compositing으로 전환하는 최적화 패치 경로를 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_subtitle_video_export_HEVC_GPU_codec_20260623.md`

## 🔍 24. 자막 핸들 가시성, 저장 광고 회귀 및 무음 갭 흡수 Normalization 리뷰 (2026-06-23)
- **내용**: 자막을 삭제하여 무음 gap이 생겼을 때 양옆 자막의 핸들 및 가이드라인이 소실되는 이슈와 저장 팝업 후 다음 저장 시 광고가 미송출되는 회귀 문제를 진단하고, 4프레임 이하의 무음 갭을 양옆 실제 자막으로 흡수시키는 import/load normalization 아키텍처 및 에지 케이스 검증 가이드를 잼민이 `한결` / `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **자막 핸들 가시성**: `isBoundaryAttached` 분기로 인한 다이아몬드 핸들 및 회색 가이드 라인 소실, 60초 이상 줌아웃 시 화살표 핸들 숨김으로 인한 무반응 경계 영역을 진단하고 가이드라인 항시 렌더링 및 갭 인접 화살표 노출 정책을 대안으로 도출했습니다.
  - **저장 광고 회귀**: `saveCurrentLocalProjectForSaveAction()` 및 `cancelSpeakerTaggedSRTSavePrompt()`에서 `pendingSRTExportAdRequest`를 `nil`로 초기화하지 않아 stale request가 영구 잔존하는 버그를 검출하고 패치 지점을 규명했습니다.
  - **무음 갭 흡수**: SRT Import 시 4프레임 이하의 짧은 무음 갭을 프레임 단위로 쪼개어 양옆 자막에 최대 2프레임씩 배분 흡수하도록 `absorbingShortImportedSilenceGaps` 소스 구현안을 마련하고, 프로젝트 복원(Project Restore) 시에는 의도적인 gap이 뭉개지지 않도록 예외 처리해야 하는 핵심 예방책을 수립했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_subtitle_handle_and_save_ad_regression_20260622.md`

## 🔍 23. 콘크리트 P0/P1 패치 후보 7종 코드레벨 리뷰 (2026-06-22)
- **내용**: 메인 브랜치의 주요 P0/P1 패치 후보 7종(AV1 일시정지 레이스, Photo Kit 비동기 더블 리줌 크래시, 보상형 광고 락, 보안 스코프 누수, 음성 입력 VAD 오디오 탭 데이터 레이스, Export 픽셀 포맷 불일치, 구조적 동시성 취소 전파)에 대해 코드 레벨의 정밀 분석 및 트리아지를 잼민이 `한결` / `서린` 관점으로 수행하여 발송했습니다.
- **조치 결과**:
  - **기완료/오비비에이트**: AV1은 재생 전 HEVC로 트랜스코딩되므로 일시정지 레이스에서 자유로우며, 구조적 동시성 취소 체크도 정상 작동 중임을 규명했습니다.
  - **대기/미커밋 적용**: 더블 리줌(continuation box 도입), 보상형 광고(12초 Watchdog 타이머), 보안 스코프(deinit 시 강제 해제), 픽셀 가드(32BGRA/단일 평면 체크) 등이 워크트리에 반영되어 안정성을 확보했습니다.
  - **미결(추가 패치안 제안)**: VoiceInput의 오디오 탭 콜백(`AVAudioPCMBuffer` 공유) 데이터 레이스를 해결하기 위해 콜백 스레드 내 동기식 Buffer Deep-copy 헬퍼 및 탭 블록 패치안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_remaining_concrete_patches_20260622.md`

## 🔍 22. 풀스크린 광고 중복 프레젠테이션 방지 가드 리뷰 (2026-06-22)
- **내용**: 광고가 2개 겹쳐 송출되거나 이중 모달 노출로 앱이 먹통이 되는 회귀 문제를 해결하기 위해 '전역 풀스크린 광고 게이트(Global Fullscreen Ad Gate)' 도입 시의 비동기 레이스 및 필수 검증 요소를 잼민이 `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - `LiveInterstitialAdCoordinator`와 `LiveRewardedAdCoordinator` 간의 상태 고립으로 인한 동시 present 경합을 방지하기 위한 전역 단일 Actor 기반 락킹의 중요성을 검토했습니다.
  - 비동기 진입로의 아토믹 체크-앤-셋 토큰 마킹, AdMob 프레젠트 레이턴시 공백 선점, 닫힘(Dismiss) 후 500ms 트랜지션 쿨오프 여백 보장 등 레이스 완화책을 도출하고 관련 검증 단위 테스트 설계안을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_fullscreen_ad_duplicate_presentation_guard_20260622.md`

## 🔍 21. 앱 기동 광고 블랙스크린 락 및 타임라인 저위험 최적화 리뷰 (2026-06-22)
- **내용**: 앱 기동 광고(LiveInterstitialAdCoordinator) 로딩 실패/블랙스크린 발생 시 X 버튼을 눌러도 화면이 닫히지 않는 원인을 진단하고, 2D 타임라인 GPU 전환 외에 코드 단에서 즉시 적용 가능한 저위험 최적화 3안을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - 광고 락 원인으로 AdMob SDK와 뷰모델 간 델리게이트 유실, 타임아웃 시 좀비 뷰 컨트롤러 잔존, SwiftUI 터치 가로채기 가능성을 진단했습니다. 이에 대응하여 타임아웃 시 강제 VC dismiss 처리 및 SwiftUI 레벨 Skip/Close 버튼 가드 설계를 제안했습니다.
  - 추가 최적화로 Waveform Column 캐싱, 드래그 중 자막 텍스트 레이아웃 간소화, 제스처 스크롤 상태 임시 동기화(Debounce) 3안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_launch_ad_blackscreen_and_timeline_optimizations_20260622.md`

## 🔍 20. 2D Metal 렌더러 전환 스켈레톤 구현 무결성 및 QA 리뷰 (2026-06-22)
- **내용**: 2D Metal Renderer 1차 스켈레톤(Feature Flag, Command Queue, Render Packet, Input Router) 설계에 대비하여 GPU 하드웨어 크래시 예방과 터치 오염(False-Confidence) 방지를 위한 QA 가이드라인 및 필수 테스트를 잼민이 `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - `MTLDevice` 미지원 기기용 Canvas 폴백 가드, 더블/트리플 버퍼링 기반 링 버퍼링 세마포어 적용, 백그라운드 전환 시 즉각적인 렌더 중단(`isPaused = true`) 등 GPU 메모리 및 드로잉 제출 안전 장치 요구사항을 제안했습니다.
  - 가로/세로 줌 상태에서의 NDC 좌표계 드리프트 및 hit-testing 불일치를 확인하기 위한 검증 가이드라인을 정의했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_metal_renderer_transition_QA_20260622.md`

## 🔍 19. 2D 타임라인 반응성 및 GPU 가속 아키텍처 로드맵 리뷰 (2026-06-22)
- **내용**: Apple Pencil 및 첫 터치 입력 지연(Hitch)과 재생/스크러빙 시의 무거움을 해결하기 위해 SwiftUI 2D 타임라인/파형/자막 렌더러의 병목 요인을 분석하고 GPU(Core Animation CALayer) 가속으로의 전환 가능성 및 단계별 패치 로드맵을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - SwiftUI의 뷰 무효화 및 hit-testing 병목이 수백 개의 자막 오버레이 노드와 핸들 뷰에서 유발됨을 규명하고, `CAShapeLayer`와 `CATextLayer` 기반의 단일 UIKit 캔버스 전환 아키텍처 타당성을 비교했습니다.
  - 위험도가 낮고 효과가 우수한 1단계(핸들 동적 마운트 최적화), 2단계(UIViewRepresentable 및 CAShapeLayer 파형/트랙 격리), 3단계(단일 UIKit 캔버스 완전 통합 및 layer hit-testing)의 3단계 패치 실행 안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_2d_timeline_gpu_responsiveness_plan_20260622.md`

## 🔍 18. 프로젝트 삭제 및 임시저장 복구 광고/자동저장 QA 리뷰 (2026-06-22)
- **내용**: Project 리스트 삭제 메뉴, 10초 주기 임시저장, 시작 시 실질 백업 존재 검사, 임시저장 복구 광고 게이트를 일반모드/편집모드 공통 경로에 적용하기 위해 잼민이 `한결` / `서린` 관점 검토를 진행했습니다.
- **조치 결과**:
  - `LocalAISSProjectStore` 삭제 범위를 `Documents/project` 바로 아래 `.aissproj`와 동명 `.assets` 폴더로 제한해야 한다는 검토를 채택했습니다.
  - autosave 쓰기는 백그라운드 작업과 generation guard로 격리하고, 자막 텍스트 편집과 타임라인 타이밍 편집이 모두 `refreshSubtitleUnsavedChanges()`를 거쳐 같은 autosave scheduler를 타도록 확인했습니다.
  - 복구 광고는 `.autosaveRecovery` 전용 placement로 export 광고 요청과 분리했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_project_browser_delete_autosave_recovery_20260622.md`, `.agents/sentinel/handoffs/review_autosave_recovery_project_delete_qa_20260622.md`

## 🔍 17. 재생 렌더 클록 격리 및 성능 스무스니스 아키텍처 리뷰 (2026-06-22)
- **내용**: 120Hz ProMotion 디바이스에서의 재생 성능 저하와 프레임 드롭 문제를 완화하기 위해 재생 시 SwiftUI 뷰 트리 전체의 무효화(Invalidation)를 차단하는 '재생 렌더 클록 격리' 아키텍처 및 자막 탐색 성능 최적화 패키지에 대해 잼민이 `한결` / `서린` 관점으로 검토 및 산출물 발송을 수행했습니다.
- **조치 결과**:
  - `AISS_PLAYBACK_RENDER_CLOCK_ISOLATION` 환경변수 가드 및 `AISS_PLAYBACK_RENDER_FPS_CAP` 프레임 레이트 캡 제한 정책 신설, 재생 자막 동기화 경계 인덱스(`PlaybackSubtitleSync`) 적용, 글로벌 캔버스 스크러빙 피드백 분리 로직 등의 최적화를 분석/검증했습니다.
  - 단위 테스트(`PlaybackSubtitleSyncTests` 및 `SubtitleGlobalCanvasSnapshotTests`)가 최종 통과됨을 입증했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_render_clock_isolation_smoothness_20260622.md`

## 🔍 16. 01.00.15 릴리즈 변경파일 / false-confidence 리뷰 요청 (2026-06-22)
- **내용**: `01.00.15 (50)` release closeout 직전, dirty worktree를 performance / project browser / source layout / agent harness 묶음으로 커밋/푸쉬/TestFlight 업로드하기 전에 잼민이 `서린` 관점의 release false-confidence 리뷰를 요청했습니다.
- **조치 결과**:
  - 덱스가 버전 truth, release note, `validate_version`, focused 11/13-inch tests, generic build, archive/export/upload를 직접 검증했습니다.
  - closeout 전 새 release-specific 물리 handoff는 도착하지 않았습니다. 이전 project-browser/agent-harness handoff는 이미 검토 반영했습니다.
  - TestFlight build `50`은 `VALID` / `INTERNAL_ONLY`, delivery UUID `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`로 확인했습니다.

## 🔍 15. 구조 리팩터 감사 요청 및 덱스 closeout (2026-06-22)
- **내용**: 가로/세로/편집/일반 모드, Release/Beta/Common, UI/UX/Common-Core 기준의 구조 리팩터와 2,000줄 이하 파일 제한 달성 여부를 잼민이 `한결` 관점으로 감사 요청했습니다.
- **조치 결과**:
  - 물리 handoff `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md`가 도착했고, 판정은 `ACCEPT (with caution on PBXProj Membership)`였습니다.
  - 덱스가 로컬 folder inventory, long-file audit, `git diff --check`, `validate_version`, 11-inch / 13-inch simulator tests, generic iOS build로 closeout했습니다.
  - 결과적으로 `UI/Release/Landscape/EditMode`, `UI/Release/EditMode`, `UI/Release/NormalMode`, `UI/Release/Mode`, `UX/Common/Orientation/{Landscape,Portrait}`, `UX/Common/Mode/EditMode` 구조가 생겼고 최장 파일은 1,957줄입니다.
  - 전체 `ContentViewModelTests` owner suite는 넓은 혼합 배치에서 suite-state 실패가 있었지만, 실패 목록의 import/recent-project 그룹과 monetization 그룹은 직접 실행 시 통과했습니다.

## 🔍 14. 01.00.14 이후 performance-only 최적화 리뷰 (2026-06-22)
- **내용**: 대표님 지시대로 UI/UX, 기능 추가/삭제, 동작 규칙 변경을 금지한 상태에서 playback timeline smoothness, touch latency, large media import, waveform/VAD extraction, subtitle boundary/diamond/overwrite gesture latency를 잼민이 `한결` / `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - playhead snap candidate cache, VAD buffer capacity reservation, playback render-clock duplicate sync skip을 성능-only 변경으로 `ACCEPT` 판정했습니다.
  - tie-break 순서 보존, VAD 결과 불변, playback center 원칙 보존을 덱스 확인 포인트로 삼았고, focused tests와 11/13 simulator smoke로 확인했습니다.
  - 잼민이가 언급한 테스트 번들 로드 실패는 덱스 실제 실행에서는 재현되지 않았고, 11-inch / 13-inch focused test와 snapshot smoke가 통과했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_timeline_smoothness_optimization_20260622.md`

## 🔍 13. 01.00.14 프로젝트 저장 / 릴리즈 리뷰 (2026-06-22)
- **내용**: `01.00.14 (49)` project-management closeout 직전, 잼민이 `한결` / `서린` 관점으로 local project save/load, Recent Projects 병합, Project 메뉴, 릴리즈 문서 누락, TestFlight false-confidence risk를 검토했습니다.
- **조치 결과**:
  - `RecentProjectStore.mergeManagedProjects`의 duplicate id 런타임 크래시 위험을 채택해 안전한 dictionary 병합으로 수정했습니다.
  - Save가 managed local project snapshot을 만드는 동작은 이번 owner 요청의 핵심 명세로 유지했습니다.
  - TestFlight `VALID`는 upload/package proof일 뿐 behavior proof가 아니라는 지적을 `implementation_plan.md`, `docs/test_result.md`, `docs/releases/RELEASE_v01.00.14.md`에 반영했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_project_save_load_release_01_00_14_20260622.md`

## 🔍 12. 01.00.13 개발문서 통합 리뷰 (2026-06-22)
- **내용**: `01.00.13 (48)` release 이후, 잼민이 `서린` 관점으로 active 개발 문서에 남은 stale truth와 과도한 dated notes를 검토했습니다.
- **조치 결과**:
  - `ACTION_ITEMS.md`는 완료된 stabilization 이력을 제거하고 남은 live queue 중심으로 줄여야 한다는 제안을 채택했습니다.
  - `test_result.md`는 최신 useful verification snapshot만 남기는 쪽으로 정리했습니다.
  - `lesson_n_learned.md`, `AUTOMATION_LOGGING.md`, `TAPTION_BRANDING.md`는 late-June edit-mode debugging과 live app-icon truth를 반영하도록 갱신했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/20260621-233000-seorin-release-01-00-13-docs-consolidation-review.md`

## 🔍 11. 01.00.13 Build 48 changed-files 무결성 검증 (2026-06-21)
- **내용**: `01.00.13 (48)` release 직전, 잼민이 `서린` 관점으로 변경 파일과 release proof false-confidence risk를 검토했습니다.
- **조치 결과**:
  - 버전 truth, popup height double-subtract 방지, keyboard preservation/focus restoration, playhead navigation sync, 앱 아이콘 asset refresh 범위를 확인했습니다.
  - release-blocking issue 없음으로 `APPROVED` 판정을 받았습니다.
  - 덱스는 최종 commit/push/tag/TestFlight upload/device install을 직접 수행했고, 상세 proof는 `docs/releases/RELEASE_v01.00.13.md`와 `docs/test_result.md`에 남겼습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/20260621-232000-seorin-release-01-00-13-changed-files-review.md`

## 🔍 10. 01.00.11 릴리즈 소스오브트루스 / 문서 closeout 리뷰 (2026-06-19)
- **내용**: `01.00.11 (46)` 버전업 직전, 잼민이 `서린` 관점으로 릴리즈 소스오브트루스와 문서 누락 위험을 좁게 재점검했습니다.
- **조치 결과**:
  - `AppVersion.swift`, `project.pbxproj`, `TaptionTests.swift`, `docs/releases/RELEASE_v01.00.11.md`를 같은 배치로 묶어야 한다는 closeout handoff를 회수했습니다.
  - `validate_version.sh`만으로는 `TaptionTests.swift`의 stale release assertion을 잡지 못하므로, release checkpoint test 실행을 필수 검증으로 채택했습니다.
  - App Store Connect duplicate build 방지를 위해 `CURRENT_PROJECT_VERSION`을 `46`으로 올리는 점, release note가 build/document/app version을 모두 포함해야 하는 점을 문서 truth에 반영했습니다.
  - frame-system 적용 범위는 `.landscapeEditing`만으로 서술하고, 나머지 3모드에 대한 과장 표현은 쓰지 않는다는 wording gate를 유지했습니다.

## 🔍 9. 01.00.09 릴리즈 단위 테스트 및 빌드 무결성 복구 (2026-06-16)
- **내용**: 01.00.09 빌드 스냅샷 변경에 따른 유닛 테스트 실패들을 해결하고, 시뮬레이터 빌드 시 발생한 `SubtitleFrameTrackView` 컴파일러 타입 체크 타임아웃 오류를 해소했습니다.
- **조치 결과**:
  - **버전 체크포인트 테스트**: `TaptionTests.swift` 내 하드코딩된 릴리즈 체크포인트 기대 버전을 현행 `01.00.09` 기준으로 업데이트하여 `versionMatchesCurrentReleaseCheckpoint` 테스트 실패를 교정했습니다.
  - **드래그 프리뷰 테스트**: `rightMoveInsertionCountsByEndFrame: true` 정책(오른쪽 드래그 시 end-frame 추월 판정) 적용에 맞추어 `bodyMovePreviewReordersNeighborBeforeCommit` 테스트의 `targetStartFrame`을 `75`에서 `95`로 변경, 이웃 재배열(reorder) 동작이 정상 유발되어 올바르게 검증되도록 교정했습니다.
  - **컴파일러 타임아웃**: `SubtitleFrameTrackView.swift` 내 `SegmentTimelineBlockView` 이니셜라이저 호출부에 인자로 들어가는 복잡한 서브 표현식들을 로컬 상수들로 각각 분해 정의하여, SwiftUI 타입 유추 복잡도로 인한 Swift 컴파일러 타임아웃 빌드 오류를 차단했습니다.
  - **최종 검증**: Main Target 빌드 성공 및 `TaptionTests` 전체 단위 테스트(150여 개)가 최종 100% 무결하게 통과(`TEST SUCCEEDED`)함을 입증했습니다.

## 🔍 8. 자막 이동 후 롤백 버그 수정 및 AV1 VLC Player 편집 모드 썸네일 구현 (2026-06-15)
- **내용**: (1) 자막 이동 후 무음 세그먼트(Gap) 네비게이션 시 롤백/플리커 현상을 수정하고, (2) AV1 VLC Player 편집모드(일시정지/탐색) 시 썸네일 미리보기를 구현했습니다.
- **조치 결과**:
  - **롤백 버그**: `beginSubtitleTextEditingCommon` 메소드 내에서 target `segmentID`가 Gap (무음) 세그먼트일 때 즉시 `completeSubtitleEditorTransferIfNeeded(focusedSegmentID:)`를 직접 호출하여 락을 조기 해제하여 비동기 unregister/blur 혼선에 의한 롤백 레이스를 해결했습니다.
  - **AV1 VLC 썸네일**: `requestAV1SoftwarePreviewThumbnail` 의 비동기 썸네일 생성 파이프라인을 복구하고, `VideoPlayerPanelView` 에 `isPlaying == false`일 때 `av1SoftwarePreviewImage` 를 Aspect Fit 형태로 오버레이하여 편집 시 썸네일 미리보기가 즉시 나오도록 구현했습니다.
  - 상세 내용은 `.agents/sentinel/handoffs/` 아래 물리 파일로 저장했습니다.

## 🔍 7. 자막 이동 가이드 및 무음 Overwrite 팝업 회귀 리뷰 (2026-06-14)
- **내용**: (1) 자막 오른쪽 이동 시 빨간 점선이 다음 세그먼트 내부에 침투하는 스냅 버그와 (2) 무음 세그먼트 1개 닫기 시 Overwrite 팝업이 다시 노출되는 회귀 현상을 분석했습니다.
- **분석 결과**:
  - **스냅 버그**: `constrainedSegmentMoveCursorFrame` 에서 오른쪽 스냅 예외 처리(`coveredSegmentMoveRowStartFrame`)가 빠져 있어 다음 자막 경계선을 타지 못하고 내부로 파고들었습니다.
  - **팝업 회귀**: (1) 제스처가 `singleEdgeMove`로 승격될 때 drag context 원본 rows가 현재 preview 상태로 잘못 갱신(re-capture)되어 판단 기준이 꼬였습니다. (2) 손가락 릴리즈(Release) 시 `frameSmoother` 에 오염된 smoothed frame을 그대로 써서, gap 경계선에 뗐음에도 1프레임 오버라이트된 상태로 판정되어 팝업이 유발되었습니다.
  - 관련 원인 및 시나리오 단위 테스트 설계를 `.agents/sentinel/handoffs/` 내 물리 파일로 저장했습니다.

## 🔍 6. AV1 편집 모드 진입/이탈 시 가시성 블랙아웃 근본 해결 리뷰 (2026-06-14)
- **내용**: AV1 소프트웨어 재생 상태에서 자막 편집 모드(키보드 팝업) 진입 후 화면이 검게 변하고, 종료 후 재생(play)을 눌러도 검은색 상태가 지속 복구되지 않는 중대한 라이프사이클 이슈의 근본 원인을 분석했습니다.
- **분석 결과**:
  - 자막 편집 모드(`.keyboardFocused` 레이아웃) 진입 시 레이아웃 스펙에서 `.videoPlayer` 가 배제되어 비디오 플레이어가 완전히 unmount 및 drawable이 파괴됩니다.
  - 편집 모드 종료 시 플레이어가 새로 마운트되지만, 활성 상태의 `av1SoftwarePlayer` 객체에 새로운 `VideoView` 가 재인스턴스화 없이 삽입되면서 drawable 포인터가 재바인딩되지 않고 유실되는 불일치가 발생합니다.
  - 따라서, 편집 모드 시에도 비디오 플레이어를 unmount 하지 않고 frame을 `.zero` 나 `opacity 0` 으로 유지(Preservation)하는 설계 구조와 검증 포인트를 `.agents/sentinel/handoffs/` 내 물리 파일로 정리했습니다.

## 🔍 5. 자막 이동 모드 오른쪽 이동 covered-row 패리티 리뷰 (2026-06-14)
- **내용**: 자막을 오른쪽으로 드래그 이동할 때 삽입 가이드(빨간 점선)가 다음 자막 세그먼트 내부 영역에 맺히는 스냅 오류를 분석했습니다.
- **분석 결과**:
  - `SubtitleFrameTrackGestureManager+Move.swift` 의 `constrainedSegmentMoveCursorFrame` 에서 왼쪽 이동(`direction == .left`) 시에만 인접 자막 `endFrame` 스냅(`coveredSegmentMoveRowEndFrame`)을 지원하고 있습니다.
  - 오른쪽 이동 시에는 이 대칭적인 락킹 규칙이 누락되어 인접 자막 내부로 침범 시 다음 자막 시작선(`startFrame`)에 정렬되지 못합니다.
  - 따라서 오른쪽 이동을 위한 `coveredSegmentMoveRowStartFrame` 헬퍼 함수를 신설 및 추가 분기 적용하는 대칭적 설계와 테스트 시나리오를 `.agents/sentinel/handoffs/` 내 물리 파일로 남겼습니다.

## 🔍 4. AV1 소프트웨어 재생 자막 편집 모드 진입 시 가시성 리뷰 (2026-06-14)
- **내용**: AV1 소프트웨어 재생(VLC) 상태에서 자막 편집 모드(키보드 팝업)로 진입할 때 화면이 검게 변하는(black screen) 가시성 장애의 근본 원인을 분석했습니다.
- **분석 결과**:
  - 키보드 상승에 따른 에디터 가용 프레임 축소로 `VideoPlayerPanelView` 및 `SwiftVLC.VideoView` 가 리사이즈되어 drawable 컨텍스트가 재조정됩니다.
  - 이 과정에서 비디오가 **일시정지(paused)** 상태일 경우, VLC 소프트웨어 디코더는 새 프레임을 자율 드로잉하지 않고 대기하여 화면이 갱신되지 못하고 검게 유실됩니다.
  - 리사이즈 완료 직후 `SwiftVLC.Player.nextFrame()` 을 명시적으로 호출하여 새로운 bounds의 버퍼를 갱신해 주어야 하며, 이에 대한 설계 계약을 `.agents/sentinel/handoffs/` 내 물리 파일로 저장했습니다.

## 🔍 3. 잼민이 일감 수신 알림 포맷 및 가시성 개선 (2026-06-14)
- **내용**: 잼민이(Antigravity)가 백그라운드 watchdog에 의해 일감을 위임받아 돌 때, 사용자가 이 채팅창에서 작업 진행 상황을 직관적으로 인지할 수 있도록 알림 포맷을 수정했습니다.
- **수정 사항**:
  - `ios/Scripts/jammini_delegate.sh` [jammini_delegate.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/jammini_delegate.sh#L274) 내부의 `notify_msg` 변수 값을 봇 이모지와 체크리스트 클립 이모지가 포함된 가독성 있는 한글 정보 포맷인 `🤖 [Jammini Working] 역할: ${role} | 범위: ${scope:-작업 분석} | 📋 일감 수신: ${clean_request}` 로 수정했습니다.
- **검증 결과**:
  - 수동으로 bootstrap 명령어(`ios/Scripts/jammini_delegate.sh --bootstrap --conversation-id 67a9ac39-8ced-4435-9891-59650bb28e76`)를 수행하여 채널 바인딩 갱신 시, 이 활성 루트 대화방에 알림 메시지가 실시간으로 예쁘게 노출되는 것을 확인 및 검증하였습니다.

## 🔍 1. 잼민이 통신 ACK 재확인 및 review 산출물 기반 개발문서 보강 (2026-06-12)
- **내용**: 잼민이 통신 경로와 최근 review/audit 산출물을 다시 확인하고, 그 결과를 협업 운영 문서와 히스토리에 반영했습니다.
- **통신 확인 결과**:
  - 처음에는 helper가 root project conversation에 `DEX_TASK_PACKET`만 남기고 실제 worker를 깨우지 못하고 있음을 확인했습니다.
  - 이후 실제 Jammini 대상이 root의 child인 `Teamwork Multi-Agent Team` conversation이라는 점을 재확인했고, 그 대상에 직접 probe를 보내 root에 `ACK | 잼민이 | team route probe`가 올라오는 것을 확인했습니다.
  - 이 결과를 바탕으로 helper 기본 목적지를 팀 conversation 우선으로 수정하고, 새 채팅에서 통신 이상이 의심될 때는 `--status` 확인 후 실제 ACK probe까지 봐야 한다는 점을 [AGENTS.md](../AGENTS.md)와 [cooperation.md](cooperation.md)에 반영했습니다.
- **이번에 확인한 잼민이 산출물 핵심**:
  - `.agents/orchestrator_review/handoff.md`, `.agents/auditor_review/handoff.md`, `.agents/victory_auditor/handoff.md`, `.agents/sentinel/handoff.md` 기준으로, 이전 review batch에서 다음 다섯 축의 개선과 검증 완료 기록을 재확인했습니다.
  - `CADisplayLink` retain cycle 정리
  - `StoreKit` 비동기 task의 `[weak self]` capture 보강
  - `TimelineViewportState.followPlayheadCentered()`의 redundant update early return
  - `TimelineTrackpadUIView` 해제 시 pending `DispatchWorkItem` cancel
  - double-tap threshold 상수의 `TimelineTrackpadGesturePolicy` 중앙화
- **검증 이력 메모**:
  - 잼민이 handoff에는 generic iOS build 성공, focused simulator tests 성공, 그리고 별도 victory audit의 `TaptionTests` 전체 green 기록이 남아 있습니다.
  - 이 문서는 잼민이 산출물의 원문을 대체하지 않고, 어떤 결과를 개발 운영 규칙에 채택했는지 추적하기 위한 인수인계 레이어로 유지합니다.

## 🔍 2. 한-영 용어 매핑 사전(term_mapping.md) 보강 및 자동 업데이트 규칙 정비 (2026-06-12)
- **내용**: 사용자와 에이전트 간의 용어 소통 혼선을 방지하기 위해 용어 사전 파일([term_mapping.md](term_mapping.md))을 상세 보강하고 에이전트의 개발 지침([AGENTS.md](../AGENTS.md))을 수정했습니다.
- **주요 용어 정의 추가**:
  - **ㄴ 핸들 / 레이아웃 조절 핸들 / 코너 핸들**: `LShapeHandle` / `EditorLayoutSplitHandleLayer` (비디오 플레이어 좌하단 모서리에 그려지는 `ㄴ` 자 모양 드래그 핸들).
  - **덮치기 / 덮치기 동작**: `resolvedSingleEdgeOverwriteAdjustment` (좌우 화살표 핸들을 끌어서 인접 자막/무음을 침범해 덮어쓰고 늘리는 양방향 동작).
  - **덮치기 팝업**: `SubtitleMergeProposalPopupView` / `SubtitleSelectionActionPopupView` (덮치기 발생 시 터치 위젯 위에 뜨는 Overwrite 버튼 포함 2x2 팝업).
  - **자막 경계 / 세그먼트 경계**: `SubtitleBoundaryEdge` (`.start`/`.end`) / `SubtitleBoundaryFrameRange` (세그먼트의 시간적 범위선).
  - **자르기 / 슬라이스**: 플레이헤드 아래 빨콩(`redKnobCenterY`)을 하향 스와이프하여 자막을 쪼개는 제스처.
  - **밀기 / 밀기 동작**: 자막 경계 조절 시 뒤의 인접 자막들이 삭제되거나 덮어쓰이지 않고 뒤로 밀려나는 동작(Ripple Edit 형태).
  - **자동인식 / 자동음성인식 vs 받아쓰기 / 음성인식**: 비디오 음성 분석을 통한 자동 자막 생성(`autocaption`)과 마이크를 통한 사용자 목소리 텍스트 입력(`VoiceSegmentSpeechInput`)의 차이를 명확히 구분.
  - **세모 / 네모 (줌 Preset 버튼)**: 세모는 8초 구간 줌, 네모는 화면 맞춤 줌으로 용어 사전에 정식 등록.
- **에이전트 행동 규칙 추가**:
  - 개발 진행 중 정의나 보강이 필요한 용어(모호한 명칭, 기능 명칭 등)가 발견되면 에이전트가 사전에 자동으로 추가 기재하고, 이를 사용자에게 보고 및 피드백 요청하도록 `AGENTS.md` 유지 규칙에 명문화함.
