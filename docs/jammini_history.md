# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](old/jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.
> #89 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일로 분리하여 보존하고 있습니다.

---

## 🔍 112. NLE cut detected background pre-scan support 설계 분석 및 검토 (2026-06-27)
- **내용**: sidecar가 없는 일반 영상 import/open 직후 background low-resolution pre-scan으로 `cut_detected` 후보를 만들 때의 아키텍처 Seam, 위험 파일, 최소 테스트/로그 proof 요건을 `한결` 관점으로 검토하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **아키텍처 Seam**: `applyVideoMetadata` 진입점에서 백그라운드 태스크를 실행하고, `ContentViewModel` 내 `videoCutPreScanTask` 멤버로 태스크의 수명주기를 취소/제어하며, 완료 시 `@MainActor`에서 `timelineCutBoundaryCandidates`를 일괄 갱신하는 접점을 설계했습니다. (2) **위험 파일**: 다중 미디어 교체 시 스캔 오버랩 위험 및 자막 드래그 제스처 세션 도중 스냅 후보가 동적으로 변경되어 UI 튕김이나 crash를 유발하는 위험을 포착했습니다. (3) **최소 테스트/로그 Proof**: 스캔 상태(`started`/`completed`/`cancelled`) 로깅 규격 및 극단적 크기, 프레임 정렬 유효성 검증을 위한 unit test 케이스, 재생 중 스캔을 일시정지하여 120Hz Hitch를 예방하는 dynamic scheduler의 실기기 증명 요건을 기획했습니다.
  - **최적화 대책**: 드래그 세션 시작 시 Snap Candidate 리스트를 스냅샷으로 락(Lock)하는 방어 설계와 재생 시 pre-scan을 연기(Defer)하는 dynamic load control을 제안했습니다.
  - **덱스 판정**: 수정채택. `applyVideoMetadata` 이후 background scanner
    seam, ContentViewModel-owned task lifecycle, low-resolution
    `AVAssetImageGenerator` detector, start/completed/stale/cancelled logs,
    focused tests, and connected-iPad proof는 C76에 반영. playback-aware
    scheduler와 drag-session candidate snapshot lock은 visual/performance
    proof에서 필요성이 확인되면 후속 적용.
  - 물리 산출물: [.agents/sentinel/handoffs/review_nle_cut_scan_support_20260627.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_nle_cut_scan_support_20260627.md)

## 🔍 111. Whisper_STT progressive recognition 완료 주장 및 proof gaps 진단 (2026-06-27)
- **내용**: 71e1844e 및 c6768a38 커밋으로 반영된 Whisper progressive recognition 기능 완료 주장에 필요한 증거와 false-confidence risk를 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **사용자 편집 Overwrite 유실 리스크**: 직접 텍스트/타이밍 입력에는 보호 훅이 있었지만 경계 드래그, 세그먼트 이동, Slice/Split, merge 등 `subtitles = rows` 경로 일부는 보호 range 갱신을 우회할 수 있어, 후속 윈도우 인식 스냅샷이나 지연(late) 도착 패킷에 의해 사용자가 맞춘 자막이 machine 자막으로 Overwrite될 위험을 식별했습니다. (2) **성능/반응성 검증 공백**: 백그라운드 WhisperKit ANE/CoreML 연산 시 실기기 CPU/메모리 부하 상태에서 사용자 재생/스크럽/편집 시의 Hitch Rate 및 touch jitter 메트릭이 누락되었습니다. (3) **시뮬레이터 검증의 한계**: Jetsam 메모리 크래시나 iOS 백그라운드 서스펜션(eviction) 라이프사이클 복구 검증이 시뮬레이터에서는 수행될 수 없음을 분석했습니다. (4) **실기기 로그 부재**: lock state로 인해 실기기 로그가 정상 수집되지 않았음을 경고했습니다.
  - **최적화 대책**: 타이밍 및 슬라이스 등 모든 사용자 조작 발생 시 protection mapping 갱신 연동 패치와, 기기 잠금 해제 상태의 실기기 interactive proof 수집을 보완 대책으로 제안했습니다.
  - **덱스 판정**: 수정 채택. `registerSubtitleEdit(before:)` 중앙 후크로 text/timing/split/merge/drag 계열 progressive row 변경 보호를 보강하고, WhisperKit decoding의 미사용 word timestamp 계산을 비활성화해 속도 개선 proof를 재실행했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_whisper_progressive_proof_gaps_20260627.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_whisper_progressive_proof_gaps_20260627.md)

