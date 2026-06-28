# jammini_history_complete.md

## 목적
- `jammini_history.md`에서 오래된 잼민이 히스토리 내역을 분리 보관하는 아카이브 파일이다.
- 이 파일은 과거 Codex 인수인계 내역을 참조할 때만 사용한다.

## 이관 메모
- 2026-06-27 기준으로 `jammini_history.md`의 #90~#112 완료 세션을 이관 보존한다.

---

## 🔍 112. NLE cut detected background pre-scan support 설계 분석 및 검토 (2026-06-27)
- **내용**: sidecar가 없는 일반 영상 import/open 직후 background low-resolution pre-scan으로 `cut_detected` 후보를 만들 때의 아키텍처 Seam, 위험 파일, 최소 테스트/로그 proof 요건을 `한결` 관점으로 검토하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **아키텍처 Seam**: `applyVideoMetadata` 진입점에서 백그라운드 태스크를 실행하고, `ContentViewModel` 내 `videoCutPreScanTask` 멤버로 태스크의 수명주기를 취소/제어하며, 완료 시 `@MainActor`에서 `timelineCutBoundaryCandidates`를 일괄 갱신하는 접점을 설계했습니다. (2) **위험 파일**: 다중 미디어 교체 시 스캔 오버랩 위험 및 자막 드래그 제스처 세션 도중 스냅 후보가 동적으로 변경되어 UI 튕김이나 crash를 유발하는 위험을 포착했습니다. (3) **최소 테스트/로그 Proof**: 스캔 상태(`started`/`completed`/`cancelled`) 로깅 규격 및 극단적 크기, 프레임 정렬 유효성 검증을 위한 unit test 케이스, 재생 중 스캔을 일시정지하여 120Hz Hitch를 예방하는 dynamic scheduler of the real-device proof 요건을 기획했습니다.
  - **최적화 대책**: 드래그 세션 시작 시 Snap Candidate 리스트를 스냅샷으로 락(Lock)하는 방어 설계와 재생 시 pre-scan을 연기(Defer)하는 dynamic load control을 제안했습니다.
  - **덱스 판정**: 수정채택. `applyVideoMetadata` 이후 background scanner seam, ContentViewModel-owned task lifecycle, low-resolution `AVAssetImageGenerator` detector, start/completed/stale/cancelled logs, focused tests, and connected-iPad proof는 C76에 반영. playback-aware scheduler와 drag-session candidate snapshot lock은 visual/performance proof에서 필요성이 확인되면 후속 적용.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_nle_cut_scan_support_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_nle_cut_scan_support_20260627.md)

## 🔍 111. Whisper_STT progressive recognition 완료 주장 및 proof gaps 진단 (2026-06-27)
- **내용**: 71e1844e 및 c6768a38 커밋으로 반영된 Whisper progressive recognition 기능 완료 주장에 필요한 증거와 false-confidence risk를 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **사용자 편집 Overwrite 유실 리스크**: 직접 텍스트/타이밍 입력에는 보호 훅이 있었지만 경계 드래그, 세그먼트 이동, Slice/Split, merge 등 `subtitles = rows` 경로 일부는 보호 range 갱신을 우회할 수 있어, 후속 윈도우 인식 스냅샷이나 지연(late) 도착 패킷에 의해 사용자가 맞춘 자막이 machine 자막으로 Overwrite될 위험을 식별했습니다. (2) **성능/반응성 검증 공백**: 백그라운드 WhisperKit ANE/CoreML 연산 시 실기기 CPU/메모리 부하 상태에서 사용자 재생/스크럽/편집 시의 Hitch Rate 및 touch jitter 메트릭이 누락되었습니다. (3) **시뮬레이터 검증의 한계**: Jetsam 메모리 크래시나 iOS 백그라운드 서스펜션(eviction) 라이프사이클 복구 검증이 시뮬레이터에서는 수행될 수 없음을 분석했습니다. (4) **실기기 로그 부재**: lock state로 인해 실기기 로그가 정상 수집되지 않았음을 경고했습니다.
  - **최적화 대책**: 타이밍 및 슬라이스 등 모든 사용자 조작 발생 시 protection mapping 갱신 연동 패치와, 기기 잠금 해제 상태의 실기기 interactive proof 수집을 보완 대책으로 제안했습니다.
  - **덱스 판정**: 수정 채택. `registerSubtitleEdit(before:)` 중앙 후크로 text/timing/split/merge/drag 계열 progressive row 변경 보호를 보강하고, WhisperKit decoding의 미사용 word timestamp 계산을 비활성화해 속도 개선 proof를 재실행했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_whisper_progressive_proof_gaps_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_progressive_proof_gaps_20260627.md)

## 🔍 110. GPU compositor offload patch review (2026-06-25)
- **내용**: `LightweightVideoPlayerView` 및 `SegmentTimelineChromeStyleResolver` 변경 사항에 대해 코덱 등록 제거, AVPlayerLayer compositor 플래그 고정, SubtitleSegmentTrackCanvasLayer의 비동기 드로잉 전환이 blur-free 01.00.15 chrome/input contract나 playback responsiveness를 깨뜨릴 수 있는지 감사하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **코덱 등록 제거**: `updateUIView` 내 글로벌 디코더 재등록 제거는 성능상 이점이 크며 타당함(Adopt). (2) **compositor 플래그 고정**: `drawsAsynchronously = true` 등은 기기 회전 시 화면 찢어짐이나 스터터를 방지하는 핵심 고정이므로 유지 필수(Hold). (3) **비동기 드로잉 전환**: `Canvas(rendersAsynchronously: true)` 전환은 성능을 개선하지만 드래그/스크롤 시 렌더링 프레임 불일치로 자막 테두리 번짐(Blur) 리스크를 야기하므로 실기기 검증 전까지 보류 권장(Hold).
  - **덱스 판정**: 수정채택. `updateUIView` 코덱 등록 제거와 `AVPlayerLayer` compositor 플래그 고정은 채택했고, `Canvas(rendersAsynchronously: true)`는 01.00.15 blur-free chrome 계약을 깨뜨릴 위험이 있어 되돌리고 보류했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_gpu_compositor_offload_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_gpu_compositor_offload_20260625.md)

## 🔍 109. video playback GPU path and CPU 90 percent bottleneck review (2026-06-25)
- **내용**: `LightweightVideoPlayerView`의 `AVPlayerLayer` GPU 가속 정상 사용 상태를 확인하고, 120Hz ProMotion 환경 하에서의 CPU 90% 병목 현상 완화를 위한 공격적이지만 안전한 개선 후보 3개를 기획 및 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **AVPlayerLayer GPU 가속 검증**: `LightweightPlayerLayerView`의 `layerClass` 오버라이드 및 `drawsAsynchronously = true` 설정 등을 통해 GPU/하드웨어 디코딩 경로가 정상적으로 동작함을 판정했습니다. (2) **개선 후보 1 (옵저버 주기 디커플링 & 플레이헤드 보간)**: 재생 주기 옵저버를 30Hz 이하로 완화하여 메인 스레드 갱신 틱을 낮추고, 디스플레이 렌더 영역에서는 프레임 보간으로 플레이헤드 스무싱 처리. (3) **개선 후보 2 (메인 큐 갱신 디바운스 및 격리)**: 재생 시간 갱신 시 전체 뷰 갱신을 억제하고 자막 전환 등 주요 시점에만 선택적으로 UI 레이아웃 갱신. (4) **개선 후보 3 (진단 로깅 억제 및 비동기 분리)**: `emitPlaybackDiagnostic` 연산(JSON 포매팅 포함)을 백그라운드로 이격하고 재생 중 중복 진단 억제.
  - **덱스 판정**: 수정채택. AVPlayerLayer GPU 경로 확인 결론과 후보 2의 메인 큐 갱신 격리 방향을 채택했고, 120Hz를 유지한 채 time observer의 불필요한 MainActor hop과 same-frame active subtitle sync cache rebuild를 먼저 제거했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_video_playback_gpu_path_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_video_playback_gpu_path_20260625.md)

## 🔍 108. post-build73 next optimization candidate review (2026-06-25)
- **내용**: Build 73 이후 실제 구현 가능한 저위험 성능 최적화 후보군을 분석하고, 구현 금지 대상과 구현 가능 대상을 분류하여 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **구현 금지**: `TimelineMetalSurfaceView` CADisplayLink coalescing 및 scheduleDraw 변경(과거 퇴행이 증명됨), playhead vertex ring buffer(의존성 및 복잡도 대비 실익 미미). (2) **구현 가능 저위험**: `TimelineRenderPacket` vertex array `reserveCapacity` 할당(bounds checking 및 동적 재할당 차단으로 C-style raw pointer 대비 안전), Grid/VAD static geometry buffer 격리(static rebuild 버퍼 크기 최소화), `InteractionDiagnosticsLogger` background queue 직렬화 이격.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_post_build73_optimization_candidate_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_post_build73_optimization_candidate_20260625.md)

## 🔍 107. Build 73 blur VAD snap aggressive performance (2026-06-25)
- **내용**: 실행 중인 Build 73 hotfix에 대한 support review를 수행하여 자막 세그먼트 흐림 현상, singleEdgeMove 시 VAD 스냅 차단 및 1시간 내 가능한 공격적 성능 개선 후보를 기획하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **자막 세그먼트 흐림**: `TimelineMetalSurfaceView`에서 `contentsScale` 동기화가 누락되어 이중 스케일링으로 흐려지는 원인을 짚었으며, 얇은 선 그리기 시 pixelAlignedRect 오프셋 헬퍼를 분리하는 정밀 선명도 픽셀 정렬 가이드라인을 제시했습니다. (2) **singleEdgeMove snap 차단**: `SubtitleBoundarySnapFeedback`에서 `behavior == .singleEdgeMove` 시 `speechRanges`로 빈 배열 `[]`을 넘겨 VAD 스냅을 차단하는 극소 위험 대안을 도출했습니다. (3) **성능 개선 후보**: 세그먼트 블록의 `.id` 고정화를 통한 SwiftUI 뷰 트리 파괴 방지(후보 A) 및 array append bounds checking 우회를 위한 unsafe pointer 최적화(후보 B)를 비교 분석하고 위험도를 평가했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_build73_hotfix_performance_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_build73_hotfix_performance_20260625.md)

## 🔍 106. Build 71 CPU first-pass dirty tree cache candidate audit (2026-06-25)
- **내용**: 현재 dirty tree의 CPU first-pass 결과(cpu_p95 69.0)가 official baseline 대비 실패한 상황에서, 플레이헤드 단독 이동 시 visibleBlocks/visibleBlockLayouts strict invalidation cache 후보 적용의 타당성을 분석했습니다.
- **조치 결과**:
  - **검토 결과**: **보류 (DEFER)** 판정. (1) 시뮬레이터 CPU 지표의 높은 환경 노이즈로 인해 official baseline과의 신뢰성 있는 비교가 불가능하여, fresh-session baseline 재구축이 선행되어야 합니다. (2) `visibleTimelineBlocks`와 layout의 결합을 분리하여 `playheadContentX` 변경 시에만 캐시 미스를 방지하는 키 분리 설계가 먼저 정밀 검증되어야 합니다. (3) **최소 검증 게이트**: 시뮬레이터 shutdown-all 또는 실기기 iPad를 통한 cooled baseline 갱신, playhead 단독 변경 시 hit 및 viewport 변경 시 무효화를 확인하는 `SubtitleFrameTrackBlockCacheTests` 구현을 정의했습니다.
  - **덱스 판정**: 수정채택. cooled pre-cache metric을 먼저 확보한 뒤, playhead-only 변경은 hit하고 viewport/content geometry 변경은 miss하는 `SubtitleFrameTrackVisibleLayoutCache` 정책 테스트와 런타임 캐시를 적용했습니다. 최종 11-inch Metal playback metric `2026-06-25T101602Z...`는 diagnostics baseline 대비 comparator `status=pass`입니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playhead_only_cache_candidate_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playhead_only_cache_candidate_20260625.md)

## 🔍 105. build71 playback CPU 80-98 percent improvement meeting (2026-06-25)
- **내용**: 최신 iCloud build 71 로그의 재생 중 고빈도 포커스/레이아웃 이벤트 폭발(burst)과 높은 CPU p95(94.4%) 현상을 분석하여 근본적인 개선 방향을 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **안전한 개선안**: 고빈도 `input_text_focus` 및 `control_column_height` 로깅의 디바운싱 및 background queue 직렬화 이격, 레이아웃 높이 진동 갱신 디바운싱(Hysteresis 가드) 설정. (2) **리스크 큰 개선안**: 광고 배너 고정 및 키보드 애니메이션 중 scroll-follow 비활성화. (3) **버릴 아이디어**: scheduleDraw main-thread 동기 호출 강제(기각됨), playhead vertex shader 전환. (4) **실행 순서**: 로깅 비동기 이격 -> 높이 Hysteresis 가드 적용 -> Time Profiler 실측 및 Baseline 설정 순서 제시.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_cpu_improvement_meeting_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_cpu_improvement_meeting_20260625.md)

## 🔍 104. edit-mode handle parity and SwiftUI UI stutter triage (2026-06-25)
- **내용**: 최신 iCloud build 71 로그를 분석하여 편집모드와 일반모드의 핸들 영역 터치 타겟 너비의 구조적 차이와 SwiftUI UI stutter(버벅임)를 유발하는 뷰 트리 재생성 원인을 분석하고 경량화 후보를 도출했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **터치 타겟 축소**: 일반모드의 72pt 대비 편집모드에서는 16pt로 대폭 축소되어 조작 감도가 떨어지는 원인을 파악했습니다. (2) **뷰 트리 재빌드**: 편집모드 스위칭 시 세그먼트 바디의 `.id`가 변경되어 전체 뷰가 Deinit/Init되는 구조적 병목을 규명했습니다. (3) **대안 제안**: ID 스위칭을 제거하여 뷰 트리를 보존하고, 편집모드의 최소 터치 타겟 크기를 32pt 등으로 확보할 것을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_edit_mode_handles_stutter_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_edit_mode_handles_stutter_20260625.md)

## 🔍 103. current dirty tree closeout risk audit (2026-06-25)
- **내용**: 현재 적용된 dirty tree를 대상으로 `implementation_plan.md`/`docs/nle_engine/optimize.md` 의 순차 실행 closeout을 위한 가이드라인 totalFrames, edit-mode playback focus follow, Phase8 스크립트 비교 무결성 관점의 False-Confidence Risk를 `서린` 관점으로 감사하고 요약했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **totalFrames**: singleEdgeMove 내부 totalFrames 불일치 시 스냅 위치 어긋남 은폐 리스크가 있습니다. (2) **focus follow**: 재생 시작 시 bottom 강제 정렬에 따라, 키보드 간섭으로 위젯이 화면에서 여전히 안 보이는 Height Overflow와 재생 시 자막 셀 전환에 따른 뷰포트 Jitter 현상이 UI 테스트에서 탐지되지 않고 패스될 리스크를 짚었습니다. (3) **Phase8 비교 무결성**: compare 스크립트가 허용하는 low-cardinality tolerances(realloc, trace count 등) 및 +/-1초 타임 윈도우 오차로 인해, 실제 성능 Regressions가 유입되었음에도 False-Pass를 반환할 수 있는 위험을 보고했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_current_dirty_tree_closeout_risk_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_current_dirty_tree_closeout_risk_20260625.md)

