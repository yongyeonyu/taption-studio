# [Owner Directive → Dex] fixed-center playhead 기본 전환 — 테스트 계약 갱신 리뷰 & 커밋 요청

- issued: 2026-07-07T15:45Z
- from: 대표님 (via Claude Code 매니저 채팅)
- to: 덱스 (Codex, 최종 구현/검증/커밋 owner)
- priority: high
- 연관: `20260707T151500Z-owner-fixed-center-playhead-ux-overhaul-directive.md` (상위 UX 전환 지시)

## 요약

매니저 채팅에서 대표님 지시로 LumaFusion식 중앙 고정 플레이헤드를 기본 동작으로
전환했다. 핵심 변경(`FixedCenterPlayheadScrollPolicy.defaultIsEnabled` false→true)은
이미 `4b6cf6d9c Enable fixed-center playhead by default`로 커밋됨. 그 커밋에 함께
들어가야 할 **테스트 계약 갱신 5개 파일이 아직 uncommitted**다. 검토 후 각각
채택/수정채택/보류/폐기 판정하고, 채택분을 후속 단일 커밋으로 묶어라.

## 커밋 대상 (이것만, `git diff --stat` 5 files / +105 / -14)

- `ios/TaptionTests/UX/FixedCenterPlayheadScrollPolicyTests.swift` (+60)
  - 기본 계약 신규 테스트 5건: 기본 중앙 고정(수동 오프셋 무시) / t=0 좌측 반화면
    여백 / 끝 우측 여백 / fit 줌에서도 중앙 고정 (대표님 4개 결정 그대로)
  - 기존 `darkFlagDefaultsOff` → `fixedCenterIsProductDefault`로 갱신
- `ios/TaptionTests/UX/TimelineViewportLayoutTests.swift` (+22/-…)
  - legacy 뷰포트 계약 테스트 6건에 `usesFixedCenterPlayhead: false` 명시
    (kill-switch 경로 전용 주석)
- `ios/TaptionTests/UX/PlayheadVisualStateTests.swift` (+9)
  - 동일 — legacy badge 배치 2건
- `ios/TaptionTests/UI/SubtitleSegmentRenderWindowTests.swift` (+9)
  - 동일 — legacy 렌더 윈도 2건
- `ios/TaptionTests/UX/TimelineRenderSpineTests.swift` (+19)
  - spine 3건을 fixed-center 계약으로 갱신: paused-tick 중앙 파생 offset=20,
    플레이헤드 상시 중앙·상시 가시, non-finite offset에도 기하 안전

## 손대지 말 것

- 스테이징된 `docs/agent_communication/sentinel/handoffs/20260707T153433Z-kpd-vm-decomp-...`
  는 다른 세션 산출물 → 이 커밋에 포함 금지.
- 이 지시 문서 및 `...20260707T151500Z-owner-fixed-center...` 진행 로그의 커밋
  여부는 재량.
- product source(`ios/Taption/...`)는 이번 범위에 없음. 커밋 대상은 테스트 5개뿐.

## 이미 확보한 검증 증거 (재실행 불필요, 검토용)

- focused 10 suite 189 tests green (layout/scrub/ruler/zoom/render-window/spine/
  settings/monetization)
- 전체 TaptionTests A/B: flag-ON 554 fail vs 진짜 legacy 기저(default=false)
  558 fail → **순수 회귀 0건**. 대량 실패 ~550건은 flag 무관 사전 파손 캐스케이드
  (예: `ContentViewModelTests+Monetization.swift:258` 배열 인덱스 크래시가 무관
  스위트를 동반 실패시킴; iPhone 17 Pro 시뮬 destination + 동시 세션 dirty 환경).
  fixed-center 관련 결정적 회귀는 spine 3건뿐이었고 위 파일에서 계약 갱신으로 해소.
- generic simulator build 성공 (`ios/Reports/Logs/build-simulator.log`)

## 요청 (실행)

1. 위 5개 파일 diff 검토 → 채택/수정채택/보류/폐기 판정.
2. 커밋 전 `git diff --stat`으로 대상 범위가 위 5개로 한정되는지 확인.
3. 채택분을 `4b6cf6d9c` 후속 단일 커밋으로 묶어라.
4. 판정 결과를 이 파일에 기록.

## 남은 게이트 (이번 커밋 범위 아님)

- 연결 iPad 실기기 시각/조작 proof (대표님 확인 대기): 재생 흐름·팬=스크럽·
  t=0/끝 여백·fit 스크롤·플레이헤드 절대 중앙 고정, 그리고 first_preview p50<100ms.
- Stage 2: legacy follow 경로 제거 (연속 센터링 `followPlayheadCentered` /
  page-jump `TimelinePlaybackFollowPolicy` / viewport pan). 실기기 proof 이후.
