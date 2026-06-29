DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: subtitle-boundary-playback-hitch post-C126 QA
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md`
  - `/Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.40.md`
  - `/Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `/Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`

## 결론
C125/C126(source pruning 및 retained render-window tightening) 도입 이후, 자막 경계면 탐색 및 재생 시 발생할 수 있는 마이크로 히치(Micro-hitch) 현상을 차단하고, v01.00.15 playhead/widget 계약의 안정성을 확보하기 위한 포괄적인 QA 검증 프레임워크를 설계하였습니다. 본 검토는 코드 수정 없이 오직 명세 분석 및 QA 가이드 수립으로 진행되었습니다.

---

## 1. C126 이후 False Confidence (거짓 신뢰) 위험 분석

C126에서 retained render-window를 타이트하게 조임에 따라 고배율 줌 상태에서의 평균 CPU 사용량은 크게 개선되었습니다 (p95 <= 63.2ms). 그러나 단순히 평균값이나 전체 frame_drop_count = 0 지표에만 의존할 경우, 사용자가 실제로 느끼는 경계면 히치(Micro-hitch)를 탐지하지 못하는 False Confidence 위험이 존재합니다.

### [주요 위험 요소]
- **Window Transition Churn**: 재생 헤드가 자막 경계면을 지나면서 `retainedRenderWindow`가 다음 프레임 구간으로 전환될 때, 새로운 자막 블록들이 한꺼번에 윈도우 내부로 들어오면서 static text surface 및 캐시가 순간적으로 무더기 재구축(Rebuild)될 수 있습니다. 이 경우, 전체 재생 구간의 평균 CPU는 낮게 나타나지만 경계면 순간 프레임 레이턴시가 튈 수 있습니다.
- **Magnetic Snap Calculation Overhead**: magnetic snap이 켜져 있거나 꺼져 있을 때 경계면 진입 시점마다 snap candidate를 실시간 재스캔하거나, 불필요하게 `TimelineViewportState`를 무거운 트랜잭션과 함께 invalidation 시키면 UI 메인 스레드 지연이 유발됩니다.
- **Averages Masking**: 기존 `--require-c108-boundary-transaction-evidence` 검증 조건은 경계면 주변의 CPU 평균을 기록할 뿐, 순간 스파이크(peak latency)를 필터링하기 어렵습니다.

---

## 2. 필요한 iPad Proof 필드 정의

실기기 iPad 및 시뮬레이터 텔레메트리 파이프라인에서 경계면 히치 유무를 완벽히 모니터링하기 위해 아래의 분석 필드가 `timeline_render_packet_sample` 로그에 확보되어야 합니다.

### [필수 수집 및 검증 메트릭]
1. `is_c126_retained_window_tightening_active`: C126 retained-window 타이트닝 활성화 여부
2. `c126_retained_window_frame_range_start` / `c126_retained_window_frame_range_end`: 활성화된 frame boundary 레인지
3. `c108_boundary_crossing_index`: 현재 교차 중인 자막 경계면의 index
4. `c108_boundary_cpu_p95`: 경계면 통과 트랜잭션 윈도우(약 100ms 내외)의 집중 CPU 사용률
5. `c108_boundary_tick_skip_count`: 경계면 부근에서 발생한 render-clock tick skip 횟수 (급격한 스킵 버스트 제어용)
6. `c110_boundary_visual_transaction_cell_update_count`: 전체 뷰 갱신 대신, 경계면 인접 셀만 국소 업데이트되고 있는지 증명하는 카운트 (최대 2개 수준 유지 필요)
7. `c125_prepared_source_count` / `c125_skipped_source_count`: 경계면 진출입 시 source pruning이 올바르게 텍스트 레이아웃 연산을 제외하고 있는지 추적

---

## 3. Playhead/Widget 01.00.15 계약 훼손 위험 요소

v01.00.15 버전에서 승인된 플레이헤드 및 타임라인 위젯 정렬 계약이 C126 윈도우 및 C125 텍스트 Pruning 동작 도중 깨지지 않도록 아래 조건을 강력히 보호해야 합니다.

### [정렬 및 크기 규격]
- **Time Widget Width Constraints**: `time widget applied width` >= `108.0pt`
- **Subtitle Preview Width Constraints**: `subtitle preview applied width` >= `240.0pt`
- **Playhead Alignment (Grip/Handle)**: 재생 및 드래깅 중 `playhead_grip_line_desync_px_max`와 `playhead_handle_line_desync_px_max`는 항상 `0.0px`이어야 합니다.
- **계약 훼손 시나리오**: 경계면 교차로 인해 active segment가 바뀌며 preview widget의 텍스트가 바뀔 때, SwiftUI가 텍스트 측정을 다시 시도하면서 위젯의 너비가 순간적으로 `240.0pt` 미만으로 수축하거나 플레이헤드 grip line과 handle line의 X 좌표 매칭이 어긋나는 레이아웃 데드락/히치가 발생할 수 있습니다.

---

## 4. STT 및 Full Validation 필요 여부

- **STT/Speech Validation 필요성**: **낮음 (Not Required)**
  - 본 작업은 타임라인 렌더링, 플레이헤드 위젯 배치, 경계면 마이크로 성능 최적화에 국한된 QA 패키지입니다. Progressive Whisper recognition, 오디오 VAD 엔진, 자막 번역 및 paired file 처리 로직과는 연관성이 전혀 없습니다. 따라서 STT 검증 스크립트(`run_whisper_progressive_device_proof.sh` 등)의 실행은 생략하여 빌드 시간을 보존할 수 있습니다.
- **NLE Full Validation 필요성**: **높음 (Required)**
  - C125/C126 적용 상태에서 자막의 drag resizing, selection highlight 변경, pause/scrubbing 및 120Hz 재생 전환 등 NLE 핵심 제스처와 레이아웃의 회귀 유무를 증명하기 위해 `run_nle_validation_matrix.sh` 또는 `nle_playback` 자동화 시나리오 수행은 통과되어야 합니다.

---

## 덱스 확인 포인트 (Dex Review Points)
- [ ] 경계면 진입 시 `selectedSubtitleID` 및 `editingSubtitleID`에 대한 무거운 레이아웃 인밸리데이션이 지연 처리되고 있는가?
- [ ] 재생 중에 playhead widget의 `applied-below-measured` 위반 횟수가 `0`을 완벽히 기록하는가?
- [ ] 자막 경계면을 여러 번 가로지르는 스트레스 테스트 재생 중에, `c108_boundary_cpu_p95`가 target p95 범주 이내로 통제되는가?
