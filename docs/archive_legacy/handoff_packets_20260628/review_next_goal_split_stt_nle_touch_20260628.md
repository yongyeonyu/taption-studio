DEX_REVIEW_READY
역할: 서린
범위: Taption next goal split: STT/NLE/touch proof gaps
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
결론:
STT, NLE, Touch의 다음 구현 배치를 분할하고, visual drift 및 낡은 로그 오염을 방어하기 위한 검증 가이드를 수립했습니다.

findings:
1. **STT 다음 1개 Proof/Implementation Slice**
   - **슬라이스**: **동적 Model URL Resolution Seam 패치**
   - **설명**: `BetaDeviceTestRunner`가 하드코딩 경로(`openai_whisper-small`) 대신 `ContentViewModel.installedWhisperMenuModelURL`을 동적으로 받아 모델 설치를 판단하게 하는 Seam 연동.
   - **검증**: `run_stt_installed_small_prewarm_beta_plan.sh` 실행 시 3개 레코드 정체 현상이 사라지고, `stt_installed_model_available` 및 `prewarm_task_started` 등 후속 5개 어설션이 정상 통과되는지 확인.

2. **NLE SnapCandidateCache 또는 Publisher Slice 중 더 작은 실구현 후보**
   - **비교**:
     - *Publisher slice*: Combine 기반의 고빈도 스로틀링(Throttling) 및 스레드 락 연동 필요.
     - *SnapCandidateCache slice*: background pre-scan 컷 프레임 배열을 이진 탐색하기 위해 dynamic update 시점에만 메모리에 캐싱해 두는 단순 트리 구조.
   - **판정**: **SnapCandidateCache slice**가 비동기 갱신 락(Lock)이나 Combine Churn 오버헤드가 없어 훨씬 작고 안전한 다음 실구현 후보로 적합함.

3. **Touch 다음 Proof Slice**
   - **슬라이스**: **Per-Drag Summary Logging & Session Lifecycle Reset**
   - **설명**: onChanged 이동 이벤트 시의 로깅을 차단(per-move spam 제거)하고, 드래그 기동(`onStarted`) 및 종료(`onEnded`) 시점에 세션 데이터를 clear-after-write 처리하여 단 1회의 요약 훅(`input_touch_trackpad_drag_summary`)을 남기는 패치.
   - **검증**: `automation-latest.jsonl` 내에 무브 개수가 아닌 단일 드래그 이벤트 건수에 해당하는 요약 로그가 정확히 1건 찍혔는지 확인.

4. **Basic/Full/iPad Proof 필요성 및 분류**
   - **Basic Proof**: STT 동적 URL 분기 적용 직후, basic 런타임 기동 및 launch precondition이 깨지지 않았는지 빠르게 필터링하기 위해 필수.
   - **Full Proof**: `SnapCandidateCache` 첫 도입 시 기존 01.00.15 비주얼 가이드라인 계약(점선 가이드, resize/move handles)이 훼손되지 않았는지 `dense-nle-snap-on/off` 시나리오를 통해 visual screenshot 회귀 여부를 입증하기 위해 필수.
   - **iPad Proof**: Touch/Gesture 반응 지연 및 120Hz Decoupling CADENCE 성능 지표는 시뮬레이터 환경에서 가짜 pass를 뿜을 위험이 크므로, 실제 실기기 iPad Pro ProMotion 상에서 CPU p95 Peak 및 frame drop 0건을 입증하기 위해 필수.

5. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **STT**: 프리웜 태스크의 await fallback이 조용히 direct prepare의 ok로 포장되는 경우의 거짓 신뢰.
   - **NLE**: 컷 프레스캔이 실패해 empty 캐시 상태인 예외적 상황을 검사하지 않고, 이미 캐시가 차 있는 통상 상태의 성공만 보고 snap accuracy를 신뢰하는 리스크.
   - **Touch**: 드래그가 취소되거나 중단되었을 때 이전 세션의 predicted total 수치가 0으로 클리어되지 않아, 다음 드래그 시 통계 누수가 발생하는 stale-log 오염 리스크.

defer: (none)
덱스 확인 포인트:
- `SnapCandidateCache` 의 default grid snapping fallback 거동 검증을 위한 assertion test case 정의.
- 드래그 종료 시점 요약 통계의 Dynamic Clear 트리거 배치 위치 확인.
