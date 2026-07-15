# Dex 하트비트

ts=2026-07-15T21:57:49Z
status=alive
role=implementation, iPad verification, Git/main merge and branch cleanup
cadence=10min (Codex thread heartbeat; owner updated 2026-07-16)

## 현재 작업

- main owner 저배율 최적화 완료: 표시 줌 0...50% 자막/NLE 블록 생성 차단,
  physical focused `107/107 PASS`, generic app+test/Release PASS,
  `01.02.61 (293)` iPad install/launch/readback PASS.
- main commit `73b0fb48b` push 완료. `main...origin/main = 0 0`, worktree clean.
- `origin/phase1` 새 tip `6966140c0` 확인: O2 명시 callback/pinned footer 수정
  `c3b06cfdc` + 다음 실기기 버전 `01.02.58 (290)` 범프.
- O2 read-only review: presentation mutation은 단일 setter로 수렴하고 canvas
  owner callback 및 widget restore UI seam이 추가됐으며 diff check PASS. 메뉴의
  apply/dismiss 쓰기도 Binding→setter를 통과하고 initializer는 1곳뿐이라 별도
  callback 우회는 발견되지 않음.
- O2 tip `6966140c0` 격리 worktree generic iOS app+test build-for-testing PASS.
  generic Release도 PASS. phase ref/source 수정 없음; UI behavior/iPad proof는
  아직 OPEN.
- O2 cleanup-path audit: Binding open/close, view disappear, video unload,
  source change, adjust-mode 전환이 모두 `setCanvasControlsPresented`를 통과하고
  canvas callback 우회 대입은 없음. 정적 PASS이며 실제 hide/restore proof는 OPEN.
- O2 invalidation-frequency audit: callback은 setter의 실제 Bool 전환에서만 canvas
  `@State`를 갱신하고 playTime publisher/active-subtitle bus와 연결되지 않음. 재생
  tick별 root publish를 복원하지 않고 popup transition 범위로만 invalidation됨.
- O2 popup-order audit: open 시 기존 `onPrepareNonTextPopupPresentation`과 pending
  adjustment 정리를 먼저 수행한 뒤 setter/canvas callback을 발행함. main read-only
  timeline dismiss-loop fix는 별도 owner 파일이라 정적 결합 회귀 없음.
- O2 fixed-center compatibility audit: suppress gate는 bridge X와 interactive slice
  overlay를 유지하고 localized time/frame + subtitle-preview view만 생략함. 중앙축
  계산·root invalidation 계약은 건드리지 않지만 suppress UX 결정/기기 proof는 OPEN.
- O2 remaining hit-test audit: slice overlay의 line/red/green bean은 hit testing off이고
  입력은 중앙의 bounded handle rectangle만 사용해 full-screen 투명 가림은 없음.
  단 실제 popover 교차 가능성 때문에 `Apply All` initial-hittable 기기 gate는 유지.
- O2 UI test review: `Apply All` 비-hittable 시 `swipeUp()`하는 fallback이 pinned
  footer 회귀를 가릴 수 있음. initial hittable을 직접 요구하고 widget disappear는
  bounded wait로 판정하도록 phase1 테스트 보강 릴레이 필요.
- O2 Apply-All path gap: test는 `isHittable`만 확인하고 Canvas button으로 닫아
  실제 `applyAll()`의 Binding dismiss, apply callback, widget restore를 실행하지 않음.
  새 RELAY로 tap→panel dismiss→restore 및 apply log 증거 보강 요청.
- O2 Apply-All evidence seam: request/apply 두 event 모두 `AutomationLogger.shared`의
  `latest.jsonl`로 수렴하며 기존 device collector로 수집 가능. UI tap/dismiss/restore
  assertion과 log pair를 결합해 action callback까지 구분 가능.
- O2 subtitle-preview coverage gap: 현재 test는 time/frame의 open 전 존재와 dismiss
  후 복귀만 검증하고 preview는 open 중 부재만 확인함. preview precondition/restore가
  없어 원래 없던 fixture도 통과하므로 해당 위젯 behavior proof는 아직 OPEN.
- relay incorporation check: phase1 tip은 `6966140c0` 그대로이며 O2 `swipeUp()`
  fallback/preview 단독 부재 assertion과 S `.notRunning` predicate가 모두 잔존함.
  기존 RELAY 미반영 상태라 중복 outbox 없이 갱신된 TEST_CHANGE/VERIFY_REQ 대기.