## 🔍 102. Taption guide/focus fixes patch audit (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` iCloud 로그와 현재 변경된 dirty focus/guide fix 코드를 대상으로 1) 스냅 가이드라인 튐, 2) 편집 모드 자막 위젯 포커스 이탈 방지 패치의 안전성을 `한결` 관점으로 감사하고 10줄 Handoff 파일로 요약해 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **가이드선 튐**: `isBoundaryWholeMovePreview` 가드로 `singleEdgeMove` 시에도 preview ranges가 뷰에 잘 전달되어 락이 풀림을 확인했으나, 120Hz 드래그 시 스냅 연산 렌더 틱이 돌게 되어 frame drop(stutter) 우려가 상존합니다. (2) **포커스 유실**: `editingTargetToPreserveDuringPlaybackStart`로 재생 중 포커스를 보존하고 `playbackTimelineSelection` 시 `.bottom` 정렬을 강제했으나, 키보드가 뷰를 가릴 때 셀이 물리적으로 화면 밖으로 이탈하는 Height Overflow 위협이 남음을 확인했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_patch_audit_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_patch_audit_20260625.md)

## 🔍 101. TimelineMetalSurfaceView P2/P4 next-candidate audit (2026-06-25)
- **내용**: `implementation_plan.md`/`docs/nle_engine/optimize.md` 상에서 기각(rejected)된 4대 후보군(scheduleDraw immediate, static-only skip, displayScale caching, playhead shader)을 반복하지 않는 다음 타겟으로 2개의 신규 P2/P4 성능 개선 후보를 `한결` 관점으로 코드 검색 및 기획했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Static Vertex Append Loop Pointer 최적화 (P4)**: `replaceStaticVertices` 내에서 수행되는 Swift Array의 `append` bounds checking을 `withUnsafeMutableBufferPointer` C-style raw pointer offset 쓰기로 우회하여 CPU bound 오버헤드를 극소화하는 방안, (2) **Viewport-Independent Background Grid Vertex Cache 분리 (P2/P4)**: 스크롤 틱마다 무효화되는 static geometry 버퍼 재생성(rebuild) 과정에서 뷰포트 스크롤과 무관한 격자선/VAD floor 레이어를 분리하고 multiple vertex buffers로 바인딩하여 렌더링하도록 렌더 패스를 격리하는 방안을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_timeline_metal_next_p2_p4_candidates_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_timeline_metal_next_p2_p4_candidates_20260625.md)

## 🔍 100. Taption iCloud log regression evidence - sequence & field level (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` 최신 iCloud 로그를 기반으로 1) 오른쪽 자막 이동 시 가이드 선 튐 원인, 2) 편집 모드 자막 위젯 포커스 이탈/소실 원인을 이벤트 순서 및 특정 필드 값 매핑 기준으로 `서린` 관점으로 정밀 조사하고 진단했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **오른쪽 자막 튐**: 드래그 프리뷰 업데이트 시 `"adjusted_target_frame"`은 실시간 갱신되지만, UI 좌표인 `"segment_move_cursor_frame"`은 시작 시점 값(`226` 등)으로 고정되어 락되어 있다가 드래그 프레임이 바뀌는 특정 시점에 갑자기 `"segment_move_cursor_frame"`이 점프하는 원인을 짚어냈습니다. (2) **자막위젯 포커스 소실**: 타임라인 내비게이션(`"action":"timeline_user_navigation"`)이 발생하는 즉시 `"cancels_pending_text_editing_transfer":true`가 트리거되어 `"phase":"focus_transfer_cancelled"`로 포커스가 취소되고, 곧이어 `"timeline_viewport_offset_x"`가 급격히 이동하며 텍스트 에디터 윈도우가 떨어져(`"active_text_view_window_attached":false`) 위젯이 뷰포트 화면 밖으로 이탈하여 유실되는 순서를 확인했습니다.
  - **덱스 판정**: 수정채택.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_field_sequence_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_field_sequence_20260625.md)

## 🔍 99. Taption iCloud log regression evidence (2026-06-25)
- **내용**: `TaptionLogs-20260625-142304.txt` 최신 iCloud 로그를 기반으로 자막 경계 드래그 튐 현상(`singleEdgeMove` jump) 및 편집 모드 자막 위젯 포커스 이탈/소실 결함에 대해 `서린` 관점으로 False-Confidence Risk를 감사하고 진단했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **singleEdgeMove 스냅 튐**: 드래그 가이드라인 실시간 갱신 차단 가드 제거 시 매 프레임 스냅 연산으로 인한 **타임라인 드랍 프레임(stutter)** 유발 가능성이 큽니다. (2) **자막위젯 포커스 소실**: 포커스 취소 트리거를 무조건 막을 시 위젯이 뷰포트 스크롤 영역 밖으로 벗어난 상황에서도 키보드가 남는 **Ghost Focus** 상태로 유지될 리스크가 있어, 위젯 자동 팔로우 스크롤(`timeline_selection_follow_behavior`) 정합성을 함께 검증해야 함을 분석했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_false_confidence_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_ipad_log_move_guide_focus_false_confidence_20260625.md)

## 🔍 98. release 01.00.16 changed files review (2026-06-25)
- **내용**: `01.00.16 (66)` 릴리즈 전 changed Swift/tests/docs를 대상으로 timeline scrub highlight, portrait touch-widget bottom line, Metal default/perf trace, keyboard hide, version/doc consistency, TestFlight readiness를 `서린` 관점으로 리뷰했습니다.
- **조치 결과**:
  - **검토 결과**: (1) scrub highlight와 portrait bottom-line 지적은 Dex가 이미 반영한 변경 전 기준의 stale finding으로 판정했습니다. (2) keyboard hide의 no-`didHide` freeze 위험은 `explicitKeyboardHideIntentLifetime`로 무한 락은 아니지만 테스트가 부족한 것으로 보아 보강 대상으로 채택했습니다. (3) Metal pixel alignment jitter 가능성은 release validation에서 `TimelineRenderPacketTests`, generic build, TestFlight package proof로 묶고, 향후 iPad artifact가 있으면 performance trace로 재검증하는 residual risk로 분리했습니다.
  - **덱스 판정**: 수정 채택. `EditorTextInputNavigationControllerTests/explicitKeyboardHideIntentExpiresWithoutDidHideNotification`를 추가했고, release 문서와 TestFlight proof를 build `66` 기준으로 갱신했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md)

## 🔍 97. TimelineInputOverlayView/SubtitleFrameTrackView boundary input regression 진단 (2026-06-24)
- **내용**: v01.00.15 release/tag 기준으로 현재 dirty 변경 중 자막 길이 조정, 다이아몬드 조정, singleEdgeMove 자막 이동이 차단되거나 오동작할 수 있는 입력 routing/Metal boundary chrome 차이를 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **비편집 상태 시 타겟 누락**: `SubtitleFrameTrackView`에서 `boundaryInputTargets`를 빌드할 때, 자막 편집 중이 아닐 때(`preservesKeyboardOnTouch == false`)는 다이아몬드/화살표 타겟이 배열에 포함되지 않아, UIKit overlay 활성화 및 SwiftUI 핸들 뷰 unmount 상황에서 터치가 무시되는 결함을 파악했습니다. (2) **singleEdgeMove 롱프레스 취소**: `TimelineInputOverlayView` 내 롱프레스 travel 임계치(`10pt`)가 너무 협소하여 미세 지터에 의해 `singleEdgeMove` 진입이 원천 차단되는 결함을 분석했습니다. (3) **Tolerance 및 캡처 불일치**: `TimelineInputRouter.hitTest`가 28pt tolerance 범위 내로 boundaryHandle을 감지하더라도, 실제 `boundaryHandleTarget(at:)` rect contains 검사를 통과하지 못해 `hasBoundaryInputTarget = false`가 되어 passThrough 관통이 발생하는 정합성 충돌을 확인했습니다.
  - **최적화 대책**: `TimelineRenderPerformanceTuning`의 `defaultUsesUIKitTimelineInputOverlay` 및 `defaultUsesMetalBoundaryHandleChrome` 플래그를 `false`로 되돌리는 rollback 경로를 명시하고, 대안으로 비편집 모드 시 target 상시 탑재, 롱프레스 threshold 완화 및 hitTest/target 판정 일치화 등의 안전한 fix 지점을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_boundary_input_regression_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_boundary_input_regression_20260624.md)

## 🔍 96. P0 trace foundation hook 안전성 및 테스트 누락 위험 진단 (2026-06-24)
- **내용**: 5대 핵심 타임라인 구성 클래스(TimelineMetalSurfaceView, TimelineRenderPacket, TimelineViewportCanvas, EditorCanvasView, EditorTextInputNavigationController) 내의 P0 trace hook 안전 삽입 위치 및 XCTest 자동화 검증 누락 위험을 `서린` 관점으로 검토하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **TimelineMetalSurfaceView**: `draw(in:)` 내부 buffer rebuild 진입부, 120Hz 루프 block 지터 방지를 위한 async queue 격리 필요성 도출. (2) **TimelineRenderPacket**: `make` 메서드 및 `SegmentPrimitiveCache` 캐시 미스 구역, rate-limiting 없는 logging 시 memory overflow 위험 진단. (3) **TimelineViewportCanvas**: displayLink tick/Hitch 감지 구역, pause 상태 transition 시 로깅 누락 탐지. (4) **EditorCanvasView**: keyboardWillHide/DidHide early guard 후속 지점, `.onDisappear` 시 펜딩 task 취소 누락으로 인한 leak 분석. (5) **EditorTextInputNavigationController**: registration/request phase 결정 구역, 비동기 retention 타이머 다중 arming 시 Data Race(TSAN) 위험 규명.
  - **최적화 대책**: 스레드 안전성(async offloading, log rate-limiting)과 dynamic lifetime 관리를 trace foundation 구현 규칙에 필수로 가미할 것을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_trace_foundation_hooks_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_trace_foundation_hooks_20260624.md)

## 🔍 95. implementation_plan.md 및 docs/nle_engine/optimize.md 내 trace/log 계획 및 동시 적용 기획 (2026-06-24)
- **내용**: 두 성능 설계 문서에 추가할 Metal 최적화, UI tracking, keyboard hide root-cause에 대한 구체적인 로깅 설계 및 동시 실행 매트릭스를 `서린` 관점으로 기획하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Metal 최적화**: 렌더 스킵과 파이프라인 재구성 횟수를 추적하는 `timeline_metal_drawable_skip`, `timeline_metal_pipeline_rebuilt` 이벤트, (2) **UI tracking**: 레이아웃 변화와 boundary drag 생명주기를 트랙하는 `input_trackpad_control_layout`, `input_subtitle_boundary_handle` 이벤트, (3) **Keyboard hide**: registration과 explicit hide lifecycle을 추적하는 `input_text_navigation_lifecycle`, `input_editor_trace` 이벤트를 설계하여 각 owner를 규명하고, UI/UX 간섭 검증 게이트 누락 위험을 분석했습니다.
  - **최적화 대책**: 제스처 트래킹과 드로어블 스킵 로깅은 MainActor/background로 격리되어 **동시 적용 가능**하나, 키보드와 에디터 트레이싱은 view 리빌드와 focus transition 락을 공유하므로 **순차적 검증**이 필요함을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_trace_log_planning_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_trace_log_planning_20260624.md)

## 🔍 94. implementation_plan.md 및 docs/nle_engine/optimize.md 내 UI/UX 간섭 방지 및 순수 성능 개선 항목 분리 기획 (2026-06-24)
- **내용**: 성능 최적화 과정에서 불필요한 UI/UX 변경 및 기능 간섭을 방지하기 위해, 두 성능 설계 문서 내에서 UI/UX 종속 항목과 순수 렌더링 성능 최적화 대상을 `한결` 관점으로 분리하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 경계/다이아몬드/이동 제스처 터치 반응성 및 렌더링 정합성, 키보드 hide 보존 등의 항목은 단순 성능 최적화 시 UI/UX 및 라이프사이클을 훼손할 우려가 높으므로 "동작 변경 금지(Non-Regression) 검증 대상"으로 완전 격리해야 함을 진단했습니다. (2) 순수 성능 개선 대상으로 삼아야 할 P0/P1 계획 항목으로 (P0) 렌더 패킷 및 캐시 무효화 주기 최적화(static geometry rebuild count 조율), (P1) Metal 렌더러 드로어블 스킵 및 프레임 레이트 조율(drawable skip count 및 CPU p95% 최적화)을 도출했습니다.
  - **최적화 대책**: 다음 작업자가 성능 개선 패치를 작성할 때 UI/UX 흐름이나 레이아웃을 직접 변경하지 못하도록 두 분류를 엄격히 제한하고, 성능 및 드랍 프레임 메트릭 수집기 결합도 분리할 것을 handoff로 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_performance_planning_separation_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_performance_planning_separation_20260624.md)

## 🔍 93. Timeline stale chrome & keyboard hide latest iPad logs 분석 (2026-06-24)
- **내용**: 드래그 종료 시점의 빨간/점선 preview chrome 잔상 결함 및 explicit keyboard hide 실행 시 키보드가 재등장하는 stale focus loop 현상을 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **Stale Chrome**: 드래그 릴리즈 시 `boundaryDragPreviewFrameRanges`가 즉시 `nil`이 되나, 비동기 모델 업데이트 완료 및 `renderFingerprint`가 갱신되기 전 과도기 렌더 틱에서 `blockCache`가 `renderFingerprint` 일치로 인해 드래그 전 위치의 stale cached collection을 리턴하여 Metal 렌더링에 잔상이 남거나 이전 상태로 튕기는 타이밍 경쟁을 파악했습니다. (2) **Keyboard Hide**: explicit hide 발생 시 `shouldFinalize`가 `false`가 되어 `did_hide_preserved` 상태로 갈 때, `preservedPendingTimelineFocusSegmentID`가 존재해 포커스 재획득 타이머(`preserveRecentTimelineFocusGraceKeyboardCollapse`)가 rearm을 시도하면서 키보드가 다시 올라오는 stale focus loop를 규명했습니다.
  - **최적화 대책**: `blockCache` 비교 키에 `frameRanges == nil` 여부나 preview 만료 토큰을 추가해 stale cache 반환을 막고, explicit hide 인텐트 도중에는 `preservedPendingTimelineFocusSegmentID`를 즉시 소멸시켜 포커스 재획득 타이머 작동을 원천 차단하는 대책을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_stale_chrome_keyboard_hide_20260624.md)

## 🔍 92. Metal default backend switch 롤백 리스크 및 영속 저장 흐름 검토 (2026-06-24)
- **내용**: Metal default backend switch 작업에 따른 롤백(fallback) 안정성과 런타임 저장(UserDefaults override) 권한 차단 등의 보안 리스크를 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 영속 launch override는 `supportsInternalBuildControls`로 내부/TestFlight 계열에 제한됨을 확인했습니다. (2) SwiftUI fallback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지됩니다. (3) Render-Only Candidate 테스트/launch helper 정리는 기본 Metal 전환 후에도 rollback proof에 사용할 수 있습니다.
  - **최적화 대책**: override 격리와 fallback 확인 포인트는 채택합니다. 다만 handoff의 “기본 backend가 `.swiftui`로 유지된다” 판단은 전환 전 stale 판단이므로 채택하지 않습니다.
  - **덱스 판정**: 수정채택.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md)

