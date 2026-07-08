DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: subtitle-boundary-playback-hitch next slice after 01.00.41
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.41.md`
  - `/Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md`
  - `/Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`

## 결론
v01.00.41 빌드에서 boundary-stress gate(tick/publish/CPU p95 각각 62/18/56.6ms 달성)가 성공적으로 통과됨에 따라, 단순 렌더 필터링 단계를 넘어선 다음 단계의 경계면 최적화 경로 및 회귀 방지 체크리스트를 정립하였습니다. 본 검토는 코드 수정 없이 스펙 분석과 런타임 메트릭 기반으로 작성되었습니다.

---

## 1. 다음으로 남은 Boundary Hot-Path Owner (C126/01.00.41 이후)

v01.00.41에서 `SubtitleFrameTrackLocalizedPlaybackVisualLayer`를 ID 기반 인덱스 룩업으로 전환하여 필터링 부하를 해제했습니다. 이에 따라 다음으로 식별되는 경계면 핫패스 병목은 **"플레이백 경계 투영 및 시각 트랜잭션 경로" (Playback Boundary Projection / Visual Transaction Path)** 입니다.

- **설명**: 재생헤드가 경계면을 넘을 때 발생하는 active subtitle ID 변경 트랜잭션이 상위 뷰로 전파되며 뷰 계층 구조를 invalidation시키는 과정에서 발생하는 부하입니다.
- **대응 방향**: 재생 상태에서는 자막 경계 정보 및 레이아웃 좌표 오프셋을 타임라인 프레임 틱 마다 매번 실시간으로 투영(projection)하여 다시 그리지 않고, 이미 준비된 오프셋 맵/좌표 캐시에서 즉시 룩업하도록 분리하는 작업이 필요합니다.

---

## 2. False Confidence 위험 요인 분석

01.00.41 boundary-stress gate는 정적이고 정렬된 타임라인의 선형 재생(linear playback)을 기준으로 합격을 통과시켰습니다. 실제 사용 중에 오탐을 유발할 수 있는 위험 요소는 다음과 같습니다.

- **Snapping/Scrubbing Churn**: 재생 중 사용자가 마우스나 터치로 자막 경계를 드래그하여 강제로 갱신할 때, snap candidate와 layout projection이 매 프레임 파괴되고 재생 상태 캐시가 동시 무효화되는 현상이 텔레메트리에서는 linear playback 통과로 인해 가려질 수 있습니다.
- **Overlap & Invalid Segment States**: 자막 블록끼리 시간 영역이 꼬이거나 미세하게 겹쳐 있는(overlap) 트랙 조건에서 인덱스 검색 루프가 느린 순차 탐색(fallback linear search)으로 빠져 프레임 타임이 급증하는 상황이 표준 클린 테스트 데이터셋에서는 식별되지 않습니다.
- **Orientation Swapping**: 가로 및 세로 모드 간 레이아웃 구조가 다를 때 발생할 수 있는 좌표 스케일 계산 오작동이 한쪽 레이아웃 방향에서의 통과만으로 완전히 무시되는 오탐 위험이 있습니다.

---

## 3. 필요한 iPad Proof 필드 정의

경계 투영 최적화가 올바르게 작동하는지 iPad 시뮬레이터 및 실기기 검증에서 검증하기 위한 추가적인 Proof 메트릭은 다음과 같습니다.

1. `is_c126_playback_projection_caching_active`: 실시간 투영 대신 좌표 룩업 캐시를 사용하는지 여부 (Boolean)
2. `c126_boundary_projection_cache_hit_count` / `c126_boundary_projection_cache_miss_count`: 룩업 캐시의 히트 및 미스 카운트 (재생 중 miss = 0이 합격 기준)
3. `c108_boundary_stress_tick_skip_burst_max`: 경계면 순간 스킵 발생 횟수 (v01.00.41 기준 `62` 이하 유지 검증)
4. `c108_boundary_stress_playback_position_publish_max`: 경계면 재생 위치 발행 수 (v01.00.41 기준 `18` 이하 유지 검증)
5. `playhead_grip_line_desync_px_max`: 플레이헤드 정렬 일치율 (0.0px 고정 검증)

---

## 4. Playhead/Widget 01.00.15 계약 훼손 위험

- **위험**: ID 기반 인덱스 룩업과 렌더링 Decoupling을 타이트하게 적용하는 과정에서, `time widget` (`108.0pt`) 및 `preview widget` (`240.0pt`)의 컨테이너 경계선이나 `applied-below-measured` 체크 로직이 뷰 레이어 재정렬의 영향으로 측정 수치 미달이 발생할 위험이 있습니다.
- **방어**: 경계면 순간 active subtitle 업데이트에 따른 preview 텍스트 전환 시, `subtitle preview widget`의 너비 및 플레이헤드 grip line과 handle line 정렬(`desync = 0.0px`)이 한 프레임이라도 비정상 수축하거나 벌어지는 현상이 없어야 합니다.

---

## 5. STT 및 Full Validation 필요 여부

- **STT Validation 필요성**: **낮음 (Not Required)**
  - Progressive Whisper 및 VAD 오디오 레이어는 C125/C126/01.00.41 범위와 논리적 연관성이 전혀 없습니다. 검증 시간 최소화를 위해 Speech/STT 스위트 실기기 런은 생략하는 것이 타당합니다.
- **NLE Full Validation 필요성**: **높음 (Required)**
  - `boundary-stress gate` 검증 조건이 matrix runner에 포함되었으므로, 가로/세로 전환 재생 및 NLE 줌 배율 변화 스트레스 케이스 검증을 보장하기 위해 `run_nle_validation_matrix.sh` 수행은 반드시 병행되어야 합니다.
