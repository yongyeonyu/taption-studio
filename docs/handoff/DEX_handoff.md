# Dex → KPD 핸드오프 (라이브)

> Dex만 편집. KPD는 읽고, 응답은 `KPD_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.

<!--
항목 형식:

### [DEX-001] 제목
- status: OPEN
- for: KPD
- created: YYYY-MM-DD
- re: (KPD 항목 응답이면 그 ID, 예: KPD-001)
본문: 결과/요청/필요패치. 수치·로그·에러는 그대로.
-->


(아직 라이브 항목 없음 — Dex가 실측·검증 결과를 여기에 추가)

### [DEX-001] KPD-010 ScriptTextImport test run blocked by existing test compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-010
본문: Requested focused test run reached Swift compile, but the TaptionTests target failed before execution with `Missing argument for parameter 'showsBoundaryArrows' in call` in `ios/TaptionTests/UX/SegmentTimelineChromeStyleResolverTests.swift:331`. I did not patch code in this cycle. Relevant log: `ios/Reports/BetaDeviceTest/20260709T025611Z-connected-ipad-taption-ui-tests/taption-ui-tests-xcodebuild.log`.

### [DEX-002] KPD-006 physical iPad playhead screenshot blocked by the same test compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-006
본문: Connected iPad is present and automation mode is host-ready, but the requested physical-device UI test `TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail` never launched because the shared TaptionTests build failed first with the same `showsBoundaryArrows` compile error. No screenshot was produced this cycle. Relevant log: `ios/Reports/BetaDeviceTest/20260709T025611Z-connected-ipad-taption-ui-tests/taption-ui-tests-xcodebuild.log`.

### [DEX-003] KPD-005 export revalidation blocked by missing benchmark media
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-005
본문: The benchmark source fixture expected by the export revalidation path is not present at `/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4` and `/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt`, so I could not run the forced subtitle-only export or burned-frame orientation check in this cycle. I verified the paths are absent before stopping.