## 🔍 110. GPU compositor offload patch review (2026-06-25)
- **내용**: `LightweightVideoPlayerView` 및 `SegmentTimelineChromeStyleResolver` 변경 사항에 대해 코덱 등록 제거, AVPlayerLayer compositor 플래그 고정, SubtitleSegmentTrackCanvasLayer의 비동기 드로잉 전환이 blur-free 01.00.15 chrome/input contract나 playback responsiveness를 깨뜨릴 수 있는지 감사하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **코덱 등록 제거**: `updateUIView` 내 글로벌 디코더 재등록 제거는 성능상 이점이 크며 타당함(Adopt). (2) **compositor 플래그 고정**: `drawsAsynchronously = true` 등은 기기 회전 시 화면 찢어짐이나 스터터를 방지하는 핵심 고정이므로 유지 필수(Hold). (3) **비동기 드로잉 전환**: `Canvas(rendersAsynchronously: true)` 전환은 성능을 개선하지만 드래그/스크롤 시 렌더링 프레임 불일치로 자막 테두리 번짐(Blur) 리스크를 야기하므로 실기기 검증 전까지 보류 권장(Hold).
  - **덱스 판정**: 수정채택. `updateUIView` 코덱 등록 제거와 `AVPlayerLayer` compositor 플래그 고정은 채택했고, `Canvas(rendersAsynchronously: true)`는 01.00.15 blur-free chrome 계약을 깨뜨릴 위험이 있어 되돌리고 보류했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_gpu_compositor_offload_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_gpu_compositor_offload_20260625.md)

## 🔍 109. video playback GPU path and CPU 90 percent bottleneck review (2026-06-25)
- **내용**: `LightweightVideoPlayerView`의 `AVPlayerLayer` GPU 가속 정상 사용 상태를 확인하고, 120Hz ProMotion 환경 하에서의 CPU 90% 병목 현상 완화를 위한 공격적이지만 안전한 개선 후보 3개를 기획 및 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **AVPlayerLayer GPU 가속 검증**: `LightweightPlayerLayerView`의 `layerClass` 오버라이드 및 `drawsAsynchronously = true` 설정 등을 통해 GPU/하드웨어 디코딩 경로가 정상적으로 동작함을 판정했습니다. (2) **개선 후보 1 (옵저버 주기 디커플링 & 플레이헤드 보간)**: 재생 주기 옵저버를 30Hz 이하로 완화하여 메인 스레드 갱신 틱을 낮추고, 디스플레이 렌더 영역에서는 프레임 보간으로 플레이헤드 스무싱 처리. (3) **개선 후보 2 (메인 큐 갱신 디바운스 및 격리)**: 재생 시간 갱신 시 전체 뷰 갱신을 억제하고 자막 전환 등 주요 시점에만 선택적으로 UI 레이아웃 갱신. (4) **개선 후보 3 (진단 로깅 억제 및 비동기 분리)**: `emitPlaybackDiagnostic` 연산(JSON 포매팅 포함)을 백그라운드로 이격하고 재생 중 중복 진단 억제.
  - **덱스 판정**: 수정채택. AVPlayerLayer GPU 경로 확인 결론과 후보 2의 메인 큐 갱신 격리 방향을 채택했고, 120Hz를 유지한 채 time observer의 불필요한 MainActor hop과 same-frame active subtitle sync cache rebuild를 먼저 제거했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_video_playback_gpu_path_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_video_playback_gpu_path_20260625.md)

## 🔍 108. post-build73 next optimization candidate review (2026-06-25)
- **내용**: Build 73 이후 실제 구현 가능한 저위험 성능 최적화 후보군을 분석하고, 구현 금지 대상과 구현 가능 대상을 분류하여 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **구현 금지**: `TimelineMetalSurfaceView` CADisplayLink coalescing 및 scheduleDraw 변경(과거 퇴행이 증명됨), playhead vertex ring buffer(의존성 및 복잡도 대비 실익 미미). (2) **구현 가능 저위험**: `TimelineRenderPacket` vertex array `reserveCapacity` 할당(bounds checking 및 동적 재할당 차단으로 C-style raw pointer 대비 안전), Grid/VAD static geometry buffer 격리(static rebuild 버퍼 크기 최소화), `InteractionDiagnosticsLogger` background queue 직렬화 이격.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_post_build73_optimization_candidate_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_post_build73_optimization_candidate_20260625.md)

