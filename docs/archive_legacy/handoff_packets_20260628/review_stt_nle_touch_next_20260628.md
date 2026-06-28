DEX_REVIEW_READY
역할: 서린
범위: Taption STT proof + NLE/touch next-action false-confidence audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
- [debug.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/debug.md)
결론:
STT 개선 사항(Medium force-delete, 즉시 progress, streaming/editable)의 잔존 거짓 신뢰 리스크를 진단하고, 미사용 락 영역을 보존하며 점진 수정을 보장하는 NLE/Touch 부위의 smallest safe next patch 후보 및 확장 테스트에 필수적인 최소 로깅 규격을 정의했습니다.

findings:
1. **STT 변경 Proof의 잔존 거짓 신뢰 리스크 (False-Confidence Risks)**
   - **Medium force-delete 리스크**: 매페네스트/체크섬 부재로 실제 다운로드가 비활성화되어 있는 상황에서, 껍데기(no-op/stub) 경로 삭제의 `extra_remaining_file_count=0` 통과를 믿고 실제 중단 취소/삭제 시의 파일 잔류/권한 예외가 해소되었다고 신뢰하는 리스크.
   - **Start 즉시 progress 리스크**: 버튼 클릭 즉시 진행률을 `0.08`로 하드코딩 표출하여 progress_visible 검증을 강제 통과시킴으로써, 백그라운드 Core ML 기동 단계에서 OOM 크래시나 스레드 데드락이 발생해도 정상 작동으로 간주해 버리는 리스크.
   - **Streaming/Editable 리스크**: STT2/VAD가 `not_run` 상태인 단일 progressive 런타임 하에서만 테스트를 수행하고, 이중 비동기 스레드 연동 시의 사용자 편집 자막(`user_edited`) 덮어쓰기 방지 및 progressive 갱신 락 타이밍 안전성을 조기 신뢰하는 리스크.

2. **NLE 완전 전환/터치 반응성 개선 smallest safe next patch 후보**
   - **후보 1: Snapping Candidate Pre-filter (Snapping Seam)**
     - `SubtitleBoundarySnapping.swift` 자체를 수정하지 않고, snap 계산 계산기 진입 전에 background pre-scan(`VideoCutBoundaryBackgroundDetector`) 데이터의 정렬 상태 및 가치 필터링을 사전 수행하여 캐시 구조체(`SnapCandidateCache`)에 갱신하는 패치.
   - **후보 2: Throttled Playhead State Publisher**
     - 재생 및 스크러빙 시 뷰포트 상태 퍼블리싱 오버헤드를 막기 위해, 터치 드래그 세션 중에만 `isScrubbingActive` 플래그를 연동하여 고빈도 타임스탬프의 SwiftUI 유입 빈도를 throttling/coalescing 하는 외부 래퍼 패치.
   - **후보 3: Touch Widget Gesture Deferring Interceptor**
     - 감도 조절을 위해 제스처 정책 코드(`TimelineTrackpadGesturePolicy`) 자체를 흔들지 않고, 터치 위젯 상위에 최소 오프셋 임계값(min drag offset)을 필터링하는 Geometry 계층의 intercept overlay를 두어 민감도를 3배 제어하는 패치.

3. **basic -> full 또는 STT 포함 full로 확장 시 최소 로그/트레이스 필드**
   - **기본 런 정보**: `proof_run_id`, `app_version` / `app_build`, `connected_device_id`, `blank_state_required_passed` (자막 [x] 선행 여부).
   - **재생 성능**: `playback_fps_p95` (120Hz 대비 실측), `playback_cpu_p95`, `playback_frame_drop_count`.
   - **편집기 상태**: `active_subtitle_id` / `selected_subtitle_id`, `keyboard_navigation_mode` (`timeline` / `subtitleEditor`), `is_keyboard_visible`.
   - **STT 메트릭 (stt_menu_actions 용)**: `whisper_model_id`, `recognition_prepare_source` (`prewarm_task` / `direct_prepare`), `recognition_prepare_cache_hit`, `progress_fraction` (`0.08` 이상 확인), `extra_remaining_file_count`.
   - **침묵 제어 (Silence Add/Edit/Del 용)**: `action_type` (`add`, `edit`, `delete`), `target_gap_id`, `timeline_subtitle_count_delta`, `boundary_overlap_detected` (1프레임 반올림 겹침 감지 여부).

defer: (none)
덱스 확인 포인트:
- `large-v3-turbo` 및 `SpeechAnalyzer` 등의 다중 백엔드 spike 도입 전, single model 웜업 캐시 히트 동작의 디바이스 재현율 모니터링.
- 제스처 꼬임 예방을 위해 `TimelineViewportState`의 SwiftUI 발행 병목을 throttle 처리하는 Seam 패치 수립.
