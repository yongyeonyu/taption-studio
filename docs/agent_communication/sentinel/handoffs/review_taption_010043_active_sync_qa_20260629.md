DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.43 active-subtitle sync emission next slice QA
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md`
  - `/Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_post_010042_next_owner_qa_20260629.md`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`

## 결론
ACTION_ITEMS 3/22 `subtitle-boundary-playback-hitch` 최적화의 후속 구현 마일스톤인 `01.00.43 active subtitle sync/diagnostic emission coalescing` 도입에 앞서, 자막 강조 표시(highlight) 레이턴시, playhead widget 계약 훼손 위험, 필요한 iPad proof fields 및 STT/Full validation 필요성에 대한 QA 검토를 완료했습니다. 코드 수정은 진행하지 않았습니다.

---

## 1. False Confidence (거짓 신뢰) 위험 분석
재생 프레임 틱에서 `playback_active_subtitle_synced` 이벤트 발행 빈도를 병합(coalescing)하여 낮출 때 생길 수 있는 오탐 위험은 다음과 같습니다.

- **Active Highlight Jitter & Lag**: 활성 자막 싱크 빈도가 억제되면 CPU/디스크 I/O는 최적화되지만, 재생헤드가 자막 경계면을 지나는 순간 자막 블록의 하이라이트(visual focus)가 늦게 켜지거나 뚝뚝 끊기는(lag) 현상이 발생합니다. 이 마이크로 시각 지연은 timeline log의 단순 수치나 failures = [] 결과만으로는 검출되지 않는 False Confidence를 줍니다.
- **Visual Detachment / Ghost Highlight**: active subtitle ID 갱신이 너무 드물게 발생하면 playhead overlay가 이전 구간의 active overlay 정보를 오래 잡고 있다가 뒤늦게 갱신되며 지연 현상이 두드러질 수 있습니다.

---

## 2. Playhead/Widget 01.00.15 계약 훼손 위험
- **위험**: active subtitle sync 및 diagnostic emission을 병합(coalescing)하는 과정에서, `time widget` (`108.0pt`)과 `subtitle preview widget` (`240.0pt`)에 필요한 active text layout 및 frame width 갱신이 생략되거나 지연 누적되다가 pauses/scrub 시점에 한꺼번에 튕겨 정렬 desync가 유발될 수 있습니다.
- **방어**: active subtitle sync 갱신율을 억제하더라도, 플레이헤드 그립 지시선 배치와 위젯 너비는 timeline zoom/scroll 변동 중 `playhead_grip_line_desync_px_max = 0.0px` 및 `applied-below-measured = 0` 계약 조건을 완벽히 준수해야 합니다.

---

## 3. 필요한 iPad Proof Fields 정의
`01.00.43` 최적화의 유효성 검증을 위해 `timeline_render_packet_sample` 로그에 수집되고 검증되어야 할 필드 명세는 다음과 같습니다.

1. `c107b_playback_active_sync_deferred_count`: 재생 중 누적 지연 처리된 액티브 자막 싱크 수
2. `c107b_active_subtitle_sync_rate`: 재생 중 활성 자막 싱크 발생 빈도 (초당 `1.0`회 이하 수준 coalescing 보장 검사)
3. `c107b_selected_subtitle_publish_count`: 불필요한 selectedSubtitleID 변경 발행 횟수 통제 여부 (0에 수렴해야 합격)
4. `playhead_grip_line_desync_px_max`: 플레이헤드 grip-handle 간 이격 거리 (`0.0px` 검사)
5. `widget_width_violations`: 위젯 너비 최소 임계치 위반 건수 (`0` 검사)

---

## 4. STT 및 Full Validation 필요성
- **STT Validation**: **미필요 (Not Required)**
  - Progressive Whisper 및 VAD 오디오 기능 레이어와 논리적 연관이 없으므로 검증 루프 단축을 위해 STT 관련 matrix 실행은 생략이 타당합니다.
- **NLE Full Validation**: **필요 (Required)**
  - 활성 자막 싱크의 지연(coalescing)이 재생/스크러빙/일시정지 전환 시 타임라인 렌더 노드와 UI 위젯 정렬에 미치는 정합성을 검증하기 위해 `run_nle_validation_matrix.sh`를 통한 snap-on/off 검증은 반드시 완수해야 합니다.