## 🔍 107. Build 73 blur VAD snap aggressive performance (2026-06-25)
- **내용**: 실행 중인 Build 73 hotfix에 대한 support review를 수행하여 자막 세그먼트 흐림 현상, singleEdgeMove 시 VAD 스냅 차단 및 1시간 내 가능한 공격적 성능 개선 후보를 기획하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **자막 세그먼트 흐림**: `TimelineMetalSurfaceView`에서 `contentsScale` 동기화가 누락되어 이중 스케일링으로 흐려지는 원인을 짚었으며, 얇은 선 그리기 시 pixelAlignedRect 오프셋 헬퍼를 분리하는 정밀 선명도 픽셀 정렬 가이드라인을 제시했습니다. (2) **singleEdgeMove snap 차단**: `SubtitleBoundarySnapFeedback`에서 `behavior == .singleEdgeMove` 시 `speechRanges`로 빈 배열 `[]`을 넘겨 VAD 스냅을 차단하는 극소 위험 대안을 도출했습니다. (3) **성능 개선 후보**: 세그먼트 블록의 `.id` 고정화를 통한 SwiftUI 뷰 트리 파괴 방지(후보 A) 및 array append bounds checking 우회를 위한 unsafe pointer 최적화(후보 B)를 비교 분석하고 위험도를 평가했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_build73_hotfix_performance_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_build73_hotfix_performance_20260625.md)

## 🔍 106. Build 71 CPU first-pass dirty tree cache candidate audit (2026-06-25)
- **내용**: 현재 dirty tree의 CPU first-pass 결과(cpu_p95 69.0)가 official baseline 대비 실패한 상황에서, 플레이헤드 단독 이동 시 visibleBlocks/visibleBlockLayouts strict invalidation cache 후보 적용의 타당성을 분석했습니다.
- **조치 결과**:
  - **검토 결과**: **보류 (DEFER)** 판정. (1) 시뮬레이터 CPU 지표의 높은 환경 노이즈로 인해 official baseline과의 신뢰성 있는 비교가 불가능하여, fresh-session baseline 재구축이 선행되어야 합니다. (2) `visibleTimelineBlocks`와 layout의 결합을 분리하여 `playheadContentX` 변경 시에만 캐시 미스를 방지하는 키 분리 설계가 먼저 정밀 검증되어야 합니다. (3) **최소 검증 게이트**: 시뮬레이터 shutdown-all 또는 실기기 iPad를 통한 cooled baseline 갱신, playhead 단독 변경 시 hit 및 viewport 변경 시 무효화를 확인하는 `SubtitleFrameTrackBlockCacheTests` 구현을 정의했습니다.
  - **덱스 판정**: 수정채택. cooled pre-cache metric을 먼저 확보한 뒤, playhead-only 변경은 hit하고 viewport/content geometry 변경은 miss하는 `SubtitleFrameTrackVisibleLayoutCache` 정책 테스트와 런타임 캐시를 적용했습니다. 최종 11-inch Metal playback metric `2026-06-25T101602Z...`는 diagnostics baseline 대비 comparator `status=pass`입니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playhead_only_cache_candidate_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playhead_only_cache_candidate_20260625.md)

## 🔍 105. build71 playback CPU 80-98 percent improvement meeting (2026-06-25)
- **내용**: 최신 iCloud build 71 로그의 재생 중 고빈도 포커스/레이아웃 이벤트 폭발(burst)과 높은 CPU p95(94.4%) 현상을 분석하여 근본적인 개선 방향을 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **안전한 개선안**: 고빈도 `input_text_focus` 및 `control_column_height` 로깅의 디바운싱 및 background queue 직렬화 이격, 레이아웃 높이 진동 갱신 디바운싱(Hysteresis 가드) 설정. (2) **리스크 큰 개선안**: 광고 배너 고정 및 키보드 애니메이션 중 scroll-follow 비활성화. (3) **버릴 아이디어**: scheduleDraw main-thread 동기 호출 강제(기각됨), playhead vertex shader 전환. (4) **실행 순서**: 로깅 비동기 이격 -> 높이 Hysteresis 가드 적용 -> Time Profiler 실측 및 Baseline 설정 순서 제시.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_cpu_improvement_meeting_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_cpu_improvement_meeting_20260625.md)

