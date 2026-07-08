# [Owner Directive → Dex] LumaFusion식 중앙 고정 플레이헤드 UX 전환 지시

- issued: 2026-07-07T15:15Z
- from: 대표님 (via Claude Code 매니저 채팅)
- to: 덱스 (Codex, 최종 구현/검증 owner)
- priority: high — 전체 타임라인 편집 UX 방향 전환
- supersedes: 기존 page-jump 팔로우 owner 승인 (이 지시로 대체)

## 목표 UX (대표님 확정)

플레이헤드는 **뷰포트 수평 중앙에 절대 고정**되고 절대 흔들리지 않는다.
편집·재생·탐색 전부 타임라인 콘텐츠(웨이브폼/자막 세그먼트/룰러)가 좌우로
움직이는 LumaFusion 모델로 전환한다.

대표님이 확정한 4가지 설계 결정:

1. **적용 범위 = 전부 통일 (LumaFusion 완전 동일)**
   - 재생: 콘텐츠가 흐르고 플레이헤드 고정.
   - 팬/스크럽: 손가락 팬 = 콘텐츠 이동 = 시간 이동 (팬=스크럽).
   - 자막 선택 점프, 경계 드래그 중에도 플레이헤드는 중앙 고정.
2. **가장자리 = 빈 여백 허용 (LumaFusion 방식)**
   - 0초/끝 지점에서도 플레이헤드 중앙 유지. 타임라인 앞뒤 반 화면 빈 배경 표시.
3. **fit-to-view = 중앙 고정 강제**
   - 최소 줌에서도 콘텐츠 스크롤 방식으로 통일. fit 특수 상태(offset=0 고정) 제거.
4. **롤아웃 = flag 검증 후 기본 on + 구 모드 제거**
   - 실기기 proof 통과 시 fixed-center를 기본값으로. 연속 센터링/page-jump
     팔로우 코드는 정리(제거). 되돌릴 일 없다는 확정.

## 현재 코드 상태 (매니저 사전 조사, 2026-07-07 main 기준)

이미 dark-flag 스캐폴드가 존재한다. 제로 시작이 아니라 **flag 완성 + 기본 전환** 작업이다.

- `ios/Taption/UX/Release/FixedCenterPlayheadScrollPolicy.swift`
  - env `AISS_FIXED_CENTER_PLAYHEAD` (기본 off), 순수 기하:
    `playheadX = viewportWidth/2`, `contentOffsetX(time)`, `timeUnderPlayhead`,
    `scrubTimeDelta` 등.
  - 테스트: `ios/TaptionTests/UX/FixedCenterPlayheadScrollPolicyTests.swift`
- 연결 지점 존재: `TimelineViewportCanvas.swift` (`syncPlaybackCenterIfNeeded`
  L1275, `persistPlaybackCenterForCurrentFrame` L1305), `TimelineTrackHostView.swift`,
  `TimelineSnapshot.swift`, `TimelineRenderClock.swift`
- 현행 기본 동작: `TimelineViewportState.followPlayheadCentered`(연속 센터링) +
  `TimelinePlaybackFollowPolicy.usesPageJumpFollow`(page-jump) 혼재. 이 두 경로가
  롤아웃 4번에 따라 제거 대상이다.
- KPD 렌더 오버홀 레인(retained surfaces)과 같은 파일 표면을 공유하므로 lane 충돌
  확인 필수.

## 선행 지시와의 관계 (중요)

`20260707T145000Z-owner-playhead-drag-first-response-delay-directive.md`
(single-finger playhead drag 첫 반응 p50 677ms)와 같은 owner 표면이다.

- fixed-center 모델에서는 "플레이헤드를 드래그"하는 제스처 자체가 "콘텐츠를
  드래그"로 의미가 바뀌므로, 두 작업을 따로 고치면 이중 작업이 된다.
- 권장 순서: 이 UX 전환을 상위 작업으로 두고, 첫 반응 latency 목표
  (**터치다운→첫 시각 반응 p50 <100ms**)를 새 모델의 acceptance 기준으로 흡수.
- latency 지시를 별도 선행 수정할지, 이 전환에 흡수할지는 덱스가 계획 단계에서
  판단해 계획에 명시할 것.

## 실행 규율 (AI 바이브코딩 가이드라인 준수)

1. **계획 우선**: 코드 작성 전 구현 계획(단계·변경 파일·플래그 전환 시점·제거
   대상)을 `docs/planning_queue/ACTION_ITEMS.md`에 live item으로 등록하고
   대표님 확인을 받는다. 대상 파일 다수가 "건드리지 말아야 할 영역"
   (TimelineViewportCanvas/TimelineViewportState/TimelineTrackpadGesturePolicy 등)
   이므로 이 확인은 생략 불가.