## 🔍 91. Taption P0 boundary-crossing stutter and explicit keyboard hide plan (2026-06-24)
- **내용**: boundary drag stutter 및 explicit keyboard hide preservation 결함의 최고 위험 소유자 경로와 focused test 목록을 정리한 handoff 계획을 수립했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `SubtitleFrameTrackView`의 `blockCache` 비교 키에 `frameRanges`가 포함되어 있어 드래그 매 프레임마다 캐시 미스 및 blocks 재작성이 유발되는 stutter 원인, (2) `will_hide` 시점의 text input registration 소멸에도 불구하고 timeline focus reacquisition이 hide를 보존 상태로 락시키는 keyboard hide preservation 원인을 분석했습니다.
  - **최적화 대책**: 캐시 키에서 드래그 시 변동하는 frameRanges를 격리하고, `EditorTextInputNavigationController`에 명시적 hide를 식별/분리하는 예외 처리를 제안했습니다.
  - **덱스 판정**: 수정 채택. Cache-key churn 진단을 반영해 `SubtitleFrameTrackBlockCache`를 안정 base cache + preview frame overlay 구조로 수정했고, explicit keyboard hide 우선순위도 함께 반영했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md)

## 🔍 90. launch/autosave ad-ordering unit failures 테스트 실패 원인 진단 및 대응 제안 (2026-06-24)
- **내용**: 런칭 광고 재귀 호출과 복구 전면 광고 duplicate placement로 인한 유닛 테스트 실패를 진단하고 대응책을 제시했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `onAppear` 시점에 기동된 첫 번째 런칭 광고 Task가 펜딩 중인 상황에서 비동기 premium restore가 완료되어 `applyRemoveAdsStoreKitResult`가 `scheduleLaunch`를 재차 호출할 때, `didAttempt` 플래그 중복으로 인해 `resolveLaunchInterstitialOrdering()`이 실행되어 blocking이 조기 해제되는 문제, (2) 런칭 광고가 완료되지 않은 상황에서 `requestSubtitleAutosaveRecoveryRestore`가 호출되어 중복 광고로 실패 처리된 후 조기 자막 복구가 일어나는 문제를 진단했습니다.
  - **최적화 대책**: `scheduleLaunch` 내부에서 런칭 광고가 이미 동작 중인 경우 조기 해제 분기 진입을 방지하는 가드를 추가하고, 테스트 상에서 `requestSubtitleAutosaveRecoveryRestore` 호출 전 런칭 광고 종료(`completeShow`)를 보장하도록 Rebaseline을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md)

## 🔍 89. TaptionTests 유닛 테스트 스위트 10여 개 실패 사례 원인 분석 및 대응 제안 (2026-06-24)
- **내용**: `TaptionTests` 유닛 테스트 스위트의 10여 개 실패 사례(버전 체크포인트, SRT export, local-project/recent-projects, launch/autosave recovery 등)에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 로컬 디렉토리 스캔 최적화로 인한 recentProjects 조회 실패, (2) 시작 전면 광고 early return 판단 흐름 내 조건식 부정 연산자 누락으로 인한 광고 조기 해제 및 대기 실패, (3) 프리미엄 유저 대상의 화자 컬러 태그 지정 프롬프트 활성화로 인한 SRT Exporter 미노출 충돌, (4) MainActor 비비동기 Task.sleep 실행 시 실제 상태 해제 반영 시점과 expect 단언 사이의 타이밍 지연 경쟁 상태(Flaky) 결함 등 10여 개 실패 케이스들의 근본적인 발생 원인을 구체적으로 규명했습니다.
  - **최적화 대책**: (1) 최근 프로젝트 테스트 대상을 현행 최적화 설계(lazy-loaded)에 정합하도록 `projectBrowserEntries`로 갱신하고, (2) 시작 전면 광고의 early return 조건식을 원래 설계대로 `!isLaunchInterstitialBlocking`으로 복구하며, (3) SRT Export 관련 테스트용 Mock 자막에서 화자 정보를 배제하여 프롬프트 우회 흐름을 보장하고, (4) 비동기 키보드 보존 테스트들에서 Task.yield() 또는 폴링 헬퍼를 적용하여 MainActor 큐의 flush를 완수하도록 보완하는 대안을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_unit_tests_non_p0_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_unit_tests_non_p0_failures_20260624.md)

## 🔍 88. full-scheme xcodebuild 테스트 시 시뮬레이터 실행/설치 워커 데드락으로 인한 Harness Block 분석 (2026-06-24)
- **내용**: 11인치 시뮬레이터 환경에서 full-scheme `xcodebuild test` 구동 시 `IDELaunchParametersSnapshot` 관련 로그를 반복 출력하며 무한 대기/락에 걸리는 현상에 대해 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `xcodebuild` 실행 로그 분석 결과, 테스트 시작 전 로그 파일 생성 단계인 `_IDETestingFinalizeLogsOperation`에서 멈추며, 내부적으로 `_IDEInstalliPhoneSimulatorWorker` (앱 설치) 및 `IDELaunchiPhoneSimulatorLauncher` (시뮬레이터 실행) 워커가 완료되지 않고 미완(unfinished) 상태로 교착에 빠진 원인을 규명했습니다. (2) debugger가 차단된 no-debugger 스키마 테스트 시 출력되는 `IDELaunchParametersSnapshot: no debugger version` 내부 경고 로그 자체는 정상이나, 시뮬레이터 워커가 데드락에 빠져 무한 재실행 루프를 도는 과정에서 이 로그가 매초 단위로 반복 수집되어 25분 이상 멈춰 있는 결함입니다. (3) 이는 디스크 공간 부족, DerivedData 누적, 또는 단일 xcodebuild 명령으로 유닛 테스트와 UI 테스트 타겟을 통합 실행하며 발생한 시뮬레이터 서비스의 자원 고갈이 주요 원인입니다.
  - **최적화 대책**: (1) Monolithic full-scheme 실행 방식을 지양하고, 유닛 테스트(`TaptionTests`)와 UI 테스트(`TaptionUITests`) 타겟을 명시적으로 분산 실행(`-only-testing`)하는 **분할 검증(Split-Validation)**을 적용합니다. (2) 컴파일 부하와 시뮬레이터 구동 부하를 분리하기 위해 `build-for-testing`과 `test-without-building`을 이중 분할하여 순차 구동할 것을 제안합니다. (3) 락과 오버헤드를 줄이기 위해 `-enableCodeCoverage NO` 및 `-parallel-testing-enabled NO` (worker count 1) 옵션을 커스텀 빌드 명령 스펙에 가미하고, (4) 사전 예방 조치로 simctl shutdown 및 DerivedData 청소를 수반하는 파이프라인 정비안을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_simulator_harness_blocker_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_simulator_harness_blocker_20260624.md)

## 🔍 87. 최적화 성능 모드 빌드(Metal Default Candidate)와 테스트 하니스 수집기 간의 진단 로그 불일치로 인한 UI 테스트 실패 분석 (2026-06-24)
- **내용**: `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate` UI 테스트가 `lastSummary=nil`로 실패하는 결함에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 해당 테스트는 성능 측정을 위해 `"AISS_TIMELINE_DIAGNOSTICS_LOGGING": "0"` 및 `"AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0"` 환경 변수를 사용해 최적화 성능 모드 빌드로 구동됩니다. (2) 이로 인해 `usesTimelineRenderDiagnosticsLogging`이 `false`가 되어 `SubtitleFrameTrackView`가 `usesUIKitTimelineInputOverlay = false`로 판정하고 오버레이 및 진단 뷰를 SwiftUI 계층에 렌더링하지 않습니다. (3) 또한, `TimelineViewportCanvas`의 `emitsPlaybackHitchDiagnostics` 플래그도 `false`가 되어 `recordDisplayLinkHitchIfNeeded` 메서드의 `timeline_playback_render_frame_drop` 로그 생성이 원천 차단됩니다. (4) 결과적으로 테스트 수집기인 `waitForTimelinePlaybackMetricSummary`에서 필수적으로 기대하는 `playback_performance_sample` 등의 진단 로그가 한 줄도 기록되지 않아, `lastSummary=nil`로 실패가 유발됨을 규명했습니다. 즉, 실제 미디어 재생의 오류가 아니라 **성능 최적화 빌드와 진단 로그 수집에 강하게 결합된 테스트 하니스 간의 구조적/논리적 불일치(Collision)**입니다.
  - **최적화 대책**: (1) UI 테스트 모드(`XCTestConfigurationFilePath != nil`)에서는 성능 최적화 진단 오버레이가 비활성화되어 있더라도 백그라운드에서 필수 성능/드랍 메트릭 로그(`playback_performance_sample`)를 최소 수준으로 남기도록 예외 우회 통로를 구성하거나, (2) 해당 성능 전용 테스트 케이스에서 로그 획득 실패 시 타임아웃 대신 warning 처리를 하거나 모니터링 수집을 분리하는 보완책을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_playback_metrics_ui_test_failure_20260624.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_playback_metrics_ui_test_failure_20260624.md)

## 🔍 86. 시뮬레이터 터치 지터 및 줌 레이아웃 불일치로 인한 자막 경계선 드래그/롱프레스 오동작 분석 (2026-06-23)
- **내용**: 시뮬레이터 UITest 환경 및 특정 기기 해상도에서 자막 경계선(boundary handle)의 드래그나 롱프레스 조작이 도중에 무시되거나 스크롤 뷰가 간섭하여 터치가 흘러가는(passthrough) 현상에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`의 `touchesMoved`에서 드래그 시작 전 미세한 터치 움직임(travel)이 `10pt`를 초과할 경우 롱프레스 타이머를 즉각 취소하도록 하드코딩되어 있는데, 시뮬레이터나 UITest에서 마우스 좌표 전환 시 발생하는 10pt 초과의 미세 jitter 때문에 long press 편집 모드(`singleEdgeMove`)가 임의 해제되는 것을 확인했습니다. (2) 타임라인 줌/스크롤 액션 직후 레이아웃 무효화 시차(desync)로 인해 `TimelineInputRouter` 내 `boundaryHandleTarget(at:)`이 매칭 대상을 찾을 때 `rect.contains(contentPoint)`가 어긋나 `nil`을 반환하여, 오버레이 뷰가 제스처를 취하지 못하고 하위 뷰로 터치를 passthrough하는 결함을 식별했습니다.
  - **최적화 대책**: (1) `touchesMoved` 내 롱프레스 취소 임계치를 `18pt ~ 25pt`로 상향하여 지터 내성을 확보하고, (2) `boundaryHandleTarget` 검색 컨테인먼트 식에 `insetBy(dx: -6, dy: -6)`의 히트박스 패딩을 가상으로 확장 부여해 줌/레이아웃 미세 오차 시 터치를 놓치지 않도록 설계 보강안을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_boundary_drag_activation_failure_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_boundary_drag_activation_failure_20260623.md)

## 🔍 85. 앱 실행 시 전면 광고 제어 로직 미스매치로 인한 시작 전면 광고 미노출 분석 (2026-06-23)
- **내용**: 앱 구동 시 전면 광고 노출 제어 로직 흐름 내에서 광고가 비정상적으로 스킵되어 송출되지 않는 오류에 대해 `유진`, `서린` 관점으로 원인을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `ContentViewModel+Ads.swift`의 `scheduleLaunchInterstitialIfNeeded` 메서드 내에서 전면 광고로 앱 진입 화면을 차단해야 하는 상태인 `isLaunchInterstitialBlocking`이 `true`이고, `isForceReleaseAdMode`가 `false`인 일반적인 타겟팅 광고 상황일 때, 광고를 띄우지 않고 early return해버리는 조건식 논리 미스매치를 규명했습니다. (2) 이 때문에 광고 차단이 필요 없는 안전 모드(결제 구매자)가 아닌 일반 무료 플랜 유저임에도 `"disabled_by_settings"` 로깅과 함께 전면 광고 요청이 강제 스킵되는 비정상 작동을 규명했습니다.
  - **최적화 대책**: (1) 조건식을 원래 기획 및 설계에 맞게 부정 연산자(`!`)를 추가해 `!isLaunchInterstitialBlocking && !isForceReleaseAdMode` 일 때만 early return하여 흐름을 우회하도록 수정하고, (2) 최대 광고 차단 시간(10.0초) 동안 차단 홀딩 화면이 안전하게 유지되고 로딩 시점에 해제되는 전체 결합 생명주기 흐름을 보장하는 대책을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_launch_ad_logic_mismatch_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_launch_ad_logic_mismatch_20260623.md)

## 🔍 84. 디바이스 환경 백엔드 오버라이드 UserDefaults 영속 저장 기능 유실 분석 (2026-06-23)
- **내용**: 실기기 및 배포 빌드에서 devicectl을 통해 주입한 타임라인 Metal 렌더 백엔드 등 설정이 다음 앱 실행 시 UserDefaults 유실로 유지되지 않는 기능적 오작동에 대해 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineRenderPerformanceTuning.swift` 내부에서 devicectl을 통한 환경 변수 값을 영속화하고 읽어들이는 핵심 세부 헬퍼들(`persistLaunchEnvironmentOverrides`, `persistedEnvironmentValue` 등)이 통째로 `#if DEBUG` 컴파일 지시문 블록 안에 작성되어 있어 Release/TestFlight 타겟 컴파일 단계에서 기능 자체가 완전히 삭제되는 구조를 파악했습니다. (2) 이로 인해 1회성 launch variable 주입 후 앱 재시작 시 UserDefaults 로딩이 원천 불가하여 지속적 오버라이드 유지가 되지 않음을 식별했습니다.
  - **최적화 대책**: (1) 해당 헬퍼들에서 `#if DEBUG` 지시문을 전면 제거하여 TestFlight/AdHoc 빌드 구성에서도 로직을 통합 지원하고, (2) 일반 스토어 사용자에게 노출되는 것을 방지하기 위해 `AppEnvironment.shared.isInternalBuild` 또는 `AppUILocalization.isBetaOrInternal` 내부 필터링을 게이트 조건으로 가미하여 정합성을 유지시킬 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_backend_override_persistency_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_backend_override_persistency_20260623.md)