## 🔍 104. edit-mode handle parity and SwiftUI UI stutter triage (2026-06-25)
- **내용**: 최신 iCloud build 71 로그를 분석하여 편집모드와 일반모드의 핸들 영역 터치 타겟 너비의 구조적 차이와 SwiftUI UI stutter(버벅임)를 유발하는 뷰 트리 재생성 원인을 분석하고 경량화 후보를 도출했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **터치 타겟 축소**: 일반모드의 72pt 대비 편집모드에서는 16pt로 대폭 축소되어 조작 감도가 떨어지는 원인을 파악했습니다. (2) **뷰 트리 재빌드**: 편집모드 스위칭 시 세그먼트 바디의 `.id`가 변경되어 전체 뷰가 Deinit/Init되는 구조적 병목을 규명했습니다. (3) **대안 제안**: ID 스위칭을 제거하여 뷰 트리를 보존하고, 편집모드의 최소 터치 타겟 크기를 32pt 등으로 확보할 것을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_edit_mode_handles_stutter_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_edit_mode_handles_stutter_20260625.md)

## 🔍 103. current dirty tree closeout risk audit (2026-06-25)
- **내용**: 현재 적용된 dirty tree를 대상으로 `implementation_plan.md`/`optimize.md` 의 순차 실행 closeout을 위한 가이드라인 totalFrames, edit-mode playback focus follow, Phase8 스크립트 비교 무결성 관점의 False-Confidence Risk를 `서린` 관점으로 감사하고 요약했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **totalFrames**: singleEdgeMove 내부 totalFrames 불일치 시 스냅 위치 어긋남 은폐 리스크가 있습니다. (2) **focus follow**: 재생 시작 시 bottom 강제 정렬에 따라, 키보드 간섭으로 위젯이 화면에서 여전히 안 보이는 Height Overflow와 재생 시 자막 셀 전환에 따른 뷰포트 Jitter 현상이 UI 테스트에서 탐지되지 않고 패스될 리스크를 짚었습니다. (3) **Phase8 비교 무결성**: compare 스크립트가 허용하는 low-cardinality tolerances(realloc, trace count 등) 및 +/-1초 타임 윈도우 오차로 인해, 실제 성능 Regressions가 유입되었음에도 False-Pass를 반환할 수 있는 위험을 보고했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_current_dirty_tree_closeout_risk_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_current_dirty_tree_closeout_risk_20260625.md)

## 🔍 102. Taption guide/focus fixes patch audit (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` iCloud 로그와 현재 변경된 dirty focus/guide fix 코드를 대상으로 1) 스냅 가이드라인 튐, 2) 편집 모드 자막 위젯 포커스 이탈 방지 패치의 안전성을 `한결` 관점으로 감사하고 10줄 Handoff 파일로 요약해 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **가이드선 튐**: `isBoundaryWholeMovePreview` 가드로 `singleEdgeMove` 시에도 preview ranges가 뷰에 잘 전달되어 락이 풀림을 확인했으나, 120Hz 드래그 시 스냅 연산 렌더 틱이 돌게 되어 frame drop(stutter) 우려가 상존합니다. (2) **포커스 유실**: `editingTargetToPreserveDuringPlaybackStart`로 재생 중 포커스를 보존하고 `playbackTimelineSelection` 시 `.bottom` 정렬을 강제했으나, 키보드가 뷰를 가릴 때 셀이 물리적으로 화면 밖으로 이탈하는 Height Overflow 위협이 남음을 확인했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_patch_audit_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_patch_audit_20260625.md)