2. **소단위 분할**: 최소 (a) flag-on 경로 기능 완성(팬=스크럽, 여백, fit 제거)
   (b) 실기기 proof (c) 기본 on 전환 (d) 구 팔로우 경로 제거 — 4단계 이상의
   커밋 단위로 나눈다.
3. **검증 게이트 (cheapest-first)**:
   - focused unit: FixedCenterPlayheadScrollPolicyTests + TimelineViewportState 계약
   - build: generic iOS
   - 실기기 proof: 연결 iPad에서 `input.jsonl` drag_summary 필드로
     first_preview p50 <100ms, 재생 중 플레이헤드 화면 x 좌표 desync 0px,
     0초/끝 여백 동작, fit 상태 스크롤 동작.
   - 기존 playhead/widget desync proof 계약(handle-line desync 0.0px 등)은
     새 모델 기준으로 갱신.
4. **UI 문구/도움말**: 동작이 바뀌므로 Help 문구 영향 확인, 필요 시 같은 배치
   에서 갱신 (앱 문구는 영어).
5. 완료 시 결론 우선 closeout + 이 파일에 판정 기록.

## 진행 상태 (2026-07-07T15:40Z 갱신 — Stage 1 완료)

- **owner 재지시**: 대표님이 이 구현을 매니저(Claude Code 채팅)에게 직접 수행하도록 변경했다. 덱스는 이 문서를 구현 지시가 아니라 **컨텍스트 공유 + 충돌 회피 공지**로 읽을 것.
- Stage 1 완료 (매니저 워크트리 dirty, 커밋 대기):
  - `FixedCenterPlayheadScrollPolicy.defaultIsEnabled` false→true (env `AISS_FIXED_CENTER_PLAYHEAD=0` kill-switch 유지)
  - legacy 뷰포트 계약 테스트 9건에 `usesFixedCenterPlayhead: false` 명시 (TimelineViewportLayoutTests / PlayheadVisualStateTests / SubtitleSegmentRenderWindowTests)
  - 신규 기본 계약 테스트 5건 추가 (기본 중앙 고정, t=0/end 여백, fit 중앙 고정)
  - TimelineRenderSpineTests 3건을 fixed-center 계약으로 갱신 (paused-tick 중앙 파생 offset, 플레이헤드 상시 가시/중앙 고정, non-finite offset에도 기하 안전)
- 검증 증거:
  - focused suites green: FixedCenter/ViewportLayout/DragSkimming/RulerCache/ZoomState/PlayheadVisual/RenderWindow 132 tests + Settings/Monetization/Spine 57 tests
  - 전체 TaptionTests A/B: flag-ON 554 fail vs 진짜 legacy 기저 558 fail — **결정적 회귀 3건(spine, 수정 완료) 외 순수 회귀 0건**. 대량 실패(~550)는 iPhone 17 Pro 시뮬 destination + 동시 세션 dirty 워크트리에서 flag와 무관하게 재현되는 사전 파손/크래시 캐스케이드 (예: ContentViewModelTests+Monetization.swift:258 배열 인덱스 크래시가 스위트 전체를 동반 실패시킴)
  - generic simulator build 성공 (`ios/Reports/Logs/build-simulator.log`)
- 남은 게이트: 연결 iPad 실기기 시각/조작 proof (owner 확인 대기), 이후 Stage 2 legacy follow 경로 제거(연속 센터링/page-jump/viewport pan)
- **덱스 충돌 주의**: 다음 파일들이 매니저 dirty이므로 `git add -A`/일괄 커밋 금지 — `ios/Taption/UX/Release/FixedCenterPlayheadScrollPolicy.swift`, `ios/TaptionTests/UX/FixedCenterPlayheadScrollPolicyTests.swift`, `ios/TaptionTests/UX/TimelineViewportLayoutTests.swift`, `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`, `ios/TaptionTests/UI/SubtitleSegmentRenderWindowTests.swift`, `ios/TaptionTests/UX/TimelineRenderSpineTests.swift`

## 금지 사항

- 대표님 재확인 없이 기본 on 전환 커밋 금지 (계획 승인과 별개).
- KPD retained-surface 레인과 충돌하는 파일을 동시 수정하지 말 것 — lane 정리
  먼저.
- UI/UX 재량 추가 변경 금지: 이 문서에 적힌 4개 결정 외의 UX 변화는 넣지 않는다.