## 🔍 83. 비디오 재생 시 VAD 추출 프로세스(Audio Extraction) CPU 경합 완화 대책 분석 (2026-06-23)
- **내용**: 비디오 재생 상태가 활성화되어 있는 동안 고부하의 VAD extraction 백그라운드 연산이 ProMotion(120Hz) 재생 메인 렌더링 루프를 간섭하여 화면 hitch 및 스터터 현상을 유발하는 병목에 대해 `유진`, `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 미디어 로드 완료 또는 VAD 설정 온/오프 토글 시점에 `startWaveformSpeechRegionLoad`가 즉시 실행되는데, 현재 비디오가 재생 중인지(`isPlaying == true`)를 전혀 체크하지 않고 VAD extraction task를 대량 큐업하여 코어 연산 자원을 선점하는 오동작 메커니즘을 식별했습니다. (2) ProMotion 120프레임 드로잉 스케줄러와 백그라운드 오디오 디코딩/추출이 겹쳐 렌더 지연이 강하게 걸리는 것을 파악했습니다.
  - **최적화 대책**: (1) VAD extraction 로드 진입 시 `isPlaying`이 `true`라면 작업을 물리적으로 실행 대기(defer) 상태로 펜딩시키고, (2) 재생 일시정지(`isPlaying == false`)되는 시점에 대기 중인 VAD extraction 요청을 백그라운드 우선순위로 일괄 스케줄링하여 재생 품질 간섭을 무조건 차단하는 큐잉 구조를 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_vad_playback_contention_defer_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_vad_playback_contention_defer_20260623.md)

## 🔍 82. 타임라인 스크롤 및 재생 중 스팸 로깅으로 인한 ProMotion 120Hz 렌더링 프레임 드랍 완화 분석 (2026-06-23)
- **내용**: 타임라인 드래그나 재생 진행 시 발생하는 과도한 Automation Logger I/O 연산과 이로 인한 Metal 렌더링 프레임 끊김 현상에 대해 `유진`, `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`의 `logBoundaryTargetSnapshot` 내에서 디바이스 진단 및 테스팅 로깅을 위한 `geometrySignature`를 조합할 때, 실시간 스크롤 및 비디오 재생에 따라 매 프레임 수치 변경이 일어나는 변수인 `packet.layout.contentOffsetX`를 조합 문자열에 결합한 결함을 규명했습니다. (2) 이 실시간 변동 때문에 중복 로깅을 스로틀링하는 `boundaryTargetSnapshotThrottle` 필터가 무효화되어 매 프레임 AutomationLogger의 파일 IO 시스템 쓰기가 중복 폭주하고 화면 주사율이 떨어지는 병목이 있었음을 파악했습니다.
  - **최적화 대책**: (1) `geometrySignature` 조합 항목에서 `contentOffsetX` 및 실시간 물리 좌표를 원천 배제하여 고정 signature를 유지하고, (2) 재생 중 또는 드래그 이동 활성화 기간에는 로깅 발행을 펜딩시켰다가 움직임이 완전히 멈췄을 때 최종 1회 기록하는 디바운싱(Debounce) 적용 설계를 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_log_throttling_bottleneck_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_log_throttling_bottleneck_20260623.md)

---

## 🔍 81. 플레이헤드 핸들 첫 탭/누름 후 드래그 반대 방향 튐(Inverse Movement) 원인 분석 (2026-06-23)
- **내용**: 플레이헤드 핸들 조작 시 첫 탭/터치 직후 드래그가 반대 방향으로 튀는 현상에 대해, `TimelineInputOverlayView`, `TimelineViewportCanvas`, `TimelineInputRouter` 내의 초동 앵커(Anchor) 계산 및 부호(Sign) 매핑 결함 원인을 `한결` 관점으로 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`를 `.content` 좌표계 플래그로 띄우면서, 실제 터치 위치는 뷰포트 로컬 좌표로 전송되는 공간 불일치(Space Mismatch) 결함을 규명했습니다. (2) `TimelineInputOverlayPlayheadRoutingPolicy`에서 음수인 `contentOffsetX` 오프셋을 역으로 감산(`location.x + contentOffsetX`) 적용하여 플레이헤드가 좌측(역방향)으로 튀었음을 확인했습니다. (3) 또한 트랙패드 드래그와 달리 초동 터치 오프셋을 상쇄(Anchor offset subtract)하는 앵커 상태 저장이 누락되어 탭 시작 시 핸들 가장자리를 터치하면 순간이동하는 현상(Snap Jump)이 복합적으로 나타났음을 규명했습니다.
  - **최적화 대책**: (1) `coordinateSpace`를 `.viewport`로 정합성 일치를 시키거나, (2) `SubtitleFrameTrackView` 수준에 `inputOverlayPlayheadTouchOffsetX` 임시 상태 앵커를 추가하여 드래그 중 감산 보정하는 패치 방향을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playhead_handle_first_touch_inverse_movement_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playhead_handle_first_touch_inverse_movement_20260623.md)

## 🔍 80. docs/nle_engine/optimize.md 성능 최적화 문서 축약(Trim) 계획 및 검증 경계 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md`를 완료 이력 제거 및 남은 Metal/default-switch/실기기 재검증 요건 위주로 축약할 때 발생 가능한 false-confidence 리스크와 반드시 유지해야 하는 검증 경계를 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 이미 구현/패치된 내역과 기각된 기법들(shader pre-warm, direct draw work, vertex normalization 등)의 기록을 전부 삭제할 경우, 타 작업자나 에이전트가 동일한 한계가 있는 접근법을 무모하게 재시도하여 회귀를 유발하거나 오판(False Confidence)하는 위험이 있음을 확인했습니다. (2) 각 단계의 성능 원점 기준(`.xcresult` 매칭 기록)이 유실되면 후속 성능 튜닝 시의 참조점을 잃게 됨을 식별했습니다.
  - **최적화 대책**: (1) Metal default switch를 결정하는 10대 절대적 기준인 `Default Switch Gates`와 뷰/입력 비정상 동작 시의 `Rollback & Fallback Protocol`은 문서 내에 그대로 유지해야 하며, (2) 시뮬레이터 0-drop이 실기기 120Hz/Pencil 감도 보증을 대체하지 않는다는 검증 경계(Proof Boundary)를 남기고, (3) 완료 상세 이력은 `docs/planning_queue/waste_action_item.md`나 `docs/planning_queue/complete_action_item.md` 등으로 아카이브하여 안전하게 이관 보존할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_optimize_md_trim_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_optimize_md_trim_20260623.md)

## 🔍 79. Metal 백그라운드/포그라운드 전환(Background/Foreground Cycling) 안정성 검증 설계 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 Default Switch Gates 중 background/foreground cycling Metal stability proof를 시뮬레이터 UITest로 구현할 때의 Over-assertion 방지, False Confidence 방지 대책 및 실기기 검증 경계를 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 백그라운드 전환 시 디코더 정지 지연 및 스레드 스케줄링 변수로 플레이헤드 프레임이 미세하게(±1~3프레임) 어긋날 수 있어, 정밀 타임스탬프를 절대값으로 매칭(Over-assertion)하면 Flaky Test가 유발됨을 지적했습니다. (2) 시뮬레이터에서는 macOS GPU 자원 할당 정책 상 iOS 실기기의 GPU 자원 회수(Resource Eviction) 및 suspend 실행 제한을 완전히 에뮬레이션하지 못하므로, 시뮬레이터 UITest 패스 결과를 크래시 안전성 보증(False Confidence)으로 착각하지 않아야 합니다. (3) 뷰 복귀 시 SwiftUI 2-pass layout으로 인한 `TimelineInputOverlayView` 재마운트 시 인스턴스 주소는 바뀔 수 있으므로, 기능적 동작 생존 여부만을 입증해야 합니다.
  - **최적화 대책**: (1) `press(.home)` 후 복귀 시 재생 정지 및 대략적인 프레임 범위 수렴만을 검증하고, (2) 복귀 후 타임라인 영역 가상 드래그(±50px)를 통해 `timeline_input_overlay_sample` 로그가 정상 검출(`capture_decision == "capture"`)되는지 확인하여 입력 라우터 생존성을 검증하며, (3) 백그라운드 상태의 GPU 메모리 누수 및 Core Animation 프레젠테이션 레이스는 실기기 Instruments(Leaks & GPU trace) 검증 UUID 링크를 필수 게이트로 상향할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_background_foreground_stability_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_background_foreground_stability_20260623.md)

## 🔍 78. 다수 자막 노출 시 핀치 줌인/줌아웃(Zoom In/Out) 시뮬레이터 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 줌 시나리오 중 다수 자막 세그먼트가 화면에 표시된 상태의 zoom in/out 시뮬레이터 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다수 자막 노출 시의 줌인/줌아웃은 단순 캔버스 조작과 달리 자막 가로 크기 변화에 맞춰 내부 텍스트 노출 여부(`shouldRenderTimelineText`)가 매 프레임 재평가되어 SwiftUI 자막 텍스트 뷰 노드의 실시간 Mount/Unmount와 무효화(Layout Churn) 부하가 매우 크며, 모든 버텍스 좌표의 가로 오프셋이 비선형적으로 재계산되므로 GPU 버텍스 버퍼 교체 및 렌더 렉 감지에 효과적임을 확인했습니다. (2) 그러나 특정 줌 상태 자막 너비를 절대값 상수로 비교(Over-assertion)하면 기기 비율별 픽셀 오차로 인해 Flaky Test가 유발되며, 단순히 앱 생존 여부만 판단하는 것(Under-assertion)은 줌인 시 텍스트 영역 렌더링 정지 오류(Freeze Viewport)나 줌아웃 시 과도하게 잔존하는 접근성 포커스 노드 누수를 탐지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 최대/최소 줌 시 자막 텍스트 뷰의 마운트 개수 변화율 비율 검증(`Content Render Visibility Bounds Assert`)과 줌 스케일링 계수의 비선형 Bounds 범위 안전 검증 및 VAD 프리미티브 렌더 상태 조회를 결합하고, (2) 이 시뮬레이터 합격 결과가 실기기 검증 게이트를 대체하지 않음을 명시하며, (3) Instruments Allocations Leaks UUID 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_zoom_many_segments_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_zoom_many_segments_proof_20260623.md)

## 🔍 77. Metal 웨이브폼 스크럽(Waveform Scrub) 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 오디오 웨이브폼 스크럽(Waveform Scrub) 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 웨이브폼 스크럽은 단순 글로벌 캔버스 스크럽과 달리 플레이헤드 이동에 맞춰 `DetailedWaveformColumnMemo` 캐시 대량 룩업 및 가시 영역 밖의 파형 컬럼 피크 데이터 렌더 버퍼 매핑/텍스처 업로드 비용이 극대화되고, VAD 스피치 영역 오버레이 반투명 블렌딩 연산이 겹쳐 Metal 드로우 콜 부하가 가장 큰 비주얼 렌더 패스임을 파악했습니다. (2) 그러나 힛트율의 100% exact 일치나 스크럽 최종 프레임의 오차 없는 고정을 강하게 Assert(Over-assertion)하면 Flaky Test가 쉽게 유발되며, 반대로 단순히 크래시 무/리프레시 유만 검증하는 것(Under-assertion)은 파형이 공백으로 렌더링되거나 캐시 룩업 실패로 CPU를 과다 점유하는 병목을 탐지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 스크럽 후 플레이헤드 프레임 이동량 변위 검증(`Playback/Scrub Frame Shift Assert`)과 캐시 힛트율을 범위로 체크하는 유연한 Assert(`Hit Rate Bounds Assert >= 90%`) 및 VAD 렌더 프리미티브 드로우 콜 정합성 감시를 결합하고, (2) 이 시뮬레이터 합격 결과가 실기기 검증 게이트를 대체하지 않음을 명시하며, (3) Instruments Allocations 및 GPU Leaks UUID 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_waveform_scrub_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_waveform_scrub_20_repetition_proof_20260623.md)

## 🔍 76. Metal 자막 세그먼트 이동(Segment Move) 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 자막 세그먼트 이동(Segment Move) 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 세그먼트 이동 조작은 단순 캔버스 스크럽이나 경계 조절과 달리 타임라인의 자막 순서 재정렬(Reorder) 혹은 덮어쓰기(Overwrite)를 동반하여, 드래그 시 삽입 포인터 가이드(`InsertionCursorView`)가 실시간 신설/파괴되는 레이아웃 인스턴스화 오버헤드가 극도로 크며, 20회 조작 동안 20번의 Undo 히스토리가 연속적으로 스택에 축적되어 메모리 참조 누수(Memory Leak)를 검증하는 데 효과적임을 확인했습니다. (2) 그러나 인위적인 가상 드래그 직선 궤적으로 인해 실기기 Apple Pencil의 120Hz 고주파 micro-jitter 입력 신호 병목을 탐지할 수 없고, macOS 하드웨어 에뮬레이션 왜곡에 의해 디스플레이 스로틀링이나 실기기 발열에 따른 프레임 드롭(hitch)을 가려버리는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) 자막 이동 후 최종 인덱스 배열의 전후 순서 정합성(`Sequence ID Assert`)과 드래그 중인 가이드 라인의 렌더링 검증 및 20회의 Undo Stack 크기 일치 검증을 Assertion에 결합하고, (2) 이 시뮬레이터 반복 성공 결과가 실기기 검증 게이트를 대체할 수 없음을 명시하며, (3) Instruments Leaks UUID 및 Apple Pencil 수동 검증 합격 증명서 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_segment_move_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_segment_move_20_repetition_proof_20260623.md)

## 🔍 75. Metal 다이아몬드 핸들 20회 반복 조작 시뮬레이터 Smoke 테스트 및 검증 설계 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행 가능한 다이아몬드 핸들 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다이아몬드 조작(`.pairedBoundary`)은 단일 화살표 조작과 달리 양측 자막의 `endFrame` 및 `startFrame`을 동시에 동기 Mutation 시키므로 두 자막 영역의 동시 무효화 및 redraw 부하(약 2배)가 가중되어, 렌더 패킷 재생성 자원 누수 감지에 더욱 유효한 검증임을 파악했습니다. (2) 그러나 Exact pixel 단위 오프셋 일치 등 너무 과도한 Assertion(Over-assertion)을 적용하면 기기 스케일이나 반올림 오차에 의해 Flaky Test가 유발될 위험이 있고, 반대로 단순히 크래시 유무만 판정하는 약한 Assertion(Under-assertion)은 내부 데이터가 갱신되지 않는 Silent Failure 및 힛테스트 변색(제스처 이탈)을 감지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 20회 다이아몬드 조작 완료 후 양측 경계 프레임 변위 변경량의 범위 검증(`Delta Range Assert`)과 제스처 타겟 고정 유지 감시(`Active Drag Phase Assert`)를 Assertion 설계에 가미하고, (2) 이 시뮬레이터 성공 결과가 실기기 검증 게이트를 대체할 수 없음을 명시하며, (3) Instruments Allocations Leaks UUID 및 Apple Pencil Robustness Verification 필드를 `docs/quality_validation/test_result.md`에 유지할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_diamond_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_diamond_20_repetition_proof_20260623.md)

## 🔍 74. Metal Boundary Handle 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 boundary-handle 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 문서화 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) boundary-handle의 20회 반복 조작은 단순 캔버스 스크럽과 달리 실시간 모델 갱신 및 ZStack 뷰 리마운트에 따른 버텍스 메모리 누수나 키보드 잠금/해제 카운터 엇박자 타이밍 버그를 가려내는 데 효과적인 검증 가치가 있음을 확인했습니다. (2) 그러나 시뮬레이터 가상 드래그의 인위적인 직선 궤적으로 인해 실기기 Apple Pencil에서 유입되는 120Hz 고주파 micro-jitter 입력 신호 병목을 탐지할 수 없고, macOS 하드웨어 가속에 기인하여 뷰 파괴/재설치(dismantle) 타이밍 지연으로 인한 실기기 키보드 락 유실(레이스 컨디션)을 가려버리는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) 시뮬레이터 반복 테스트 성공이 실기기 검증 게이트를 대체하지 않음을 문서에 명시하고, (2) 20회 드래그 직후 Instruments Allocations/Leaks를 프로파일링하여 메모리 누수 없음(Zero-leak)을 보여주는 캡처 증거(UUID) 링크를 `docs/quality_validation/test_result.md`에 첨부하도록 의무화하며, (3) 펜슬의 첫 contact 후 발생하는 micro-slip 현상에도 boundary behavior가 오동작 없이 정상 판정됨을 보증하는 Apple Pencil 검증 항목을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_boundary_handle_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_boundary_handle_20_repetition_proof_20260623.md)