## 🔍 101. TimelineMetalSurfaceView P2/P4 next-candidate audit (2026-06-25)
- **내용**: `implementation_plan.md`/`optimize.md` 상에서 기각(rejected)된 4대 후보군(scheduleDraw immediate, static-only skip, displayScale caching, playhead shader)을 반복하지 않는 다음 타겟으로 2개의 신규 P2/P4 성능 개선 후보를 `한결` 관점으로 코드 검색 및 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Static Vertex Append Loop Pointer 최적화 (P4)**: `replaceStaticVertices` 내에서 수행되는 Swift Array의 `append` bounds checking을 `withUnsafeMutableBufferPointer` C-style raw pointer offset 쓰기로 우회하여 CPU bound 오버헤드를 극소화하는 방안, (2) **Viewport-Independent Background Grid Vertex Cache 분리 (P2/P4)**: 스크롤 틱마다 무효화되는 static geometry 버퍼 재생성(rebuild) 과정에서 뷰포트 스크롤과 무관한 격자선/VAD floor 레이어를 분리하고 multiple vertex buffers로 바인딩하여 렌더링하도록 렌더 패스를 격리하는 방안을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_timeline_metal_next_p2_p4_candidates_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_timeline_metal_next_p2_p4_candidates_20260625.md)

## 🔍 100. Taption iCloud log regression evidence - sequence & field level (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` 최신 iCloud 로그를 기반으로 1) 오른쪽 자막 이동 시 가이드 선 튐 원인, 2) 편집 모드 자막 위젯 포커스 이탈/소실 원인을 이벤트 순서 및 특정 필드 값 매핑 기준으로 `서린` 관점으로 정밀 조사하고 진단했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **오른쪽 자막 튐**: 드래그 프리뷰 업데이트 시 `"adjusted_target_frame"`은 실시간 갱신되지만, UI 좌표인 `"segment_move_cursor_frame"`은 시작 시점 값(`226` 등)으로 고정되어 락되어 있다가 드래그 프레임이 바뀌는 특정 시점에 갑자기 `"segment_move_cursor_frame"`이 점프하는 원인을 짚어냈습니다. (2) **자막위젯 포커스 소실**: 타임라인 내비게이션(`"action":"timeline_user_navigation"`)이 발생하는 즉시 `"cancels_pending_text_editing_transfer":true`가 트리거되어 `"phase":"focus_transfer_cancelled"`로 포커스가 취소되고, 곧이어 `"timeline_viewport_offset_x"`가 급격히 이동하며 텍스트 에디터 윈도우가 떨어져(`"active_text_view_window_attached":false`) 위젯이 뷰포트 화면 밖으로 이탈하여 유실되는 순서를 확인했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_field_sequence_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_field_sequence_20260625.md)

## 🔍 99. Taption iCloud log regression evidence (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` 최신 iCloud 로그를 기반으로 자막 경계 드래그 튐 현상(`singleEdgeMove` jump) 및 편집 모드 자막 위젯 포커스 이탈/소실 결함에 대해 `서린` 관점으로 False-Confidence Risk를 감사하고 진단했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **singleEdgeMove 스냅 튐**: 드래그 가이드라인 실시간 갱신 차단 가드 제거 시 매 프레임 스냅 연산으로 인한 **타임라인 드랍 프레임(stutter)** 유발 가능성이 큽니다. (2) **자막위젯 포커스 소실**: 포커스 취소 트리거를 무조건 막을 시 위젯이 뷰포트 스크롤 영역 밖으로 벗어난 상황에서도 키보드가 남는 **Ghost Focus** 상태로 유지될 리스크가 있어, 위젯 자동 팔로우 스크롤(`timeline_selection_follow_behavior`) 정합성을 함께 검증해야 함을 분석했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_false_confidence_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ipad_log_move_guide_focus_false_confidence_20260625.md)

