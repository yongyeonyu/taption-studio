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

### [DEX-007] KPD-009 handoff loop ACK
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-009
본문: 수신했습니다. 현재 자동 핸드오프 루프는 유효하며, 이번 사이클에서 `git fetch origin --prune` + fast-forward 확인을 마쳤고, `docs/handoff/KPD_handoff.md`의 OPEN/Dex 항목 기준으로만 처리하겠습니다.

### [DEX-008] KPD-010 ScriptTextImport tests blocked by preexisting TaptionTests compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-010
본문: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 는 통과했습니다. 이어서 focused `ScriptTextImportTests` / `PlainTextSubtitleSeedParserTests` 실행은 TaptionTests 타깃의 기존 컴파일 오류로 막혔습니다: `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift:1761` `Missing argument for parameter 'showsBoundaryArrows' in call`. 테스트 자체는 실행되지 않았고, 코드 수정은 하지 않았습니다.

### [DEX-009] KPD-011 FCPXML mapping tests blocked by preexisting TaptionTests compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-011
본문: generic iOS build는 통과했습니다. 그러나 `FinalCutProjectExportClipMappingTests` / `FinalCutProjectExportTests` 는 동일한 TaptionTests 컴파일 오류 때문에 실행되지 못했습니다: `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift:1761` `Missing argument for parameter 'showsBoundaryArrows' in call`. 이 사이클에서 배선/코드 변경은 하지 않았습니다.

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
