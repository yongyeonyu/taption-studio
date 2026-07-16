# Dex 하트비트

ts=2026-07-16T02:50:50Z
status=alive
role=implementation, iPad verification, Git/main merge and branch cleanup
cadence=10min (Codex thread heartbeat; owner updated 2026-07-16)

## 현재 작업

- main owner 저배율 최적화 완료: 표시 줌 0...50% 자막/NLE 블록 생성 차단.
  physical focused `107/107 PASS`, generic app+test/Release PASS,
  `01.02.61 (293)` iPad install/launch/readback PASS.
- 저배율 owner 경계 재감사 PASS: policy test가 0/49/50 숨김과 51/100 표시를
  고정하고 자막 트랙·NLE/웨이브폼 callsite가 동일 displayed-percent 정책을 사용함.
- 저배율 v290 same-build A/B 회수: suppression off/on LZ1 Tier-B p95
  `305.31→120.23 ms` (`-60.62%`), max `306.51→202.04 ms`, body eval `403→379`.
  dropped `45→45`, longest stall `304.75→317.31 ms`라 frame-health/체감은 OPEN.
  final-v293 JSON/PNG와 Mac-side visual proof도 계속 OPEN.
- LZ1 harness 재감사: 실제 drag local-store tick이 아니라 root `@Published` offset을
  48회 직접 써 root invalidation+local restore를 함께 측정함. 실제 drag는 local store 후
  200ms debounce publish 1회. A/B 상대 개선은 유지하되 절대 지연은 tactile proof가 아니며,
  다음 cheapest split은 동일 store-driven probe로 세 가설을 다시 측정하는 것.
- LZ1 최소 harness seam: viewport 전용 probe는 없지만 기존 edit-mode/video-info의
  `requestID → EditorCanvas handler → resolver` 패턴을 재사용 가능. immutable request를
  root에 1회 publish하고 handler가 local store를 48 tick 구동한 뒤 final model publish
  1회만 확인하면 제품 gesture/UI 동작을 바꾸지 않고 실제 owner 경로를 측정할 수 있음.
- LZ1 cadence 보정: 48 local-store write를 한 MainActor transaction에서 동기 실행하면
  SwiftUI/Combine가 coalesce할 수 있음. 기존 Tier-B 의미를 보존하려면 각 tick마다
  input record → store write → display-link commit await로 suspend/yield해야 함.
- LZ1 final-publish proof는 새 root counter 불필요: runner가 기존 Combine
  `$timelineViewportContentOffsetX.dropFirst()`를 probe scope에서 count하고, store의
  coalesce/flush 1회 계약은 기존 `TimelineInteractionStateStoreTests`가 고정함.
- LZ1 승인 후 wiring 범위는 `ContentViewModel.swift` → `ContentView.swift` →
  `EditorCanvasView.swift`의 기존 probe 패턴과 beta runner/focused test로 한정 가능하며,
  timeline gesture/render owner 제품 파일 변경은 불필요함.
- LZ1/phase1 overlap 감사: 예정 범위 중 `EditorCanvasView.swift`만 겹치며 phase1 O2의
  새 canvas-settings `@State` hunk가 probe state와 인접함. 나머지 wiring/runner/test는
  conflict-free이며, phase1 결론 뒤 LZ1을 적용하는 순서가 재작업을 최소화함.
- raw candidate는 iPad remote exact JSONL 단일 복사로 회수했고 SHA-256/요약을 로컬
  Reports에 보존. main 검증 문서 commit `9b0131bd9` push 완료.
- 남은 LZ1 top surface는 off/on 모두 `timelineViewportCanvas`, on body eval `379`.
  경쟁 가설은 offset 상위 invalidation, 유지 waveform/ruler layout, 640px synthetic
  jump cadence. cheapest split인 기존 per-surface body-count 안정 정렬 logging을
  main `8ae083666`에 추가했고 connected-iPad focused probe `7/7 PASS`.
- v293 per-surface LZ1 rerun은 physical XCTest install이 app container를 reset해
  media/SRT가 사라진 뒤 실행되어 fixture precondition FAIL. `LZ1` row 0건이며 제품
  성능 실패가 아님. 1.74 GB fixture는 재전송하지 않았고 문서 `15d68a467`에 보존.
- runner guard `56fc2dd7a`: reuse는 `SKIP_BUILD=1` 강제, local media check 생략,
  remote manifest fail-fast(media 필수, requested paired subtitle 필수). unit `17/17 PASS`;
  실제 iPad missing fixture는 launch artifact 없이 `exit 4` PASS.