## 🔍 98. release 01.00.16 changed files review (2026-06-25)
- **내용**: `01.00.16 (66)` 릴리즈 전 changed Swift/tests/docs를 대상으로 timeline scrub highlight, portrait touch-widget bottom line, Metal default/perf trace, keyboard hide, version/doc consistency, TestFlight readiness를 `서린` 관점으로 리뷰했습니다.
- **조치 결과**:
  - **검토 결과**: (1) scrub highlight와 portrait bottom-line 지적은 Dex가 이미 반영한 변경 전 기준의 stale finding으로 판정했습니다. (2) keyboard hide의 no-`didHide` freeze 위험은 `explicitKeyboardHideIntentLifetime`로 무한 락은 아니지만 테스트가 부족한 것으로 보아 보강 대상으로 채택했습니다. (3) Metal pixel alignment jitter 가능성은 release validation에서 `TimelineRenderPacketTests`, generic build, TestFlight package proof로 묶고, 향후 iPad artifact가 있으면 performance trace로 재검증하는 residual risk로 분리했습니다.
  - **덱스 판정**: 수정 채택. `EditorTextInputNavigationControllerTests/explicitKeyboardHideIntentExpiresWithoutDidHideNotification`를 추가했고, release 문서와 TestFlight proof를 build `66` 기준으로 갱신했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md)

## 🔍 97. TimelineInputOverlayView/SubtitleFrameTrackView boundary input regression 진단 (2026-06-24)
- **내용**: v01.00.15 release/tag 기준으로 현재 dirty 변경 중 자막 길이 조정, 다이아몬드 조정, singleEdgeMove 자막 이동이 차단되거나 오동작할 수 있는 입력 routing/Metal boundary chrome 차이를 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **비편집 상태 시 타겟 누락**: `SubtitleFrameTrackView`에서 `boundaryInputTargets`를 빌드할 때, 자막 편집 중이 아닐 때(`preservesKeyboardOnTouch == false`)는 다이아몬드/화살표 타겟이 배열에 포함되지 않아, UIKit overlay 활성화 및 SwiftUI 핸들 뷰 unmount 상황에서 터치가 무시되는 결함을 파악했습니다. (2) **singleEdgeMove 롱프레스 취소**: `TimelineInputOverlayView` 내 롱프레스 travel 임계치(`10pt`)가 너무 협소하여 미세 지터에 의해 `singleEdgeMove` 진입이 원천 차단되는 결함을 분석했습니다. (3) **Tolerance 및 캡처 불일치**: `TimelineInputRouter.hitTest`가 28pt tolerance 범위 내로 boundaryHandle을 감지하더라도, 실제 `boundaryHandleTarget(at:)` rect contains 검사를 통과하지 못해 `hasBoundaryInputTarget = false`가 되어 passThrough 관통이 발생하는 정합성 충돌을 확인했습니다.
  - **최적화 대책**: `TimelineRenderPerformanceTuning`의 `defaultUsesUIKitTimelineInputOverlay` 및 `defaultUsesMetalBoundaryHandleChrome` 플래그를 `false`로 되돌리는 rollback 경로를 명시하고, 대안으로 비편집 모드 시 target 상시 탑재, 롱프레스 threshold 완화 및 hitTest/target 판정 일치화 등의 안전한 fix 지점을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_input_regression_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_input_regression_20260624.md)

## 🔍 96. P0 trace foundation hook 안전성 및 테스트 누락 위험 진단 (2026-06-24)
- **내용**: 5대 핵심 타임라인 구성 클래스(TimelineMetalSurfaceView, TimelineRenderPacket, TimelineViewportCanvas, EditorCanvasView, EditorTextInputNavigationController) 내의 P0 trace hook 안전 삽입 위치 및 XCTest 자동화 검증 누락 위험을 `서린` 관점으로 검토하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **TimelineMetalSurfaceView**: `draw(in:)` 내부 buffer rebuild 진입부, 120Hz 루프 block 지터 방지를 위한 async queue 격리 필요성 도출. (2) **TimelineRenderPacket**: `make` 메서드 및 `SegmentPrimitiveCache` 캐시 미스 구역, rate-limiting 없는 logging 시 memory overflow 위험 진단. (3) **TimelineViewportCanvas**: displayLink tick/Hitch 감지 구역, pause 상태 transition 시 로깅 누락 탐지. (4) **EditorCanvasView**: keyboardWillHide/DidHide early guard 후속 지점, `.onDisappear` 시 펜딩 task 취소 누락으로 인한 leak 분석. (5) **EditorTextInputNavigationController**: registration/request phase 결정 구역, 비동기 retention 타이머 다중 arming 시 Data Race(TSAN) 위험 규명.
  - **최적화 대책**: 스레드 안전성(async offloading, log rate-limiting)과 dynamic lifetime 관리를 trace foundation 구현 규칙에 필수로 가미할 것을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_trace_foundation_hooks_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_trace_foundation_hooks_20260624.md)