## 🔍 73. 13인치 Boundary Handle 드래그 시 키보드 조기 닫힘(keyboard_hide) 회귀 분석 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 13인치 boundary handle 조작 중 `keyboard_hide` 카운트가 `0 -> 2`로 증가하는 회귀 버그에 대해, `TimelineInputOverlayView`, `SubtitleFrameTrackView`, `EditorCanvasView` 간의 아키텍처 및 상태 오너십(State Ownership) 관점으로 원인을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 드래그 진행 중 자막 경계의 변경이 데이터 모델에 반영되면서 상위 뷰가 갱신될 때, `SubtitleFrameTrackView`가 다시 렌더링되면서 로컬 임시 상태인 `@State private var inputOverlayBoundaryPreservesKeyboard`가 초기값(`false`)으로 리셋되는 데이터 상태 손실(State Loss) 결함을 규명했습니다. (2) 레이아웃 무효화 범위가 넓은 13인치 기기에서 뷰 갱신 주기에 따라 `TimelineInputOverlayView`가 파괴되고 새로 마운트될 때, `dismantleUIView` 혹은 일시적 분리(`window == nil`)에 의해 `cancelActiveTouch`가 강제 트리거되어 `.cancelled` 이벤트를 송출함으로써 키보드가 짝 맞추기 전에 언락되는 현상을 확인했습니다.
  - **최적화 대책**: (1) 임시 키보드 보존 플래그 상태들을 뷰 계층이 아닌 외부의 영속적인 `ContentViewModel` 혹은 컨텍스트 레이어로 격리 승격(State Promotion)시키거나, (2) `TimelineInputOverlayView`의 dismantle/cancel 터치 리셋 시점에 즉각 종료 콜백을 던지지 않고 약 100ms 내외의 디바운스 가드(Late Resign Shield Delay)를 삽입할 것을 제안(Adopt with modifications)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md)

## 🔍 72. Metal Default 후보 20회 반복 스크럽 UITest 및 검증 문서화 기준 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 1차 수행 가능한 global-canvas 20회 반복 스크럽 UITest 추가 계획에 대해 false-confidence 리스크를 진단하고 문서화 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 시뮬레이터의 20회 반복 스크럽은 Metal 버퍼 메모리 누수 및 GPU 커맨드 포화로 인한 크래시, 시간에 따른 성능 누적 저하 등의 자원 고갈(Resource Starvation)을 조기 감지하는 목적에서 높은 실용성이 있음을 확인했습니다. (2) 그러나 인위적인 직선형 가상 궤적 드래그로 인해 Apple Pencil 사용 시 수집되는 120Hz 고주파 micro-jitter 입력 이벤트 병목을 탐지할 수 없고, macOS 하드웨어 에뮬레이션 성능에 기인하여 디스플레이 스로틀링이나 발열로 인한 프레임 드롭(hitch) 발생을 감추는 등 심각한 False Confidence(거짓 확신)를 낳는 것을 확인했습니다.
  - **최적화 대책**: (1) 시뮬레이터의 20회 반복 성공이 실기기 검증 게이트를 대체하거나 충족하지 않음을 문서에 못 박고, (2) Instruments Allocations/Leaks 프로파일링을 통해 MTKView의 GPU 버퍼 및 힙 메모리 잔여가 없음을 보여주는 캡처 증거(UUID) 링크를 `docs/quality_validation/test_result.md`에 의무 명기하며, (3) Apple Pencil 연속 드래그 적합성 증명(`Pencil Jitter Robustness Verification`) 라인을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_default_repeated_drag_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_default_repeated_drag_proof_20260623.md)

## 🔍 71. Metal Default 후보 touch/drag proof 및 실기기 검증 기준 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 Metal default 활성화 조건 중 touch/drag proof에 대해 현재 시뮬레이터 UITest smoke가 충분히 주는 신뢰 범위와, 실기기/Apple Pencil 환경에서의 false-confidence 리스크를 진단하고 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 시뮬레이터 UITest 스모크는 제스처 캡처/라우팅 정확도와 상태 머신의 정합성, 드래그 드롭 후 모델 Mutation 반영 여부 등의 논리적 결합도를 신뢰도 있게 입증하고 있음을 확인했습니다. (2) 그러나 120Hz ProMotion 주사율 하의 터치 및 Apple Pencil 고해상도 입력 신호에서 오는 micro-jitter, 펜슬 접촉 첫 16.7ms 내 초동 레이턴시, 실제 손가락 조작 반경 감도(proximity margin) 등은 시뮬레이터 가상 드래그 테스트만으로 보증할 수 없으며, 이를 시뮬레이터 통과만으로 합격 처리하면 실제 사용 시 뚝뚝 끊기는 반응성을 은폐하는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) `docs/quality_validation/test_result.md`에 시뮬레이터 결과와 실기기/Apple Pencil 검증 결과를 라인 단위로 엄격히 독립 분리하여 기록하고, (2) 시뮬레이터 UITest에 드래그 좌표 값을 인위적으로 ±5px 내외로 변조(變造)하여 감도의 Robustness를 교차 검증하는 proximity jitter 증명을 기재하며, (3) Instruments trace 델타 수치 및 실기기 screen recording proof(UUID) 링크 첨부를 필수 게이트로 상향할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_optimize_touch_drag_proof_gate_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_optimize_touch_drag_proof_gate_20260623.md)

## 🔍 70. playback_active_subtitle_synced 진단 로깅 게이팅 및 최적화 리뷰 (2026-06-23)
- **내용**: `playback_active_subtitle_synced` 로깅 자체를 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS` 플래그 뒤로 게이팅하고 60초 재생 성능 측정에 미치는 영향 및 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 로깅 자체를 숨기면 성능 측정 중 노이즈는 제로화될 수 있으나, 재생 중 싱크 어긋남 등 실제 동기화 오류 발생 시 I/O 및 진단 증거가 유실(Lost QA Evidence)되는 중대한 결함이 있음을 파악했습니다. (2) `TaptionUITests` 및 단위 테스트에서 이 로깅을 기반으로 동작 정합성 Assert를 걸어 검증하고 있기 때문에, 플래그를 꺼둔 상태에서는 테스트가 통과되지 않거나 갱신 여부를 확인할 수 없는 문제(False Confidence)가 발생함을 지적했습니다.
  - **최적화 대책**: 기능적 통합 테스트나 QA 환경 감지(XCTestConfiguration 등) 시에는 플래그 상태와 무관하게 로깅이 자동으로 활성화(Bypass)되도록 동적 가드를 설계하고, 성능 계측(Metric Lane)과 기능 검증(QA Lane) 파이프라인을 분리하여 운영할 것을 제안(Modify-Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_active_subtitle_synced_gating_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_active_subtitle_synced_gating_20260623.md)

## 🔍 69. SegmentTimelineBlockView Equatable 최적화 제안 리스크 리뷰 (2026-06-23)
- **내용**: `SegmentTimelineBlockView`를 `EquatableView` / `.equatable()`로 래핑하여 타임라인 렌더링 성능을 개선하려는 패치 후보의 타당성을 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 내부 `@State` 기반의 자막 포커스 및 `draftText` 편집 커밋 생명주기가 뷰 캐싱으로 인해 외부 포커스 트리거(`focusedEditingSegmentID`) 상태 변경을 감지하지 못해 데이터 커밋 유실 위험이 존재함을 파악했습니다. (2) 타임라인 드래그/패닝/스크롤 및 줌 시, 뷰는 `contentStartX`, `displayWidth` 등 다수의 실시간 기하학적 파라미터 변화에 의존하며, 이를 비교에 포함하면 캐싱 히트율이 0%에 수렴하고 무시하면 자막 위치가 화면에 고정되는 렉(layout desync)이 유발됨을 규명했습니다. (3) `@Environment(\.editorInterfaceSettings)` 변경이 SwiftUI `EquatableView` 갱신을 트리거하지 못해 다크모드/설정 미반영 오류가 예상되며, 자막 추가 및 접근성 정보 업데이트가 즉각 갱신되지 못함을 식별했습니다.
  - **최적화 대책**: Equatable 래핑은 UI/UX 및 데이터 무결성 회귀 리스크가 극히 높으므로 **전면 Reject**를 권고하며, Metal 단에서의 dynamic vertex buffer 재사용 최적화 또는 가시 영역 외부 타일에 대한 View-recycling 방식으로 접근해야 함을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md)

## 🔍 68. Playback Active Subtitle Sync 진단 전용 필드 패치 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS` 플래그 활성화 시 `playback_active_subtitle_synced` 이벤트에 진단용 필드(`sync_elapsed_ms`, `timeline_state_elapsed_ms`, `selection_changed`, `used_indexed_entry`)를 추가하는 패치의 타당성을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 진단 필드 추가 코드가 디버그 피처 플래그 하에서만 런타임 분기되어 컴파일되므로 프로덕션 릴리즈 빌드 오버헤드는 영(Zero)에 수렴함을 확인했습니다. (2) 미세 런타임 지터(jitter) 방지를 위해 플래그 활성화 시점에만 초소형 델타 연산을 수행하도록 제한을 제안했습니다. (3) 11인치/13인치 60s metric 분석 결과, active sync 룩업의 인덱스 캐싱 최적화 완료 후에도 frame 900 자막 진입점에서 여전히 spikes가 발생하는 원인은 pure lookup 병목이 아니며, SwiftUI `selectedSubtitleID` publish 무효화 및 `GeometryReader` preference measurement fanout이 실질적 주범임을 규명했습니다.
  - **최적화 대책**: 진단 필드를 물리 탑재하여 계측 정밀도를 확보하고, 차기 패치 타겟으로 `TimelinePlayheadView` 내 `PlayheadSubtitleWidget` 의 재생 중 GeometryReader update 우회/static 캐싱 패치로 이행할 것을 권장했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_active_sync_diagnostic_fields_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_active_sync_diagnostic_fields_20260623.md)

## 🔍 67. PlaybackResourceSampler CPU 델타 기반 추정 최적화 리뷰 (2026-06-23)
- **내용**: `PlaybackResourceSampler.processCPUPercent` 에서 성능 메트릭 수집 시 발생하는 CPU 오버헤드(스레드 전체 순회 루프 및 시스템 콜 다중 호출)를 개선하기 위해, Mach `TASK_ABSOLUTETIME_INFO` 델타 기반 CPU 추정치로 교체하는 패치 제안에 대하여 리스크 및 검증 방안을 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 기존의 `task_threads`를 통한 모든 스레드 루프 순회와 각 스레드별 `thread_info` 시스템 콜 호출은 비디오 재생 시 수십 개의 스레드로 인해 메인 스레드에 micro-hitch(1~3ms)를 빈번하게 유발하는 문제를 파악했습니다. (2) 단일 Mach API(`task_info` - `TASK_ABSOLUTETIME_INFO`) 호출을 통해 전체 CPU 절대 시간을 획득하여 델타 계산으로 추정하는 방식이 훨씬 경제적이고 안전함을 입증했습니다. (3) 델타 계산 시 스레드 경합(Race Condition) 및 sequential call에 의한 Division-by-Zero, peak 둔화(Smoothing) 현상 등의 한계와 리스크를 식별했습니다.
  - **최적화 대책**: (1) 멀티스레드 동시 호출에 안전하도록 Lock 보호 장치를 가미하고, (2) $\Delta t < 0.1\text{초}$ 인 미세 주기의 델타 계산 시 clamping/guard 로직을 필수 탑재하며, (3) 멀티코어 합산 스케일링을 기존 단위와 일치시키기 위해 CPU % 변환 단위를 보정하도록 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_resource_sampler_cpu_delta_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_resource_sampler_cpu_delta_20260623.md)

## 🔍 66. 재생 중 Frame 900 자막 진입점 Hitch 해결 차기 패치 분석 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 상의 60초 재생 성능 테스트 중 frame 900(새 자막 진입점)에서 유독 튀는 frame-drop outlier의 병목 원인을 규명하고, UI/UX 및 기능 동작을 전혀 건드리지 않고 성능을 획득할 수 있는 좁고 안전한 최적화 차기 패치 후보를 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 진입 시 `activeSubtitleText` 변경이 일어날 때 `TimelinePlayheadView`의 프리뷰 상자(`PlayheadSubtitleWidget`)에서 글자 크기에 따른 너비를 측정하여 parent 뷰에 전달하기 위해 `GeometryReader`와 `PlayheadWidgetWidthPreferenceKey` Preference를 전파하는 레이아웃 루프가 작동하는 것을 확인했습니다. (2) 이 루프는 parent의 `@State measuredSubtitleWidth`를 갱신시켜 한 프레임 내에 SwiftUI의 2-pass layout/redraw를 강제하여 병목을 극대화합니다.
  - **최적화 대책**: 재생 중(`isPlaying == true`)일 때는 실시간 dynamic 너비 측정을 건너뛰고 static 가상 너비(예: 글자 수 비례 추정치)를 뷰포트 내에 고정하거나, 마지막 idle 상태의 측정 너비를 재사용하는 우회 정책을 제안했습니다. 이로써 텍스트 변경 프레임에서의 preference-based layout 루프를 완전히 가둡니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md)

## 🔍 65. 일반 재생 중 editorMode.selectedSubtitleID 동기화 우회 타당성 리뷰 (2026-06-23)
- **내용**: 일반 재생(normal playback) 중 `editorMode = .normal(selectedID:)` 변경을 생략하고 우회하는 최적화 패치(selectedSubtitleID fast path)의 타당성 및 리스크 요인을 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 중 `@Published var selectedSubtitleID`가 갱신되어 1차 무효화가 일어날 때, `handleSelectedSubtitleIDChange`에서 `@State var editorMode`를 `.normal(selectedID:)`로 한 번 더 재설정하는 2차 무효화(이중 뷰 갱신) 흐름이 CPU 오버헤드를 유발함을 규명했습니다. (2) 그러나 이 동기화를 우회하면, 재생 중에 사용자가 특정 행을 탭하여 즉시 편집 모드로 진입하거나 Magic Keyboard 단축키/화살표 네비게이션 시 stale `selectedSubtitleID`를 기준으로 획득 대상이 결정되어 **오작동(editing target mismatch)**이 발생하게 됩니다. (3) 또한 재생 정지 후 텍스트 편집 포커스 복원 시 재생 시작 시점으로 복원 지점이 롤백되는 버그가 발생합니다.
  - **최적화 대책**: 재생 중에는 `editorMode` 변경을 스킵하되 재생이 정지되거나 편집에 진입하는 시점에만 늦은 바인딩(Late Binding)으로 상태를 강제 싱크하는 구조가 수반되지 않으면 도입을 **보류(Reject)**해야 한다고 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md)