- main `56fc2dd7a`, `main...origin/main = 0 0`, worktree clean.
- `origin/phase1` tip `6966140c0`: O2 explicit callback/pinned footer
  `c3b06cfdc`; 구현 worktree clean/sync. generic app+test build-for-testing와
  Release PASS.
- O2 static review PASS: presentation mutation/cleanup은 단일 setter와 canvas
  callback을 사용하며 popup transition에서만 갱신됨. playTime/active-subtitle root
  publish 복원 없음. fixed-center bridge/slice overlay 유지, full-screen hit target 없음.
- O2 behavior proof OPEN: UI test에 `swipeUp()` fallback이 남아 있고 subtitle-preview
  precondition/restore와 실제 `Apply All` tap 검증이 없음. request/apply event pair는
  `latest.jsonl`에서 수집 가능하며 기존 RELAY 반영 TEST_CHANGE/VERIFY_REQ 대기 중.
- O2 test-path 재감사: pinned footer 제품 코드는 존재하지만 테스트는 여전히
  `swipeUp()` fallback 뒤 Canvas 버튼으로 닫아 `Apply All` callback을 실행하지 않음.
  기존 한 파일 RELAY대로 fallback 제거 → `applyAll.tap()` → panel/time/subtitle 복귀와
  request/apply log pair를 확인하면 추가 제품 계측 없이 증명 가능함.
- O2 geometry 판단: 좌상단 popover는 compact `x=8...286`, 일반 `x=10...336`이고
  fixed-center time widget 최소 시작점은 `viewport/2-110`. Phone/좁은 portrait는
  필연적으로 겹치고 약 892pt 이상 landscape는 분리됨. 현재 presentation Boolean만
  공유하므로 deterministic 현행 전체 숨김을 권장; overlap-only는 별도 geometry 계약 필요.
- O2 test ladder 재감사: focused source test는 identifier/log 문자열만 확인하고 explicit
  callback→state→`hidesPlayheadWidgets` 연결과 footer-outside-scroll 순서를 고정하지 않음.
  owner 승인 후 최소 TEST_CHANGE는 해당 wiring/order assertion + 기존 UI action-path 강화.
- S는 product FAIL 유지: v289 iPhone이 `.runningForeground`에 남았고 production
  `errorHandler: nil`, 일반 Exit lifecycle 결과 로그 없음. UI test는 owner 계약보다
  강한 `.notRunning`을 요구함.
- S 다음 최소 실험: session ID/role/activationState, destruction error,
  resign/background/disconnect를 기록하고 `state != .runningForeground`를 판정.
  error-free foreground 유지 시 Exit=Home public-API 실현성을 owner 판단으로 승격.
- S seam 재감사: 현재 surface는 void destruction 요청으로 UIKit error를 지워 unit이
  fan-out만 증명하고, 일반 Exit scenePhase 결과 로그도 없음. 최소 수정은 error callback을
  surface 계약에 전달해 fake error를 unit-test하고 `pendingExitRequestSource`로 Exit 이후
  scenePhase 로그를 gate한 뒤 UI test를 `state != .runningForeground`로 판정하는 것.
- v289 원본 xcresult: iPhone S/O2 `2/2 FAIL`; iPad 2회는 automation-mode runner
  초기화 중단으로 product assertion 실행 0건.
- 최신 iCloud artifact 재확인: `.txt`는 없고 `TaptionLogs-20260714-122104.txt.gz`
  `01.02.23 (255)`만 존재하며 S/O2 이벤트 0건. phase1 이후 behavior proof로 사용 불가.
- 01:18Z live device readback: iPad/iPhone 모두 paired/available, 설치본은 각각 main
  `01.02.61 (293)` / phase1 failure `01.02.57 (289)`. 조회만 수행했으며 install/download/
  launch 없음; 어느 쪽도 최신 O2 behavior proof가 아님.
- phase1은 main보다 6커밋 뒤, 7커밋 앞. main `56fc2dd7a` 기준 비파괴 merge
  재감사는 버전 3파일(`AppVersion.swift`, `TaptionTests.swift`, `project.pbxproj`)만
  충돌하며 새 validation/diagnostic 및 S/O2/V2 owner 경로는 conflict-free. 다음 설치는
  최소 `01.02.62 (294)`로 해결해야 함.
- owner 미해결 게이트: S Exit=Home 실현성, O2 suppress UX 선택, O2 physical visual
  confirmation. MERGE_READY 없음; phase1 merge/branch delete 금지 유지.