- phase worktree audit: 구현 tree `/taption-phase1`은 clean/sync `6966140c0`으로
  미푸시 변경 없음. v289 validation tree는 clean이지만 `40972d561`로 2커밋 뒤라
  최신 O2 explicit-callback behavior proof로 재사용 불가.
- device availability readback: iPad/iPhone 모두 `available (paired)`. iPad 설치본은
  main `01.02.61 (293)`이며 phase1 수정본이 아니므로 S/O2 proof 증가는 없음;
  다음 phase1 설치는 최소 `01.02.62 (294)` 필요.
- iPhone installed-version readback: `01.02.57 (289)`로 S/O2 실패 재현본이며
  O2 explicit callback `c3b06cfdc` 미포함. 현재 iPhone 상태를 최신 O2 proof로
  재사용할 수 없고 v294+ 별도 설치/검증 필요.
- S owner는 기존 scene-session destruction 구현 그대로라 v289 실제
  `runningForeground` 이탈 실패가 해소되지 않음. S 재검증 근거 없음.
- S 3가설 read-only audit: 호출 누락은 caller/diagnostic test로 기각;
  destruction 요청 거절이 nil errorHandler로 소실되거나, 요청 성공 후 마지막
  foreground scene이 닫히지 않는 lifecycle 한계가 남음. iOS 26.5 SDK header는
  session close/disconnect "request"만 계약하고 Home 전환은 보장하지 않음.
- S UI test 계약 불일치 발견: `testHomeExitButtonTerminatesApp`은 `.notRunning`을
  요구하지만 owner 계약은 Home/foreground 이탈. background/suspended 성공도
  거짓 FAIL이 될 수 있어 `state != .runningForeground`로 판정해야 함. 단 v289는
  실제 `.runningForeground` 유지였으므로 기존 제품 FAIL 판정은 변하지 않음.
- S scene 구성 audit: Info.plist는 multiple scenes=true, 앱은 단일 `WindowGroup`이고
  명시적 `openWindow`/activation 호출은 없음. 시스템 다중 창은 가능하지만 fake
  surface unit은 session activation state/role과 마지막 foreground lifecycle을
  모델링하지 않아 fan-out 증거 이상으로 확장할 수 없음.
- `owner_action_items.md` 직접 확인: S Exit=Home 실현성 결정, O2 suppress 정책
  선택, O2 실기기 육안 확인이 모두 미해결이며 4중 게이트상 MERGE_READY 불가.
- S cheapest-seam 재확인: production의 `requestSceneSessionDestruction`은
  `errorHandler: nil`, unit surface는 요청 수만 검증하고 UI test는 `.notRunning`만
  허용함. 다음 기기 실험은 session ID/role/activationState와 destruction 오류를
  함께 기록하고 `runningForeground` 이탈 여부를 별도로 판정해야 원인을 구분 가능.
- S lifecycle-log audit: 일반 Exit는 `exit_request_routed`/`home_exit_requested`만
  기록하며 scenePhase 로그는 continued-analysis 활성 시에만 남음. 다음 최소 실험은
  destruction error와 일반 resign/background/disconnect 결과를 함께 새로 계측해야 함.
- v289 원본 xcresult 재감사: iPhone S/O2는 제품 assertion `2/2 FAIL`
  (`state == notRunning` 5초 timeout, `Apply All` widget-covered). iPad 2회는 모두
  automation-mode runner 초기화 timeout으로 실제 제품 assertion 실행 0건.
- 가장 싼 다음 실험은 errorHandler + scene/session/lifecycle 결과 계측 후 단일
  iPhone Exit 재실행. 오류 없이 foreground 유지면 대표님 계약 결정으로 승격.
- phase1은 최신 main보다 2커밋 뒤(`origin/main...origin/phase1 = 2/7`). KPD의
  새 수정본 자체검증/VERIFY_REQ 후 최신 main rebase와 focused/device 재검증 필요.
- 비파괴 `merge-tree` 결과 O2/S/V2 owner 파일 충돌은 없고 버전 3파일
  (`AppVersion.swift`, `TaptionTests.swift`, `project.pbxproj`)만 충돌. main의
  설치본이 이미 `01.02.61 (293)`이므로 phase1의 v290 범프는 폐기하고 다음
  재설치 후보를 최소 `01.02.62 (294)`로 해결해야 함.
- MERGE_READY 없음. phase1 main merge/branch delete 금지 유지.