## 🔍 64. 재생 중 Frame 900 자막 진입점 Hitch 분석 및 최적화 리뷰 (2026-06-23)
- **내용**: 60초 재생 성능 테스트 중 frame 900 부근(새 자막 진입점)에서 발생하는 frame-drop outlier의 병목 원인(`VideoPlayerPanelView`/`StyledSubtitleTextView`의 2-pass layout, `selectedSubtitleID` publish 등)을 조사하고, 안전한 최소 패치 후보와 False-Confidence 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 없는 구간에서 자막 구간(frame 900)으로 진입 시 `StyledSubtitleTextView`가 새로 렌더링되는데, 이때 개별 라인의 너비를 측정하기 위해 `GeometryReader`와 `SubtitleLineWidthPreferenceKey`를 거쳐 `@State` 값을 업데이트하는 2-pass layout 무효화 루프가 발생함을 규명했습니다. (2) 플레이헤드에 맞춰 `selectedSubtitleID`가 변경(publish)되면서 전체 에디터 캔버스 하위 뷰들이 한꺼번에 무효화되어 CPU 부하를 발생시킴을 확인했습니다.
  - **최적화 대책**: (1) 배경 너비가 `.fit`인 경우에만 `GeometryReader` 측정을 수행하도록 가드를 치는 Conditional GeometryReader Guard, (2) 재생 중 불필요한 `selectedSubtitleID` publish 차단, (3) 자막 텍스트 갱신 시 `disablesAnimations = true` 트랜잭션을 적용해 UI 레이아웃 무효화 파급을 가두는 방법 등을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md)

## 🔍 63. 재생 중 Active Subtitle 전환 및 스크롤 퍼블리시 비용 리뷰 (2026-06-23)
- **내용**: 재생 중 active subtitle 전환/selected/editing sync publish가 11/13인치 Metal default-candidate frame-drop outlier(프레임 드롭 스파이크)를 만드는지 조사하고, 관련 owner 파일과 가장 안전한 좁은(smallest safe) 패치 후보를 찾아 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `activeSubtitleID` 변경 시 `SubtitleEditorPanelView`에서 `scrollTo(id: newValue, animated: true)` 애니메이션이 강제 트리거되는 것을 확인했습니다. 이는 비디오 재생 및 메인 스레드 스케줄링 시점에 SwiftUI offset interpolation 연산 오버헤드를 유발하여 디스플레이 주기에 프레임을 드롭하는 주원인으로 분석되었습니다. (2) active 자막 전환에 맞춰 전체 패널이 무효화되고 텍스트 포커스가 리빌드되어 CPU 연산량이 튀는 현상을 파악했습니다.
  - **최적화 대책**: (1) 재생이 켜진 상태(`isPlaying == true`)에서는 애니메이션을 생략하고 즉시 snap하도록 처리하는 Playback-aware Animation Clamping, (2) 대상 자막이 이미 visible 범위 내에 있거나 이동량이 적을 때 scroll 명령을 차단하는 Viewport Proximity Guard, (3) activeSubtitleID 퍼블리시 단에서 무효화 빈도를 프레임 단위로 디바운스/병합하는 Publish Debouncing 등을 제안했습니다.
  - **덱스 판정**: 수정 채택. 재생 중 active subtitle 전환/퍼블리시 비용이 default-candidate outlier의 유력 owner라는 진단은 채택했습니다. 다만 `SubtitleEditorPanelView`의 playback-aware animation clamping은 재생 중 패널 움직임을 즉시 snap으로 바꿀 수 있어 UI/UX 불변 원칙상 이번 패치에서는 보류했습니다. 대신 `ContentViewModel`의 active subtitle/text 조회를 timeline cache의 `PlaybackSubtitleRangeIndex`와 `displayedSubtitleIndexByID`로 전환하고, playback sync에서 ordered range의 `activeEntry`를 재사용해 선형 검색/중복 lookup을 줄였습니다. Focused test 통과 후 default-candidate 60초 metric은 11-inch CPU p95 `57.1 -> 51.9`, frame-drop p95 `78.43ms -> 71.07ms`, drop `1 -> 1`; 13-inch CPU p95 `57.9 -> 56.1`, frame-drop p95 `237.61ms -> 124.02ms`, drop `4 -> 2`로 개선됐지만 Metal default switch gate는 계속 미통과입니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_playback_active_subtitle_transition_publish_cost_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_playback_active_subtitle_transition_publish_cost_20260623.md)

## 🔍 62. Metal No-Ad 60초 재생 메트릭 잔여 Frame Drops 리뷰 (2026-06-23)
- **내용**: 60초 Metal 재생 성능 테스트 시 11인치 3 drops, 13인치 8 drops로 타겟 기준에 미달하는 병목 원인(재생 클럭, 백그라운드 VAD/파형 연산, 메트릭 하네스 웜업, 메탈 드로우 루프)을 구분하고, 3가지 안전한 패치 후보와 False Confidence 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 시작 극초반 1~2초 내에 MTLRenderPipelineState 컴파일(Metal 셰이더 빌드) 랙이 발생해 2~3 drop을 일으키는 Harness Warmup 병목이 주원인임을 식별했습니다. (2) 타임라인 스크롤/재생 시 백그라운드 파형 연산 및 WebRTC VAD 스레드가 메인 스레드 displayLink 스케줄링 자원을 침식(Thread pool starvation)하여 드롭을 일으킬 가능성을 확인했습니다. (3) 시뮬레이터 displayLink 갱신 지터 노이즈 가능성을 확인했습니다.
  - **최적화 대책**: (1) `makeUIView` 시점에 Metal 셰이더를 사전 빌드하여 첫 렌더 랙을 가드하는 Shader Pre-warming, (2) 파형/VAD 피크 연산 스레드의 GCD QoS를 `.background`로 낮춰 렌더링 스레드 CPU 우선순위를 보장하는 Thread QoS Demotion, (3) UI Test 웜업 구간(초반 2초)을 계측에서 제외하여 노이즈를 필터링하는 Harvester Warmup Exclusion 등을 제안했습니다.
  - **덱스 판정**: 수정 채택. `AISS_TIMELINE_UIKIT_INPUT_OVERLAY`가 꺼진 Metal baseline metric에서는 overlay-only boundary input target을 만들 필요가 없으므로 `SubtitleFrameTrackView`에서 해당 계산을 건너뛰게 했습니다. 이로써 13-inch no-ad metric은 CPU p95/drop count가 `61.4/drop8 -> 56.5/drop4`로 개선됐고, 11-inch는 CPU p95 `53.4`, drop `0`으로 회복했습니다. 반면 Metal pipeline prewarm 실험은 13-inch metric을 CPU p95 `57.1`, drop `7`로 악화시켜 즉시 되돌렸습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_no_ad_60s_metric_remaining_frame_drops_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_no_ad_60s_metric_remaining_frame_drops_20260623.md)

## 🔍 61. 13인치 Metal 재생 메트릭 회귀 리뷰 (2026-06-23)
- **내용**: SwiftUI boundary handles 하드 언마운트 패치 이후, Metal 전용 60초 재생 스크러빙 테스트 하에 13인치 CPU p95 70.7%, frame-drop p95 20.55ms/drop 12로 회귀한 현상을 분석하고, 3가지 안전한 최적화 패치와 False Confidence 테스트 리스크를 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 핸들이 제거되었으나 뷰 바인딩이나 상태 변경에 따라 SwiftUI ZStack 구조 재구성(Layout Invalidation) 오버헤드가 발생하거나, diagnostics 뷰의 매 프레임 무효화 및 `TimelineRenderPacket` 버텍스 재생성 연산 낭비가 겹쳐 CPU 점유율이 70.7%로 상승함을 규명했습니다. (2) 디코더를 비활성화한 시뮬레이터 테스트(`AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`) 결과가 디코더 스레드 경합을 은폐하거나, macOS 호스트 ANGLE 에뮬레이션 오버헤드를 과장하여 가짜 오류(False Alarm) 혹은 가짜 안전(False Confidence)을 낳을 수 있는 테스트 하니스의 한계를 식별했습니다.
  - **최적화 대책**: (1) 패킷 내 플레이헤드 틱을 제외한 자막 기하구조(지오메트리) 불변 시 버텍스 재조립을 건너뛰는 Packet Signature Caching, (2) `TimelineRenderDiagnosticsView`를 프로덕션/테스트 빌드에서 `#if DEBUG` 컴파일 타임 하드 스트리핑, (3) 타임라인 미세 줌/너비 갱신에 픽셀 Clamping/Throttling을 적용해 layoutSubviews 루프 억제 등의 패치 후보를 도출했습니다.
  - **덱스 판정**: 수정 채택. Packet Signature Caching 제안을 `TimelineMetalSurfaceView`의 static-geometry vertex cache로 구현해 playback-only playhead tick에서 static vertex buffer를 재사용하도록 했습니다. Diagnostics compile-time stripping은 계측 UI test 의미를 바꿀 수 있어 보류했고, 대신 metric harness에서 launch interstitial override 보존 및 waveform hitch diagnostics 중복 방지를 반영했습니다. 최신 no-ad Metal-only 60초 metric은 13-inch CPU p95 `70.7 -> 61.4`로 개선됐지만 11-inch drop `3`, 13-inch drop `8`이 남아 Metal default switch는 계속 보류합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_13inch_metal_playback_regression_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_13inch_metal_playback_regression_20260623.md)

## 🔍 60. TimelineInputOverlay Hard-Unmount UI Test Smoke 실패 리뷰 (2026-06-23)
- **내용**: SwiftUI boundary handles를 타임라인 뷰 계층에서 완전히 언마운트(hard-unmount)한 이후, `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`가 accessibility 요소를 찾지 못해 실패하는 문제를 분석하고 진단 로그 좌표 기반 드래그 우회 패치의 위험 요소와 최소 검증 게이트를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayUIView` diagnostics 로그에 대표 boundary target의 window 좌표를 기록하고 UI Test가 SwiftUI handle 대신 이 로그 좌표를 파싱하여 overlay view 위로 직접 드래그를 수행하는 대안을 수립했습니다. (2) 이 우회 패치가 유발할 수 있는 두 가지 False Confidence(좌표 기하학 오프셋 오차로 테스트는 성공하나 실기기는 터치가 안 되는 현상, 렌더 파이프라인이 멈췄음에도 모델 기준 고정 로그 좌표로 성공 오판하는 현상) 위험을 규명했습니다.
  - **최적화 대책**: (1) viewport coordinate의 UIWindow 좌표 변환 행렬 정확성을 단위 테스트에서 검증하는 Calibration Assert 게이트, (2) 고정 좌표 대신 hit margin Proximity 범위 내에서 미세 지터(+5px, -8px)를 주어 힛테스트 실질적 감도를 검증하는 Hit Target Margin Jitter 게이트, (3) 최종 드래그 완료 후 underlying model의 프레임 변경을 강결합 검증하는 Model Mutation Assertion 게이트 등 3대 최소 검증 게이트를 정의했습니다.
  - **덱스 판정**: 수정 채택. 좌표 기반 UI smoke 자체는 채택했지만, 실제 실패 로그에서 단순 테스트 의존성이 아니라 `TimelineInputRouter`가 playhead를 explicit boundary target보다 먼저 판정하는 문제와 `TimelineInputOverlayUIView.point(inside:)`가 bounds 밖 playhead hit로 아래 overlay가 위 boundary target을 가로채는 문제를 확인했습니다. 이에 따라 boundary target 우선순위, bounds-origin 보정, out-of-bounds playhead steal 방지를 코드로 반영했고, `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`를 SwiftUI handle accessibility 요소 없이 diagnostics snapshot 좌표와 overlay sample로 검증하도록 수정했습니다. 11-inch `/tmp/taption-hardunmount-boundary-11-final.xcresult` 및 13-inch `/tmp/taption-hardunmount-boundary-13b.xcresult`에서 smoke 통과를 확인했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_TimelineInputOverlay_hard_unmount_smoke_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_TimelineInputOverlay_hard_unmount_smoke_20260623.md)

## 🔍 59. Metal UIKit Overlay 하에서 SwiftUI Boundary Handles Hard-Unmount 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 활성화 및 Metal/Layer 모드 시, SwiftUI `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView`를 뷰 계층에서 완전히 배제(hard-unmount)하는 구조적 최적화의 리스크(fallback, 텍스트 편집, 팝업, 접근성)와 방어책을 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 팝업 배치(`TouchWidgetPopupContainer`)는 개별 SwiftUI 핸들의 geometry가 아닌 전역 뷰포트 기하학에만 의존하므로 hard-unmount로 인한 팝업 배치 오차 리스크는 없음(Zero Risk)을 검증했습니다. (2) 레거시 런타임 폴백과 하향 호환성을 위해 무조건적 제거가 아닌 조건부 unmount 매크로/플래그(`rendersBoundaryHandleChromeInMetal`) 하에 뷰를 인스턴스화해야 함을 도출했습니다. (3) 핸들 unmount 시 터치 전권이 UIKit Overlay로 가므로, `touchesBegan` 시 동기식 `onTouchBegan` 노티를 통해 텍스트 편집기 포커스가 소실(키보드 churn)되는 것을 선제 차단해야 함을 명세했습니다. (4) 자막 블록(`SegmentTimelineBlockView`)이 여전히 접근성 트리에 노출되므로 VoiceOver 등 접근성 훼손도는 극히 낮음(Low Risk)을 확인했습니다.
  - **검증 게이트**: 핸들 unmount 후 UI integration test(`testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`)를 실행하여 투명 SwiftUI 탭 가짜 성공(False Confidence) 없이 UIKit Overlay가 정상 캡처 및 작동함을 실증하는 1순위 증거 게이트를 수립했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_uikit_overlay_hard_unmount_swiftui_boundary_handles_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_uikit_overlay_hard_unmount_swiftui_boundary_handles_20260623.md)

## 🔍 58. Metal Visual Ownership 잔여 SwiftUI Mounts 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_RENDER_BACKEND=metal` 조건 하에서 SwiftUI 타임라인 트랙 내에 불필요하게 여전히 마운트되거나 갱신(redrawn)되고 있는 비주얼 요소와 발생 가능한 False Confidence(거짓 확신) 위험 및 아키텍처 결함을 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) Metal 렌더링 활성화 시에도 세마포어/백엔드 분기 없이 무조건 마운트되어 테두리를 중복 렌더링(overdraw)하는 `SegmentTimelineChromeOverlayView`를 식별했습니다. (2) `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView`가 시각적으로는 가려지나(`.opacity(0)`, `showsVisualChrome: false`) SwiftUI 트리 내에 터치 인식 가능한 상태로 유지되어, XCUI 테스트가 망가진 오버레이 힛테스트를 우회해 투명 뷰를 터치하고 성공으로 오판하게 만드는 False Confidence 위험을 규명했습니다. (3) 가이드 라인이 Unmount 대신 Opacity 조절로 연산 코스트를 낭비하는 문제를 확인했습니다.
  - **최적화 대책**: (1) `SegmentTimelineChromeOverlayView`를 `renderBackend == .swiftui` 일 때만 마운트되도록 제한, (2) Metal 모드 시 SwiftUI 핸들 뷰들에 `.allowsHitTesting(false)` 및 `.accessibilityHidden(true)`를 강제하여 터치 차단 및 테스트 관통 방지, (3) `DiamondGuideLineView`를 `if` 문으로 완전히 언마운트 처리하는 경량 패치를 제안했습니다.
  - **덱스 판정**: 수정 채택. `SegmentTimelineChromeOverlayView`는 이미 `usesSwiftUISegmentChromeOverlay(for:)`를 통해 Metal/layer에서 빈 layout으로 처리되고 있어 추가 중복 패치는 하지 않았습니다. 대신 segment-local SwiftUI playhead-tail overlay를 SwiftUI backend 전용으로 제한했고, UIKit input overlay가 켜진 Metal/layer 후보 경로에서 숨겨진 SwiftUI boundary handle의 hit-testing/accessibility를 끄도록 반영했습니다. Overlay가 꺼진 Metal/layer diagnostic 경로에서는 SwiftUI handle fallback을 유지합니다. `DiamondGuideLineView`는 Metal/layer boundary chrome 소유 시 opacity 0 대신 hard-unmount로 바꿨습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_visual_ownership_remaining_swiftui_mounts_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_visual_ownership_remaining_swiftui_mounts_20260623.md)

