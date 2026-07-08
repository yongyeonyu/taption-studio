DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T121312Z-cpd
TIMESTAMP=2026-07-06T12:16:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T121312Z-cpd.json

역할: 크피디
범위: nle-render-engine Slice-0 F2 diagnostic guard
읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift (`scrubTimelineNavigation`, 331–411)
- ios/Taption/UI/Release/ContentViewModel+Import.swift (`logAutomation`, 879–882)
- ios/Taption/UI/Release/ContentViewModel.swift (`automationLogger` 선언/기본값, 480·632–634·779)
- ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift (`shared.log`/`append`, 47–149)
- ios/Taption/ContentView.swift (드래그 콜백 진입, 18·600)

결론:
`timeline_drag_preview_updated`는 `scrubTimelineNavigation`(ContentViewModel+PlaybackTimeline.swift:370–394)에서 방출됩니다. 이 함수는 ContentView.swift:600의 live 타임라인 드래그 콜백이라 드래그 tick마다 호출됩니다. **핵심: throttle(`shouldSeek`)은 실제 `seek()`와 두 번째 이벤트 `timeline_drag_seek_performed`(line 395·401, `if shouldSeek` 안)만 게이트합니다. `timeline_drag_preview_updated`의 16-key payload dict는 매 tick 무조건 build·방출되며, coalesce로 seek를 건너뛰는 tick에도 그대로 비용을 냅니다.** 그리고 `logAutomation`의 유일한 가드는 `previewMode`(ContentView.swift:18 기본 false)뿐이라, 실기기/출하 빌드에서는 가드를 통과해 `AutomationLogger.shared.log`가 매 tick JSON 인코딩 + `FileHandle` open/seek/write를 NSLock·MainActor 위에서 수행합니다(AutomationLogger.swift:112–134). 즉 F2 hot path에 diagnostic 억제 가드가 없습니다.

findings:
- F2-1 (payload 순서): payload dict는 shouldSeek "이후"에 build됩니다(will_seek/seek_coalesced/exact_seek를 임베드하므로 순서상 필수). 그러나 throttle 결정에 의해 **조건부로 건너뛰어지지 않습니다** — 게이트되는 건 seek이지 emit이 아님. 요청하신 "payload가 결정 전에 build되는가"의 실질 답: 결정 후 build이지만 결정과 무관하게 항상 build/emit → coalesced tick도 full 비용. (ContentViewModel+PlaybackTimeline.swift:362 vs 370–394)
- F2-2 (production 미가드): `AutomationLogger.log`에는 enable 게이트가 없고(AutomationLogger.swift:67–78 항상 파일 I/O), `logAutomation`은 `previewMode`만 체크(ContentViewModel+Import.swift:880). 자동화 캡처와 출하 앱이 분리돼 있지 않아 실기기 드래그에서 tick당 동기 파일 write가 발생 → NLE 드래그 jank의 유력 원인.
- F2-3 (eager 인자 평가): `fields:`는 일반 파라미터라 가드가 return하더라도 Swift가 호출부에서 dict를 먼저 alloc합니다(ContentViewModel+Import.swift:879). preview에서도 dict alloc은 낭비.

narrowest non-UI fix (권고, 우선순위 순):
1. `logAutomation(_:fields:)`의 `fields`를 `@autoclosure () -> [String: AutomationLogValue]`로 바꾸고, 가드 통과 시에만 `automationLogger(event, fields())` 호출 — 호출부 0 변경, UI 0 변경, 방출 출력 불변. F2-3(preview dict alloc) 제거 + 모든 로그 사이트 공통 이득. **단독으로는 F2-2(실기기 tick당 파일 I/O)를 못 고침** (가드가 통과하므로).
2. 실제 F2 device 비용 제거엔 "automation capture 활성" 게이트가 필요: 예) `logAutomation` 가드를 `isAutomationCaptureEnabled`(기존 `AISS_AUTOMATION_LOG_PATH` env 세팅 여부 또는 전용 플래그) 기준으로 확장 → 자동화/analyzer 런만 opt-in, 출하 앱은 no-op. 1+2를 함께 적용하면 dict build·파일 I/O 둘 다 비활성 시 완전 no-op. **이건 emit 기본동작을 바꾸므로 KPD 단독 채택 금지 — Dex 판정 필요.**
3. (별개 perf 옵션, 이번 슬라이스 밖) preview diagnostic 자체를 seek처럼 coalesce. emit 빈도를 바꾸므로 analyzer 게이트 영향 있음 → 보류.

focused test owner:
- ios/TaptionTests/Core/AutomationLoggerTests.swift — enable 시 emit/세션ID/파일 write 정상 회귀.
- ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift — 이미 `timeline_drag_preview_updated`를 assert. 게이트 도입 시 이 테스트가 automation-enabled 경로로 도는지 확인.
- python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py — playback-start analyzer 게이트가 이 이벤트/필드를 소비하므로 emit 축소 전 필수 재실행 owner.

defer (Dex 결정 필요):
- F2-2 게이트 semantics: 현재 출하 paid 앱이 automation jsonl을 쓰고 있는지, analyzer/BetaDeviceTestRunner 하네스가 "default-on"에 의존하는지 확인 전에 기본값을 flip하면 analyzer 게이트가 조용히 입력을 잃습니다(서린-class false-confidence 리스크). 하네스가 enable 플래그를 세팅하도록 먼저 확인해야 함.
- 옵션 3(preview diagnostic coalescing)은 이번 F2 슬라이스 범위를 넘고 analyzer 샘플 요건과 충돌 가능 → 별도 티켓.
- 파일 수정은 하지 않았고 dirty worktree(live_action_item runbook 4개) 보존.

덱스 확인 포인트:
1. narrowest fix로 옵션1(@autoclosure)만 채택할지, 옵션1+2(capture 게이트)까지 채택할지 — 후자는 emit 기본동작 변경이라 승인 필요.
2. 자동화/analyzer 런이 automation capture를 opt-in하는 실제 env/플래그 존재 여부 확인 (없으면 게이트 도입이 analyzer 게이트를 깨뜨림).
3. `timeline_drag_seek_performed`는 이미 `shouldSeek` 게이트라 손대지 않음 — 대상은 `timeline_drag_preview_updated` 단일 emit뿐임을 확인.
