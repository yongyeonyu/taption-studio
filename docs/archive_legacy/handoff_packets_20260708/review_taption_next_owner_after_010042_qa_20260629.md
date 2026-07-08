DEX_REVIEW_READY
역할: 한결 (Architect / Rollback & State Specialist)
범위: post-01.00.42 ACTION_ITEMS next owner review
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.42.md`
  - `/Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md`
  - `/Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_projection_reuse_gate_qa_20260629.md`

## 결론
v01.00.42 projection-reuse validation gate 안착 이후, `subtitle-boundary-playback-hitch` 완결을 위해 다음으로 진행할 가장 효율적인 최소 기능 소유권 슬라이스(owner slice)와 검증 통제 정책을 정립하였습니다. 본 검토는 코드 수정 없이 스펙 분석과 성능 위험 분석으로 수행되었습니다.

---

## 1. 01.00.42 이후 다음 Bounded Owner Slice 선정
01.00.42에서 자막 투영 재사용(projection reuse >= 100)을 검증 게이트로 강제함에 따라 경계면의 레이아웃 오버헤드는 거의 소멸되었습니다. 다음으로 해결해야 할 가장 작고 실질적인 병목 지점은 **"플레이백 경계면 활성 자막 동기화(diagnostic active subtitle sync) 누적 방출 병목 해제 및 선택/편집 상태 업데이트 지연(deferral)"** 입니다.

- **설명**: 재생 중에 발생하는 `playback_active_subtitle_synced` 관련 비필수 진단 배출(diagnostic emission)과 `selectedSubtitleID` / `editingSubtitleID`에 대한 무거운 포커스 계트랙 인밸리데이션(focus invalidation)을 재생 스틱 핫패스에서 격리해야 합니다.
- **구체적 행동**:
  1. 재생 도중에는 active subtitle highlight만 가볍게 동기화하고, 무거운 선택 자막(`selectedSubtitleID`) 및 편집 대상(`editingSubtitleID`) 인프라의 Rebuild 처리는 Pause, Scrub, 또는 명시적 사용자 탭 제스처 시점으로 지연(Defer) 처리합니다.
  2. 경계면 통과 시점에 불필요한 비필수 진단 로그 발행(Diagnostic Emission) 빈도를 최소화하여 디스크 I/O 레이턴시를 사전에 억제합니다.

---

## 2. 필요한 Proof Gate 및 텔레메트리 요구사항
다음 슬라이스 구현 후 성능 향상을 입증하고 Regression을 방어하기 위해 수립해야 할 검증 인수 규격은 다음과 같습니다:

1. **`--max-playback-active-subtitle-sync-rate`**:
   - 재생 중 활성 자막 싱크 발행 빈도 상한을 제약합니다. (목표치: 초당 `1.0`회 이하 수준으로 coalescing)
2. **`--require-boundary-stress-gate` 유지**:
   - v01.00.41에 탑재된 tick-skip burst, publish burst, CPU p95에 대한 boundary-stress threshold를 동일하게 통과해야 합니다.
3. **`c108_boundary_projection_cache_hit_count` 모니터링**:
   - 경계면 진입 시 투영 캐시 히트율이 100%에 수렴하는지 증명합니다.

---

## 3. UI/01.00.15 Playhead-Widget 계약 훼손 위험성
- **위험**: 재생 중 active subtitle 동기화나 focus 갱신을 지연(defer)시킬 때, 플레이헤드 위젯의 visual placement나 time widget 텍스트가 경계면 부근에서 일시적으로 멈추거나 튕기는(jitter) 부작용이 발생할 수 있습니다.
- **방어 설계**: 플레이헤드 그립과 지시선의 동시 렌더링은 자막 포커스 상태 룩업과 완벽히 비동기 분리(decoupled)되어야 합니다. active subtitle sync가 지연되더라도 playhead grip/handle line desync는 재생 및 스크럽 전 구간에서 **`0.0px`**을 유지하고, `time widget` (`108.0pt`) 및 `preview widget` (`240.0pt`) 너비가 깨지지 않고 고정 고정되어야 합니다.

---

## 4. STT 및 Full Validation 필요성
- **STT**: 본 최적화 범위는 타임라인 렌더 및 포커스 지연 정책에 국한되므로, Whisper/Speech 관련 progressive recognition 로직은 배제(Not Required)됩니다.
- **Full Validation**: NLE 최적화와 playhead alignment의 결함 유무를 완벽히 가려내기 위해 `run_nle_validation_matrix.sh`를 통한 snap-on 및 snap-off 런타임 proof(nle_playback plan)는 필수로 통과되어야 합니다.