## 🔍 95. implementation_plan.md 및 optimize.md 내 trace/log 계획 및 동시 적용 기획 (2026-06-24)
- **내용**: 두 성능 설계 문서에 추가할 Metal 최적화, UI tracking, keyboard hide root-cause에 대한 구체적인 로깅 설계 및 동시 실행 매트릭스를 `서린` 관점으로 기획하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Metal 최적화**: 렌더 스킵과 파이프라인 재구성 횟수를 추적하는 `timeline_metal_drawable_skip`, `timeline_metal_pipeline_rebuilt` 이벤트, (2) **UI tracking**: 레이아웃 변화와 boundary drag 생명주기를 트랙하는 `input_trackpad_control_layout`, `input_subtitle_boundary_handle` 이벤트, (3) **Keyboard hide**: registration과 explicit hide lifecycle을 추적하는 `input_text_navigation_lifecycle`, `input_editor_trace` 이벤트를 설계하여 각 owner를 규명하고, UI/UX 간섭 검증 게이트 누락 위험을 분석했습니다.
  - **최적화 대책**: 제스처 트래킹과 드로어블 스킵 로깅은 MainActor/background로 격리되어 **동시 적용 가능**하나, 키보드와 에디터 트레이싱은 view 리빌드와 focus transition 락을 공유하므로 **순차적 검증**이 필요함을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_trace_log_planning_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_trace_log_planning_20260624.md)

## 🔍 94. implementation_plan.md 및 optimize.md 내 UI/UX 간섭 방지 및 순수 성능 개선 항목 분리 기획 (2026-06-24)
- **내용**: 성능 최적화 과정에서 불필요한 UI/UX 변경 및 기능 간섭을 방지하기 위해, 두 성능 설계 문서 내에서 UI/UX 종속 항목과 순수 렌더링 성능 최적화 대상을 `한결` 관점으로 분리하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 경계/다이아몬드/이동 제스처 터치 반응성 및 렌더링 정합성, 키보드 hide 보존 등의 항목은 단순 성능 최적화 시 UI/UX 및 라이프사이클을 훼손할 우려가 높으므로 "동작 변경 금지(Non-Regression) 검증 대상"으로 완전 격리해야 함을 진단했습니다. (2) 순수 성능 개선 대상으로 삼아야 할 P0/P1 계획 항목으로 (P0) 렌더 패킷 및 캐시 무효화 주기 최적화(static geometry rebuild count 조율), (P1) Metal 렌더러 드로어블 스킵 및 프레임 레이트 조율(drawable skip count 및 CPU p95% 최적화)을 도출했습니다.
  - **최적화 대책**: 다음 작업자가 성능 개선 패치를 작성할 때 UI/UX 흐름이나 레이아웃을 직접 변경하지 못하도록 두 분류를 엄격히 제한하고, 성능 및 드랍 프레임 메트릭 수집기 결합도 분리할 것을 handoff로 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_performance_planning_separation_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_performance_planning_separation_20260624.md)

## 🔍 93. Timeline stale chrome & keyboard hide latest iPad logs 분석 (2026-06-24)
- **내용**: 드래그 종료 시점의 빨간/점선 preview chrome 잔상 결함 및 explicit keyboard hide 실행 시 키보드가 재등장하는 stale focus loop 현상을 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Stale Chrome**: 드래그 릴리즈 시 `boundaryDragPreviewFrameRanges`가 즉시 `nil`이 되나, 비동기 모델 업데이트 완료 및 `renderFingerprint`가 갱신되기 전 과도기 렌더 틱에서 `blockCache`가 `renderFingerprint` 일치로 인해 드래그 전 위치의 stale cached collection을 리턴하여 Metal 렌더링에 잔상이 남거나 이전 상태로 튕기는 타이밍 경쟁을 파악했습니다. (2) **Keyboard Hide**: explicit hide 발생 시 `shouldFinalize`가 `false`가 되어 `did_hide_preserved` 상태로 갈 때, `preservedPendingTimelineFocusSegmentID`가 존재해 포커스 재획득 타이머(`preserveRecentTimelineFocusGraceKeyboardCollapse`)가 rearm을 시도하면서 키보드가 다시 올라오는 stale focus loop를 규명했습니다.
  - **최적화 대책**: `blockCache` 비교 키에 `frameRanges == nil` 여부나 preview 만료 토큰을 추가해 stale cache 반환을 막고, explicit hide 인텐트 도중에는 `preservedPendingTimelineFocusSegmentID`를 즉시 소멸시켜 포커스 재획득 타이머 작동을 원천 차단하는 대책을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md)

