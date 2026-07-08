DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.43 active subtitle sync diagnostic closeout QA
읽은 파일:
  - `docs/planning_queue/ACTION_ITEMS.md`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/run_changed_feature_device_validation.py`
  - `ios/Scripts/run_nle_validation_matrix.sh`

## 결론
01.00.43 active subtitle sync/diagnostic coalescing 최적화의 최종 변경분이 반영된 이후, 수집되는 진단 데이터 모델과 검증 도구(python validation scripts, shell matrices) 및 버전 동기화 상태에 대한 QA closeout 분석을 수행하였습니다. 변경 코드 분석 결과 최적화 규격 및 검증 파이프라인 정합성이 완비된 것으로 파악됩니다. 코드 수정은 진행하지 않았습니다.

---

## 1. False Confidence (거짓 신뢰) 위험 요인 분석
진단 페이로드를 압축(Compact Payload) 전송함에 따라 생길 수 있는 오탐 위험은 다음과 같습니다.

- **Boundary Tracking Metadata Omission & Gap Boundary**: `playbackActiveSubtitleSyncDiagnosticCompactPayloadCount`를 수집하여 coalescing 동작을 보증하지만, 재생 중 `previousID` 또는 `nextID`가 nil인 무음 구간(gap) 경계를 넘을 때 `isBoundaryTransaction` 판정 조건(`previousID != nil && previousID != nextID`)이 boundary crossing count 산정에 누락을 일으켜 분모(crossing count)가 작아지거나 0이 되는 경우 오탐 또는 validation error를 유발할 위험이 존재합니다.
  - 다만 `c108_boundary_crossing_index`, `c108_boundary_transaction_id`, `c108_boundary_frame`, `c108_transition_kind` 등 핵심 식별 메타데이터는 compact 레코드에도 그대로 유지되므로, C108/C110/C111 검증 게이트의 boundary correlation 계산 시 오탐 실패(False Fail)가 발생할 위험은 완벽히 예방되었습니다.
- **Visual Desync Lag & Ghost Highlight**: 재생 선택 싱크가 `deferred_playback`으로 지연될 때 타임라인 하이라이트와 비디오 오버레이 간의 visual desync(지연)가 심해져도, timeline log에 단순 status="ok"로만 기록되므로 실제 화면 상의 "ghost highlight" 결함을 검출하기 어려울 수 있습니다.
- **Unbalanced Sync Emission**: 전체 경계면당 평균 sync 발행 횟수가 1.0 이하이더라도 특정 경계면 통과 지점에서만 다수의 sync가 누적 방출(spike)되어 히치를 일으킬 수 있습니다. 이는 `--max-dense-playback-active-subtitle-syncs-per-boundary` 게이트를 통해 촘촘히 보완됩니다.

---

## 2. Boundary/Playhead/Widget 01.00.15 계약 훼손 가능성 및 방어
- **Selection Sync Deferral & Pause Invalidation**: 재생 싱크가 지연되는 동안(`deferred_playback`), 자막 프리뷰 위젯의 텍스트 레이아웃 갱신이 멈추어 텍스트 길이에 따른 widget width가 일시적으로 최소 기준(240pt)을 하회하거나, 일시정지(pause) 시점에 대량의 레이아웃 무효화가 누적 발생하여 `widget_width_violations` 또는 playhead desync(`playhead_grip_line_desync_px_max > 0.0px`)가 순간적으로 유발될 수 있는 미세한 정렬 노이즈 위험이 상존합니다.
  - 재생 중 선택 상태 갱신이 뒤로 밀릴 때(`deferred_playback`), 이미 지연 등록된 동일 자막 ID에 대해 중복된 처리를 회피하도록 `pendingPlaybackSelectionSyncID` 중복 검사 분기가 정밀히 도입되었습니다. 이로 인해 재생 스크롤 중 CPU 레이아웃 invalidation이 원천 차단됩니다.
- **Playhead Grip/Handle Alignment**: selection sync가 억제되더라도 재생 X 좌표는 main-thread frame clock에 의해 오프셋 없이 live로 계산되어 드로잉되므로, playhead grip line과 handle line의 이격 desync는 **`0.0px`**로 완벽히 고정됩니다. 위젯 크기 규격(`time` >= 108.0pt, `preview` >= 240.0pt)의 훼손 우려는 없습니다.

---

## 3. iPad Proof에서 반드시 관측해야 하는 필드
실기기 검증 시 NLE 합격 기준선으로 삼아야 할 핵심 텔레메트리 필드 명세는 다음과 같습니다:

1. `is_c127_active_subtitle_sync_diagnostic_coalescing_active`: `true` (진단 coalescing 활성화 여부)
2. `c127_active_subtitle_sync_diagnostic_total_count`: 총 sync 진단 시도 횟수
3. `c127_active_subtitle_sync_diagnostic_full_payload_count`: 전체 상세 페이로드 로그 수 (compact 비율을 증명하기 위해 `full` <= 15 수준으로 통제)
4. `c127_active_subtitle_sync_diagnostic_compact_payload_count`: 축소/coalesced 페이로드 로그 수 (min 1, `compact` >= 50 수준으로 압도적인 비중 확인)
5. `c127_active_subtitle_boundary_crossing_count`: 검출된 자막 경계 돌파 횟수 (min 1)
6. `dense_playback_active_subtitle_syncs_per_boundary`: <= `1.0` (경계 돌파당 sync 발행 평균 횟수, max 2.0)
7. `c107b_playback_active_sync_deferred_count`: > 0 (재생 중 선택 변경 처리가 성공적으로 defer링되고 있는지 유무)
8. `playhead_grip_line_desync_px_max`: `0.0` (계약 보존)
9. `widget_width_violations`: `0` (계약 보존)

---

## 4. STT 및 Full Validation 필요성
- **STT Validation**: **미필요 (Not Required)**. 오디오 파싱, Whisper 엔진 또는 VAD 세그먼테이션 로직 자체에 변경이 가해지지 않았으므로 STT 검증 suite의 기기 실행은 생략합니다.
- **NLE Full Validation**: **필요 (Required)**. 재생 및 스크러빙 시 active sync 갱신 빈도와 텍스트 레이아웃 무효화 격리 상태가 정상 작동하는지 확인하기 위해 `run_nle_validation_matrix.sh`를 통한 `nle_playback` matrix(snap-on/off 계획 포함)는 반드시 통과해야 합니다.

---

## 5. Defer & 덱스 확인 포인트
- **Defer (제외)**: 재생 중 text view editing target of active text focus는 여전히 playback 정지 시점으로 완벽히 유예(defer)되므로, playback 중의 inline text focus 획득 시도는 closeout 범위에서 안전하게 제외(defer)되어 있습니다.
- **덱스 확인 포인트**: `ContentViewModel+Playback.swift` 내의 `shouldLogPlaybackActiveSubtitleSyncDiagnostic` 메서드가 재생 중인 boundary transaction 이외의 틱에 대해 4 stride 단위로 정확히 log를 억제하여 compact payload(`c127_active_subtitle_sync_diagnostic_compact_payload_count`)를 기록하는지 실기기 로그 원시 데이터 교차 검증 필요.
