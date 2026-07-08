DEX_REVIEW_READY
역할: 서린 (QA Specialist / False confidence analyst)
범위: C125 post-C124 NLE owner QA skepticism
읽은 파일:
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
- `ios/Taption/UI/Release/TimelineContexts.swift`
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/test_analyze_device_timeline_log.py`
- `docs/planning_queue/ACTION_ITEMS.md`

결론:
- C124 static text surface pruning 도입 이후 standard dense NLE 재생의 CPU p95는 56.9%로 최적화 목표(<= 65%)를 만족하지만, high-zoom text-visible 재생 모드에서는 CPU p95가 73.4%로 상승하여 목표를 달성하지 못했습니다.
- 원인은 **SwiftUI 뷰 트리 갱신 및 뷰 계층 구조의 동적 디핑(Diffing) 오버헤드**입니다. `SubtitleFrameTrackView` 내부에서 `isSliceDeleteActive`를 판정하기 위해 `context.videoState.currentFrame`을 참조하고 있어, 매 재생 프레임마다 타임라인 전체 세그먼트 뷰들의 body 재평가가 강제 유발되고 있습니다.
- 다음 최적화 단계인 C125의 owner 후보는 **"자막 트랙 및 세그먼트 뷰 계층구조를 고주파 Playback/Playhead 틱 업데이트로부터 디커플링(Decoupling)하는 구조적 격리"**로 명확히 정의됩니다.
- C125 검증을 위해 `is_c125_playback_invalidation_decoupling_active` 및 `c125_decoupling_ratio`를 도입하고, 기존 C124의 "at-least-once" 검증의 허점을 보완하기 위해 strict ratio check `--min-c124-required-fields-ratio 1.0`을 제안합니다.

findings:
1. **CPU p95 초과 (73.4%) 및 Invalidation 메커니즘 분석**:
   - `SubtitleFrameTrackView`의 body 내에서 `isSliceDeleteActive` 계산이 재생 헤드 프레임(`context.videoState.currentFrame`)에 강하게 결합되어 있어 매 틱(30Hz/120Hz)마다 모든 `SegmentTimelineBlockView`가 재생성되거나 body가 재평가됩니다.
   - `SegmentTimelineBlockView`가 `Equatable`을 채택하지 않고 있어, 트랙 뷰가 무효화(invalidation)될 때마다 전체 세그먼트 블록 뷰들이 연쇄적으로 디핑(diffing)을 겪게 되며, 이는 캐시 히트율이 100%임에도 불구하고 CPU 점유율을 상승시킵니다.
   - **C125 최적화 방향**: 재생 중에는 `isSliceDeleteActive` 계산을 바이패스(false 고정)하고, 플레이헤드와 상단 위젯 라인을 독립 레이어로 분리하며, `SegmentTimelineBlockView`에 `EquatableView` 장벽을 구현하여 뷰 갱신을 격리해야 합니다.

2. **C125 검증 파이프라인의 False Confidence 위험 및 Widget 계약**:
   - **유휴 구간 재생 오염**: 자막이 없거나 일시정지 상태인 구간의 낮은 CPU 점유율이 전체 p95 평균을 왜곡할 위험이 있습니다. C125 proof는 반드시 active playback 및 dense subtitle 구간 데이터만 필터링해야 합니다.
   - **플레이헤드-위젯 분리(Detachment) Risk**: 격리 최적화 중 playhead overlay의 좌표가 timeline scroll offset과 비동기화될 위험이 있습니다. `playhead_grip_line_desync_px_max == 0.0px` 가드를 유지해야 합니다.
   - **01.00.15 계약 보존**: time widget 108.0pt, subtitle preview widget 240.0pt width guard 및 applied-below-measured count `0` 규칙을 유지해야 합니다.

3. **C125 Parameter 및 C124 Gap 보완 검증 제안**:
   - **C124 Logging Gap**: 기존 `analyze_device_timeline_log.py`는 required fields가 최소 1회만 발견되면 통과시키는 취약점이 있습니다. 이를 보완하기 위해 모든 surface record에 field가 존재하는지 확인하는 `--min-c124-required-fields-ratio` (기본값 1.0) 규칙을 추가합니다.
   - **C125 Parameter 제안**:
     - `is_c125_playback_invalidation_decoupling_active`: 데코플링 활성화 여부 (Boolean)
     - `c125_subtitle_track_body_eval_count`: track body 호출 횟수 (Integer)
     - `c125_segment_block_body_eval_count`: block body 호출 횟수 (Integer)
     - `c125_decoupling_ratio`: 1.0 - c125_subtitle_track_body_eval_count / c125_playback_tick_count (Float, 목표치 >= 0.95)
   - **Unit Tests 제안 (4종)**:
     - `test_c124_strict_ratio_check_fails_on_partial_logging`: required fields 일부 누락 시 fail 검증.
     - `test_c125_validation_passes_on_high_decoupling`: decoupling ratio >= 0.95 시 성공 검증.
     - `test_c125_validation_fails_on_low_decoupling`: body evaluation이 tick에 비례해 증가 시 실패 검증.
     - `test_c125_validation_fails_on_missing_decoupling_evidence`: evidence field 누락 시 실패 검증.

defer:
- 고배율 재생 시 SwiftUI 뷰 바인딩 차단으로 인한 gesture interaction(드래그, 탭 타겟 검사) 간섭 여부 검증은 NLE 스터터(hitch) 최적화 배치인 `subtitle-boundary-playback-hitch` 단계에서 연계 검증하도록 이관합니다.

덱스 확인 포인트:
- `SubtitleFrameTrackView.swift` 내부에서 `context.videoState.currentFrame`을 참조하는 `isSliceDeleteActive` 클로저의 연산을 제거하고, playback 중에는 이 계산을 바이패스(playback 중 slice delete는 동작하지 않으므로 false 고정)하거나 playhead state가 아닌 drag active state 바인딩을 통해 간접 트리거하도록 수정해 주십시오.
- `SegmentTimelineBlockView`에 `Equatable`을 준수하게 하거나 view wrapper를 활용하여, activeSubtitleID나 selectedSubtitleID의 실제 변화가 해당 segment ID와 무관한 경우 body 호출 자체가 트리거되지 않도록 뷰 계층 무효화 격리벽(invalidation barrier)을 확실하게 덱스 수준에서 빌드해 주십시오.