## 🔍 92. Metal default backend switch 롤백 리스크 및 영속 저장 흐름 검토 (2026-06-24)
- **내용**: Metal default backend switch 작업에 따른 롤백(fallback) 안정성과 런타임 저장(UserDefaults override) 권한 차단 등의 보안 리스크를 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 영속 launch override는 `supportsInternalBuildControls`로 내부/TestFlight 계열에 제한됨을 확인했습니다. (2) SwiftUI fallback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지됩니다. (3) Render-Only Candidate 테스트/launch helper 정리는 기본 Metal 전환 후에도 rollback proof에 사용할 수 있습니다.
  - **최적화 대책**: override 격리와 fallback 확인 포인트는 채택합니다. 다만 handoff의 “기본 backend가 `.swiftui`로 유지된다” 판단은 전환 전 stale 판단이므로 채택하지 않습니다.
  - **덱스 판정**: 수정채택.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md)

## 🔍 91. Taption P0 boundary-crossing stutter and explicit keyboard hide plan (2026-06-24)
- **내용**: boundary drag stutter 및 explicit keyboard hide preservation 결함의 최고 위험 소유자 경로와 focused test 목록을 정리한 handoff 계획을 수립했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `SubtitleFrameTrackView`의 `blockCache` 비교 키에 `frameRanges`가 포함되어 있어 드래그 매 프레임마다 캐시 미스 및 blocks 재작성이 유발되는 stutter 원인, (2) `will_hide` 시점의 text input registration 소멸에도 불구하고 timeline focus reacquisition이 hide를 보존 상태로 락시키는 keyboard hide preservation 원인을 분석했습니다.
  - **최적화 대책**: 캐시 키에서 드래그 시 변동하는 frameRanges를 격리하고, `EditorTextInputNavigationController`에 명시적 hide를 식별/분리하는 예외 처리를 제안했습니다.
  - **덱스 판정**: 수정 채택. Cache-key churn 진단을 반영해 `SubtitleFrameTrackBlockCache`를 안정 base cache + preview frame overlay 구조로 수정했고, explicit keyboard hide 우선순위도 함께 반영했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md)

## 🔍 90. launch/autosave ad-ordering unit failures 테스트 실패 원인 진단 및 대응 제안 (2026-06-24)
- **내용**: 런칭 광고 재귀 호출과 복구 전면 광고 duplicate placement로 인한 유닛 테스트 실패를 진단하고 대응책을 제시했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `onAppear` 시점에 기동된 첫 번째 런칭 광고 Task가 펜딩 중인 상황에서 비동기 premium restore가 완료되어 `applyRemoveAdsStoreKitResult`가 `scheduleLaunch`를 재차 호출할 때, `didAttempt` 플래그 중복으로 인해 `resolveLaunchInterstitialOrdering()`이 실행되어 blocking이 조기 해제되는 문제, (2) 런칭 광고가 완료되지 않은 상황에서 `requestSubtitleAutosaveRecoveryRestore`가 호출되어 중복 광고로 실패 처리된 후 조기 자막 복구가 일어나는 문제를 진단했습니다.
  - **최적화 대책**: `scheduleLaunch` 내부에서 런칭 광고가 이미 동작 중인 경우 조기 해제 분기 진입을 방지하는 가드를 추가하고, 테스트 상에서 `requestSubtitleAutosaveRecoveryRestore` 호출 전 런칭 광고 종료(`completeShow`)를 보장하도록 Rebaseline을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md)

---

> [!NOTE]
> #89 이전 세션 완료 이력은 [jammini_history_complete.md](jammini_history_complete.md) 아카이브 파일에 이관 보존되어 있습니다.
