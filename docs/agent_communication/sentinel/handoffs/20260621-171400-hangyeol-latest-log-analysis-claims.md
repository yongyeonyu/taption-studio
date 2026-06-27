DEX_REVIEW_READY
역할: 한결 (with 유진 관점)
범위: latest iPad automation log review: ios/Reports/Automation/20260621-171211-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl and latest.jsonl
결론: 최신 실기기 로그 분석에 기반한 재생/포커스 오염 정황 식별 및 3대 우선순위 패치 전략 도출 (코드 수정 없음).

### findings:

#### (1) Device Direct Collect 검증 성공
* `input.jsonl` 수집 결과 `06:57:34Z ~ 08:10:29Z` 까지의 사용 기록이 완벽히 포착되었으며, `latest.jsonl`은 `08:10:30Z`까지 정상 수집되어 디바이스 로그 획득 파이프라인의 신뢰성이 확보됨.

#### (2) `timeline_playback_toggle` 경로 오염 증거
* 두 차례의 `playback toggle`이 일반 모드가 아닌 `interaction_mode=subtitle_editing/editing_route` 경로를 실제 타고 실행됨.
* **주장**: 일반 모드(`.normal`)와 편집 모드(`.editing`) 간의 재생/일시정지 트리거 경로가 구조적으로 분리되지 않고 동일한 seam을 타고 오염되어 작동하고 있음.

#### (3) Stale Focus 잔존 증거
* 두 번째 재생 토글 시점의 플레이헤드 프레임은 `311`이었으나, `timeline_navigation_focus_frame=154`로 고정된 채 이전 포커스 흔적이 릴리즈되지 않음.
* **주장**: 재생 토글 시점에 포커스 내비게이션 상태(timeline focus frame 등)를 리셋해주는 소유권 정리 로직이 누락되어 stale focus 찌꺼기가 유지됨.
* **반박 가능성**: 비동기 뷰포트 중앙 정렬 동작의 레이턴시로 인해 잔존한 일시적 상태일 수 있으나, 재생 토글이 완전히 끝난 뒤에도 154가 유지되는 것은 명백한 리셋 누락임.

#### (4) Global Canvas Scrub 중 Retention Leak 포착
* `screen_mode=editor / imode=normal` (일반 모드 스크럽 중)임에도 불구하고 `keyboard_retention_active=true` 및 `focus_acquisition_pending=true` 상태가 좀비처럼 유지됨.
* 이 "Bad Normal Retained Run"이 총 44회 발생했으며, 마지막 긴 구간(`08:09:58-08:10:11`, 약 13초) 동안 271건의 대량 로그 찌꺼기가 생성됨.
* **주장**: 사용자가 자막 편집을 하지 않는 일반 스크럽 상태인데도 백그라운드에서 키보드 보존 장치와 포커스 취득 대기 큐가 해제되지 않고 지속해서 메모리/상태 누수(leak)를 유발하고 있음.

#### (5) Keyboard Hide UX 흔들림 원인
* `08:10:12-08:10:13` 부근 키보드 닫기 수행 시, `will_hide_preserved` (락 보존 시도)가 선입된 후 `explicit hide queued` -> `will_hide_dismiss_editing` -> `suppressed_refocus_for_explicit_hide` 순으로 전이되어 최종적으로는 닫히지만, 닫히기 직전 락 시도가 끼어들어 Churn(흔들림)이 발생함.
* **주장**: 물리 키보드 닫기 키 자체는 동작하지만, 일반 모드 스크럽 중에 누수된 `retention leak`로 인해 닫기 동작 시점에 불필요한 보존 조건이 강제 평가되면서 UX 전이가 지연 및 출렁이게 됨.

#### (6) Boundary Drag Jitter (Playhead/Focus 결합)
* boundary drag 제스처 도중 `preview_updated / release / adjusted` 로그가 폭발적으로 발생하며 세그먼트 프레임이 미세하게 요동침.
* **주장**: 제스처의 drag 연산과 비디오 플레이헤드 싱크(playhead navigation)가 서로 강하게 결합되어 있어, 드래그 피드백이 뷰포트 좌표계를 재차 흔들고 그것이 세그먼트 프레임을 재연산하는 피드백 루프(Jitter)를 생성함.

---

### 결론 및 패치 우선순위 주장

* **1순위 (최우선): 스크럽/재생 시작 시 Retention 즉각 강제 해제**
  - 일반 모드(`.normal`)로의 스크럽 또는 비디오 재생(`Play`)이 감지되면, `deactivateKeyboardRetentionImmediately()`와 포커스 취득 큐(`cancelPendingFocusRetry()`)를 즉각 호출하여 `retention leak`를 동기적으로 차단해야 함.
* **2순위 (Stale Focus 정리)**:
  - 비디오 재생 상태가 활성화되거나 플레이헤드가 유저 터치패드 외부 제어로 움직일 때 `timelineNavigationFocusFrame`을 확실히 `nil`로 클리어해 주어야 함.
* **3순위 (Boundary Drag와 Playhead 피드백 루프 격리)**:
  - 드래그 제스처 도중 플레이헤드 싱크 갱신에 의한 뷰포트 좌표 흔들림이 유발되지 않도록 업데이트 빈도를 스로틀링(Throttling)하거나, 드래그 세션 중 플레이헤드 피드백 정지 장치 마련 필요.