## 🔍 57. TimelineMetalSurfaceView 13-inch Metal 재생 회귀 리뷰 (2026-06-23)
- **내용**: 13인치 시뮬레이터 재생 시 Metal 백엔드 성능 저하(CPU p95 58.2%, frame-drop p95 23.47ms/drop26)의 원인을 분석하고, UI/UX 및 폴백 정합성을 보존하면서 적용 가능한 최소한의 안전한 최적화 패치를 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `draw(in:)` 루틴 내에서 GPU 렌더 버퍼 포화로 프레임을 드롭할 때도 버텍스 생성(`replaceVertices`)을 세마포어 대기 전에 무조건 실행하는 CPU 연산 낭비를 식별했습니다. (2) `configureDrawableSize`가 윈도우 스케일 메인스레드 API를 무겁게 호출하는 작업을 프레임 주기 내 3중 중복 수행하는 병목을 확인했습니다. (3) 0ms 스케줄링 시에도 메인 큐 비동기 디스패치를 강제해 렌더 틱 레이턴시를 늘리는 문제를 파악했습니다.
  - **최적화 대책**: (1) 버텍스 계산을 세마포어 락 획득 후로 미루는 Late Vertex Generation, (2) `draw(in:)` 내부의 중복 `configureDrawableSize` 제거, (3) 지연 없는 즉시 드로우 호출(`workItem.perform()`) 등 3가지 경량 패치를 제안했습니다.
  - **덱스 판정**: 수정 채택. Late Vertex Generation과 `draw(in:)` 내부 중복 drawable size 계산 제거는 채택했고, rect/polygon vertex 조립의 임시 배열 생성도 제거했습니다. 단, 동기 즉시 드로우(`workItem.perform()`)는 13인치 Metal metric에서 CPU p95 `65`, frame-drop p95 `34.2ms`로 악화되어 철회했습니다. 즉시 draw coalescing 실험도 13인치 CPU p95 `64.6`, frame-drop p95 `27.34ms`로 악화되어 철회했습니다. GPU vertex-normalization 실험도 11인치에서 새 frame-drop(`22.64ms/drop6`)을 만들어 폐기했습니다. 최종 채택 후보는 13인치 frame-drop count를 `26`에서 `4`로 줄였지만 CPU gate는 아직 통과하지 못해 Metal default switch는 계속 보류합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_TimelineMetalSurfaceView_13inch_metal_playback_regression_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_TimelineMetalSurfaceView_13inch_metal_playback_regression_20260623.md)

## 🔍 56. Post-Fastpath Full Backend Rebaseline Interpretation 리뷰 (2026-06-23)
- **내용**: Metal Fast path 및 Diagnostics unmount 패치 이후 최신 시뮬레이터 60초 재생 성능 메트릭의 false-confidence 포인트를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 0.00 FPS / 0 drops 수치가 실제로는 수치 수집 누락(harvester trap)일 확률이 높음을 지적하고 이로 인한 가짜 안전(false confidence) 위험을 밝혔습니다. (2) 13인치 시뮬레이터에서 Metal 백엔드가 CPU 60.5% 및 16.84 FPS로 Layer 백엔드(CPU 56.8%, 23.69 FPS)보다 성능이 regressed되는 문제를 식별했습니다. (3) 따라서 120Hz ProMotion 실기기 실증이 끝나기 전까지는 Metal default switch를 보류하고 feature-flag 정책을 유지해야 함을 결론지었습니다.
  - **덱스 판정**: 채택. 최신 rebaseline은 default-switch 근거가 아니라 보류 근거로 문서화했습니다. SwiftUI `0ms/drop0`은 “완벽한 SwiftUI” 증거가 아니라 harvester false-negative 가능성이 있어 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1` metric opt-in과 `frame_drop_p95_source` 필드를 추가했습니다. 11인치 SwiftUI 재측정에서 `11.06ms/drop2/source=drop_events`가 확인되어 이전 0-drop 수치는 과소수집으로 판정했고, Metal은 계속 feature-flagged 상태로 유지합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_post_fastpath_backend_rebaseline_interpret_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_post_fastpath_backend_rebaseline_interpret_20260623.md)

## 🔍 55. Metal Playback Diagnostics Overhead Gate 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` default-switch blocker 해결을 위해 시뮬레이터 frame-drop 및 CPU 성능을 저해하는 요인을 추적하고, `TimelineRenderDiagnosticsView`의 잦은 `updateUIView` 무효화 루틴과 `TimelineRenderDiagnosticsSignature`의 매 프레임 시그니처 연산 부하 등 아키텍처/QA 관점의 오버헤드와 롤백 가드를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 레이아웃상 `isHidden = true`로 가려진 DiagnosticsView가 `currentFrame`이 매번 변경될 때마다 SwiftUI 런타임의 뷰 무효화를 발생시켜 불필요하게 CPU를 점유하는 오버헤드를 규명했습니다. (2) 프로덕션/릴리즈 빌드 단계에서 이DiagnosticsView를 렌더 트리에서 완전히 배제(unmount)하기 위한 기능 플래그 `enableTimelineDiagnosticsLogging = false` Seam을 제안했습니다. (3) 뷰포트 배율이나 위치가 변하지 않고 단순 재생 틱만 흐를 때는 시그니처 갱신을 생략(currentFrame을 시그니처에서 제거)하는 최적화와 검증용 focused unit test 2종(`testDiagnosticsViewUnmountsOnReleaseMode`, `testDiagnosticsSignatureExcludesPlayheadFrameTicks`)을 도출했습니다.
  - **덱스 판정**: 수정 채택. `TimelineRenderDiagnosticsView`는 `AISS_TIMELINE_DIAGNOSTICS_LOGGING=1`일 때만 마운트되도록 기본 unmount 경로를 추가했고, diagnostics가 필요한 UI tests는 해당 flag를 명시적으로 켜게 했습니다. 함께 `TimelineMetalSurfaceView`는 screen-only drawable fast path(`framebufferOnly == true`, `presentsWithTransaction == false`)를 쓰도록 보강했습니다. currentFrame 시그니처 제거는 diagnostics가 기본 unmount된 뒤에도 계측 모드 샘플 의미를 바꿀 수 있어 이번 패치에서는 보류했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_playback_diagnostics_overhead_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_playback_diagnostics_overhead_20260623.md)

## 🔍 54. Render-Only Preview Commit Split Gate 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` Metal Full Migration Completion Protocol 5번 Keep Preview And Commit Fully Split 규칙 하에서, 임시 프리뷰(`subtitleDragPreviewSubtitles`)와 원본 모델(`subtitles`)을 완전히 분리할 때 발생할 수 있는 거짓 확신(False Confidence) 위험 요소(Undo/Redo 시 Stale 캐시 잔존, 드래그 도중 Autosave 시의 정합성 괴리)를 분석하고, owner 파일 및 필요한 focused test 후보를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `undoSubtitleEdit()` / `redoSubtitleEdit()` 시 원본 모델만 롤백되고 임시 드래그 오버라이드 캐시가 `nil`로 리셋되지 않아 화면상에 롤백 전의 임시 형상이 잔존하는 심각한 Visual Stale 위험을 식별했습니다. (2) `performAutosaveBackup`은 `subtitles` 원본만 직렬화하여 영구 오염 위험은 없으나 드래그 중간 상태에서 저장 시 파일 백업본과 뷰포트 레이아웃 간 1프레임 미세 지오메트리 차이가 발생할 여지를 파악했습니다. (3) 이 위험을 가드하기 위한 3종의 focused unit test(`testUndoRedoClearsSubtitleDragPreviewSubtitles`, `testAutosaveDuringDragPreservesModelIntegrity`, `testDeleteOrMergeResetsDragPreviewState`)와 소스 이음새(undo/redo 진입 시 `clearSubtitleDragRenderOnlyPreview` 강제 선행 호출)를 도출했습니다.
  - **덱스 판정**: 수정 채택. `undoSubtitleEdit()` / `redoSubtitleEdit()`와 delete row / delete selection / silence delete source mutation 직전에 `clearSubtitleDragRenderOnlyPreview()`를 추가했습니다. `ContentViewModelSubtitleDragPreviewTests`에는 delete, undo/redo, save/autosave document source integrity 케이스를 추가했고, merge/overwrite는 기존 clear-path 테스트와 함께 유지했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_render_only_preview_commit_split_gate_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_render_only_preview_commit_split_gate_20260623.md)

## 🔍 53. Metal Default Candidate Boundary Handle Smoke 리뷰 (2026-06-23)
- **내용**: Phase 6 candidate 조합에서 boundary/diamond handle을 UIKit overlay가 실제 capture하여 처리하는지 검증하는 UI smoke 테스트에 대해 발생 가능한 세 가지 거짓 확신(False Confidence) 포인트(XCUI의 접근성 트리 관통 오진, 보이지 않는 비활성 크롬의 탭 성공, 드래그 중 캡처 타겟 유실)를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) XCUIElement가 zIndex를 무시하고 accessibility tree를 뚫고 터치하여 SwiftUI 레거시 제스처를 작동시킬 우려가 있으므로, 스크러빙 진행 로그의 `target_kind == "boundary_handle"`를 반드시 검증해야 함을 식별했습니다. (2) On-Demand chrome 상태와 동기화되지 않은 비가시성 다이아몬드 핸들의 탭 오동작을 막기 위해 드래그 전 `isHittable == true` 및 `accessibilityValue == "selected"` 가드Assert를 제안했습니다. (3) 가로 드래그 중 y축 이탈 등으로 인해 타겟이 `.none`이나 `.segment`로 흘러가 동작이 끊어지는 target drift 방지를 위해 시퀀스 락(Lock) 확인 방어책을 수립했습니다.
  - **덱스 판정**: 수정 채택. `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`를 추가해 `timeline_input_overlay_sample target_kind == "boundary_handle"`, `capture_decision == "capture"`, expected `boundary_kind`, actual terminal commit source, and moved-sequence capture lock을 Assert했습니다. `isHittable` / `accessibilityValue == "selected"` 가드는 overlay-owned input 구조에서 XCUI tree와 결합되어 flaky 또는 거짓 확신을 만들 수 있어 이번 default-candidate gate에서는 보류했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_default_candidate_boundary_handle_smoke_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_default_candidate_boundary_handle_smoke_20260623.md)

## 🔍 52. Metal Default Candidate Smoke Assert Fields 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` Phase 6 Default Candidate Trial을 진행할 때 환경변수 조합(`AISS_TIMELINE_RENDER_BACKEND=metal`, `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, on-demand handles/chrome, `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1`)에 따른 Unit/UI 테스트의 silent fallback(자동 레거시 롤백)과 false confidence(가짜 성공)를 선제 방어하기 위해 검증 단계에서 Assert해야 할 핵심 로그 및 상태 필드 매트릭스를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) Unit Test 단에서는 `packet.backend == .metal`, `swiftUIOverlayNodeEstimate < 10`(노드수 축소 실증), `usesDashedStroke`(경계 점선 필드), 자막 모델 프레임 불변성(`startFrame` 보존) 등을 명시적으로 Assert해야 함을 수립했습니다. (2) UI Test 단에서는 드래그/스크러빙 조작 완료 직후 AutomationLogger 버퍼를 파싱하여 `render_backend` == `"metal"`, `display_hz` >= `120`, `preview_target_kind` 및 `behavior` 등의 필드를 Assert 강결합하여 가드할 것을 설계했습니다.
  - **덱스 판정**: 일부 채택. `TimelineRenderDiagnosticsView`에 후보 조합 flag 로그(`uikit_input_overlay_enabled`, `on_demand_handles_enabled`, `on_demand_chrome_overlays_enabled`, `render_only_drag_preview_enabled`, `playback_render_fps_cap`)를 추가했고, Metal global-canvas UI smoke가 해당 field와 overlay-ended actual commit sample을 강결합 Assert하도록 반영했습니다. 현재 11/13인치 시뮬레이터 sample은 `display_hz == 60`으로 보고되므로 `display_hz >= 120` Assertion is 보류하고, `playback_render_fps_cap == 120` 및 실기기 ProMotion proof를 별도 default-switch gate로 유지합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_default_candidate_smoke_asserts_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_default_candidate_smoke_asserts_20260623.md)

## 🔍 51. TimelineInputOverlay Global Canvas Keyboard Preservation 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 활성화 상태에서 글로벌 캔버스 스크러빙 제스처를 UIKit Overlay 경로로 전환했을 때 기존 SwiftUI의 에디터 키보드 보존 정책 및 포커스 유지가 회귀 없이 동일하게 보장되는지 분석하고, 컴포넌트 간 유실될 수 있는 취소/종료 복구 이음새(cancel recovery seam)를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 터치가 닿는 즉시 `.began` phase에서 동기식으로 `onUserNavigationStarted()`가 호출되도록 라우팅 정책을 설계해야 키보드가 껌뻑이며 내려앉는 Churn(Keyboard dismissal race) 현상을 예방할 수 있음을 규명했습니다. (2) 기존 SwiftUI의 `@GestureState` 해제 시 작동하는 세션 취소 복구(Cancel Recovery) 장치가 차단되므로, UIKit의 `touchesCancelled` 이벤트 발생 시 `cancelsScrub = true` 신호를 명확하게 리턴받아 `endScrubGestureSessionIfNeeded()`를 명시적으로 트리거하는 복구 Seam의 완결이 필수적임을 도출했습니다.
  - **덱스 판정**: 수정 채택. `SubtitleGlobalCanvasView`에 `onKeyboardNavigationTouchBegan/Ended` 배선을 추가하고, timeline text editing 또는 keyboard preservation 상태에서만 overlay capture 경로와 기존 SwiftUI gesture 경로가 같은 키보드 보존 콜백을 쓰도록 반영했습니다. Overlay flag 활성화 중에는 SwiftUI global-canvas scrub gesture를 비활성화하여 `TimelineInputOverlayView`가 실제 capture owner가 되도록 보정했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_global_canvas_keyboard_preservation_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_global_canvas_keyboard_preservation_20260623.md)

## 🔍 50. Overlay Metal Global Canvas UI Smoke UITest 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` + `AISS_TIMELINE_RENDER_BACKEND=metal` 환경에서 실행할 global canvas scrub smoke UITest를 설계하고, 기존의 복잡한 키보드 감사용 테스트와 중복되지 않도록 최소 검증 포인트와 발생 가능한 거짓 확신(False Confidence) 위험 요소를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 활성 백엔드 실증(`render_backend == metal`), 패스스루 후 가로 스크롤 오프셋 변위 검증, 드래그 중 missed_frames 무손상 검증이라는 3대 최소 검증 포인트를 도출했습니다. (2) 기능 플래그 오작동 시 레거시 SwiftUI로 조용히 하향 후퇴(Silent Fallback)하여 성공 오판을 유발하는 False Confidence 위험 및 Assert 강결합 방어책을 수립했습니다. (3) XCUIElement Drag API의 저해상도 마우스 에뮬레이션과 120Hz 실기기 햅틱/Pencil 주사율의 차이, macOS Metal 에뮬레이션과 iPad Silicon TDR 하드웨어 크래시 검증 한계 등을 명시했습니다.
  - **덱스 판정**: 일부 채택. `render_backend == metal` 및 overlay sample `capture_decision == capture` assert는 채택했습니다. 다만 이번 `docs/nle_engine/optimize.md` gate는 global canvas를 overlay-owned input route로 승격하는 단계이므로, pass-through만 검증하라는 제안은 보류했습니다. 120Hz 실기기 성능 증거는 여전히 별도 default-switch gate로 남깁니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_overlay_metal_global_canvas_smoke_uitest_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_overlay_metal_global_canvas_smoke_uitest_20260623.md)

## 🔍 49. TimelineInputOverlay Boundary Route Policy 리뷰 (2026-06-23)
- **내용**: UIKit `TimelineInputOverlayView`가 자막 경계의 다이아몬드(`.pairedBoundary`) 및 화살표(`.singleEdge` / `.singleEdgeMove`) 제스처 입력을 캡처하여 기존 SwiftUI 제스처 오너와 동등하게 라우팅할 때 발생하는 콜백 격리 결함, 롱프레스 지연 바인딩(late binding) 실패, 키보드 보존 타이밍 유실에 의한 Churn(키보드 껌뻑임) 등의 아키텍처/QA 회귀 위험 요소를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다이아몬드 조작용 콜백 세트와 화살표 조작용 콜백 세트가 각자 힛테스트 결과에 매핑되어 상호 간섭 없이 전달되도록 격리 구조를 제안했습니다. (2) UIKit Overlay가 터치를 전역 캡처해 SwiftUI의 롱프레스 제스처 타이머가 정지되는 위험을 해결하기 위해 0.4초 타이머 감지 상태 머신을 오버레이 내부로 이전하여 late binding하는 모델을 설계했습니다. (3) 터치 개시(`.began`) 시점에 즉시 동기식으로 `onTouchBegan`을 SwiftUI에 전달하여 iOS 윈도우 키보드 해제를 방어해야 함을 규명했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_timeline_input_overlay_boundary_routing_policy_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_timeline_input_overlay_boundary_routing_policy_20260623.md)

## 🔍 48. Boundary Handle Input Metadata Parity 리뷰 (2026-06-23)
- **내용**: `TimelineRenderPacket`/`TimelineInputRouter`에 boundary handle hit target metadata를 추가하여 다이아몬드/화살표/동적 동작(behavior) 정보를 탑재하려는 설계안과 관련해, 기존 SwiftUI `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView` 터치 지오메트리 및 상태 매핑 간의 불일치(parity risk)와 검증 테스트 포인트를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 화살표의 오프셋 편향(`offsetX`) 및 키보드 상태별 가변 너비(12px~54px)와 다이아몬드의 34px 고정 중앙 정렬 등 기하학적 형상 오차를 식별했습니다. (2) 다이아몬드 핸들의 줌 수준에 따른 실제 렌더링 가시성 상태를 라우터 힛테스트에 연동하지 않을 경우 보이지 않는 유령 크롬이 터치를 가로채는 위험을 확인했습니다. (3) 롱프레스에 의한 단일 경계 이동 모드(`.singleEdgeMove`)와 같은 동적 상태 전이는 최초 힛테스트 시점(`.began`)에 섣불리 결정하지 않고 드래그 동작 중에 늦은 바인딩(late binding)으로 우회 처리해야 함을 규명했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_boundary_handle_metadata_parity_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_boundary_handle_metadata_parity_20260623.md)

## 🔍 47. UIKit Input Overlay Playhead Routing 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`의 캡처된 입력을 `SubtitleFrameTrackView`를 통해 기존 플레이헤드 스크럽 콜백으로 전달하는 playhead-only 패치 계획에 대해 state ownership 불일치, 120Hz 고주파 중복 스크럽에 의한 디코더 병목, 포트레이트 편집 모드에서의 포커스 훼손 등의 아키텍처/QA 회귀 위험 요소를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 스크러빙 진행 중 재생을 일시정지시키고 단방향 상태를 보존할 수 있도록 `onTrackpadPlayheadMovementModeChanged(true)`와의 생명주기 바인딩을 설계했습니다. (2) `touchesMoved`에서 프레임 번호 중복 필터링을 수행하고, 드래그 도중 `finished = false` 경량 seek를 사용하며 릴리즈 순간에만 `finished = true`를 1회 트리거하여 디코더 부하를 예방하는 대책을 수립했습니다. (3) 편집 모드 스크러빙 시작 시 포커스 강제 해제(`dismissPortraitEditing`) 처리를 보장하는 이음새 연동을 제안했습니다.
  - **덱스 판정**: 수정 채택. 이번 패치는 playhead-only로 제한하고, active captured target 보존, content/viewport 좌표 변환, `finished = true` release-only 매핑, cancel cleanup, moved 중복 프레임 필터링을 반영했습니다. Boundary handle은 diamond/arrow/behavior 구분 정보가 router에 들어오기 전까지 기존 SwiftUI gesture owner로 pass-through합니다. 편집/키보드 정리는 새 경로를 만들지 않고 기존 `onUserNavigationStarted` 및 trackpad playhead scrub owner 경로를 재사용합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md)

## 🔍 46. UIKit Timeline Input Overlay Pass-Through Policy 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`가 `zIndex(80)`으로 타임라인 최상단을 점유하고 있는 상황에서 UIKit 터치 캡처로 인해 발생할 수 있는 SwiftUI 텍스트 필드 포커스 락, 핀치 줌 및 뷰포트 스크롤 먹통, 에디터 해제 탭 오동작 등의 핵심 UI/UX 회귀 위험 요소를 규명하고 타겟별 조건부 패스스루(Pass-Through) 정책을 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 플레이헤드(.playhead) 및 바운더리 핸들(.boundaryHandle)은 제스처 감도 확보를 위해 UIKit Overlay가 항상 독점 캡처하도록 권장했습니다. (2) 자막 세그먼트(.segment)는 터치 즉시 캡처하지 않고, 탭에 의한 텍스트/커서 편집 진입을 허용한 후 가로 드래그 임계치 초과 시 조건부 캡처로 전환하는 Seam이 필요함을 식별했습니다. (3) 배경 및 빈 공간(.globalCanvas, .none)은 무조건 터치를 통과(`return nil`)시켜 SwiftUI 뷰포트 제스처와 에디터 dismissal 탭이 정상 작동하도록 매트릭스를 수립했습니다.
  - **덱스 판정**: 수정 채택. 실제 commit ownership이 아직 SwiftUI에 남아 있으므로 이번 패치는 segment/globalCanvas/none을 pass-through로 두고, playhead/boundaryHandle만 overlay capture 후보로 제한했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md)

## 🔍 38. Optimize Phase 7/8 증거 게이트 및 False Confidence 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 실행 중 남은 Phase 7/8 항목을 코드 단위로 닫을 수 있는 항목과 11/13인치 시뮬레이터 또는 실기기 로그가 없으면 완료 처리하면 안 되는 항목으로 분리하기 위해 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `Commit model changes only on drag end`는 `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` 기본값을 render-only로 전환하고 테스트로 고정하면 코드 단위 완료 후보라고 판단했습니다. (2) normal/edit selection sync, backend 비교, regression checklist는 실제 focus cycle, 60초 playback/frame-drop metric, popup/ad/save/VAD/project workflow 증거가 없으면 완료로 마킹하지 말아야 한다고 분리했습니다. (3) 드래그 중 autosave나 gesture cancel이 끼어드는 경우 render-only preview가 유실될 수 있는 false confidence 위험을 추가 확인했습니다.
  - **덱스 판정**: 채택. `TimelineRenderPerformanceTuning.defaultUsesRenderOnlySubtitleDragPreview`를 `true`로 전환하고, `ContentViewModelSubtitleDragPreviewTests`로 boundary/segment/selection preview가 `subtitles`를 바꾸지 않고 finish에서만 commit되는지 증명했습니다. 단, Phase 8 backend 비교와 11/13 시뮬레이터/실기기 워크플로우 항목은 실제 증거 전까지 미완료로 유지합니다.
  - 물리 산출물: `docs/agent_communication/sentinel/handoffs/review_optimize_phase7_phase8_remaining_20260623.md`

## 🔍 44. Metal 타임라인 렌더러 프레임 케이던스(preferredFramesPerSecond) 패치 리뷰 (2026-06-23)
- **내용**: `TimelineMetalSurfaceView`가 `packet.metrics.displayHz`에 따라 `preferredFramesPerSecond`를 설정하는 패키지 변경안의 회귀 위험 요소를 검토하고, ProMotion 120Hz 렌더링 목표에 도달하기 위한 실질적인 스케줄러 병목을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 이전 패치에서 50ms 고정 지연은 이미 제거됐으므로, 이번 리뷰는 `preferredFramesPerSecond`만으로 자동 연속 렌더링이 켜지지는 않는다는 한계를 반영해 `MTKView` FPS 목표치를 `packet.metrics.displayHz`와 playback FPS cap으로 clamping하고 setter 중복 호출을 막는 범위만 채택했습니다. on-demand draw 모델과 UI/UX는 유지합니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_cadence_patch_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_cadence_patch_20260623.md)

## 🔍 45. Metal/Layer 세그먼트 크롬 오버레이 pruning 리뷰 (2026-06-23)
- **내용**: `SegmentTimelineChromeOverlayView`를 `layer`/`metal` backend에서 마운트하지 않고 render surface의 segment fill/stroke에 맡기는 최적화 패치의 시각 회귀 위험을 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 순수 시각 overlay pruning 자체는 채택하되, Metal backend에서 dashed segment의 base solid stroke가 dashed gap을 메울 수 있다는 지적을 반영해 `usesDashedStroke` segment는 Metal 기본 solid stroke를 생략하고 기존 dashed preview primitives만 보이도록 보완했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md)

## 🔍 43. 2D Metal 렌더러 전체 마이그레이션 단계별 계획 아키텍처 리뷰 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` 및 기존 렌더러/터치 오버레이 명세에 따라 Metal 전체 마이그레이션을 완성하기 위한 단계별 계획의 architecture risk(상태 레이아웃 지터, 백그라운드 TDR 크래시, 터치 포커스 락 등), 롤백 복구 수단, default backend 스위칭 합격 기준을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 프레임워크와 Metal/UIKit Overlay 간의 1프레임 단위 비동기 줌/스크롤 지터링 및 백그라운드 렌더 중단 누락에 의한 TDR GPU 크래시, 터치 가로채기로 인한 에디터 포커스 데드락 등의 3대 위험 요인을 식별했습니다. (2) 이를 제어하기 위해 `AISS_TIMELINE_RENDER_BACKEND` 환경변수 런타임 폴백 복구 및 UIKit Overlay 격리 플래그, 드래그 프리뷰 분리 토글을 롤백 안전 세마포어로 수립했습니다. (3) 기본 백엔드를 `.metal`로 전환하기 위한 4대 합격 기준(ProMotion 120Hz 실기기 missed_frames 70% 감소, CPU 15% 개선, 1픽셀 오차 미만의 visual parity 및 Pencil/Gesture 반응도, Background/Foreground TDR 생명주기 통과)을 구조화했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_metal_full_migration_plan_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_metal_full_migration_plan_20260623.md)

## 🔍 42. Regression Checklist 최종 3개 잔여 명세(VAD/임시 폴더) 검증 분석 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md` Regression Checklist에 명시된 남은 3개 비시각적/구조적 항목(VAD 완료 전 Waveform 노출, VAD progress 가시성, 임시/프로젝트 폴더의 Files 앱 연동)에 대하여 발생 가능한 False Confidence(거짓 확신) 위험 및 Cheapest-first(가장 저렴한) 증명 게이트를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
  - **조치 결과**:
  - **검토 결과**: (1) VAD 전 Waveform 노출 요건은 소형 미디어 로드 시 연산 직렬화(await chain) 결함을 오진할 위험이 크므로, Mock Loader의 비동기 지연(`Task.sleep`) 전이 상태 XCTest 게이트를 수립했습니다. (2) VAD progress 가시성은 값의 갱신 외에도 실제 SwiftUI 스택 레이아웃 클리핑 우려가 있으므로 시뮬레이터 snapshot 획득 검증을 게이트로 수립했습니다. (3) 임시/프로젝트 폴더 가시성은 Sandbox 권한 오진 예방을 위해 Plist 정적 유효성 스크립트(`validate_version.sh` 내 PlistBuddy 연동)와 실기기 Files app 수동 연동 실증을 각각 1, 2단계 최종 게이트로 제안했습니다.
  - **덱스 판정**: 수정 채택. slow VAD mock 전이 상태 XCTest와 Files-visible plist/path 검증은 즉시 반영했고, 실기기 Files app 수동 탐색과 VAD progress snapshot은 다음 기기/시각 증거 확장 게이트로 남겼습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md)

## 🔍 41. docs/nle_engine/optimize.md 미체크 체크박스 종결 가드(Closeout Guard) 분석 (2026-06-23)
- **내용**: `docs/nle_engine/optimize.md`에서 아직 체크되지 않은 항목들을 전수 조사하여, 기존 XCTest 유닛 테스트 결과만으로 정직하게 체크할 수 있는(XCTest-Closeable) 항목과, 시뮬레이터/기기 시각적/정량적 실증 자료가 축적되기 전까지 체크를 엄격히 제한해야 하는(Closeout-Blocked) 항목을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 렌더 패킷 내 프리미티브 추가(Phase 2), 드래그 프리뷰 디커플링(Phase 7), 프로젝트 입출력/자동저장/광고 게이팅 등(Phase 8 및 Regression)은 기존 유닛 테스트 통과로 완료 처리 가능함을 규명했습니다. (2) UI 스크롤/제스처 캡처 및 Metal rendering smoothness, 120Hz ProMotion 실기기 drop 0, multi-track boundary logic 등은 UI test 및 simulator/connected-device manual verification 증거(xcresult, log, recording) 확보 전에는 Closeout-Blocked 상태임을 식별했습니다.
  - **최적화 대책**: closeout 시점에 테스트 스위트 전체 합격 여부를 정량적으로 확인하고, 미해결(Blocked)된 3개 항목은 체크 마킹을 제한한 상태에서 warning을 남기고 release 승인 전 수동 proof를 필수 요구하도록 잼민이-덱스 게이트를 보완할 것을 제안했습니다.
  - 물리 산출물: [docs/agent_communication/sentinel/handoffs/review_optimize_closeout_guard_20260623.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_optimize_closeout_guard_20260623.md)
