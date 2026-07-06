DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T140538Z-cpd
TIMESTAMP=2026-07-06T14:07:40Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T140538Z-cpd.json

역할: 크피디(KPD)
범위: non-overlapping immediate responsiveness ideas + subtitle memory strategy (read-only)
읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (live order 1/12, blockers, render-engine item 본문)
- `ios/Taption/UI/Release/ContentViewModel.swift` (`subtitles` 저장/`didSet`)
- `ios/Taption/Core/Common/Models/SubtitleSegment.swift` (모델 구조)
- `ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift` (로드 경로)

결론:
- 자막은 이미 전량 메모리 상주입니다(`@Published var subtitles: [SubtitleSegment]`, 로드 시 `SRTParser.parse`로 통째 파싱). "메모리에 다 올린다"는 아이디어는 이미 사실이며 병목이 아닙니다. 진짜 비용은 (1) render hot path의 프레임당 재래스터/재diff, (2) `subtitles.didSet`가 매 변경마다 `advanceSubtitleSourceRevision()` + `invalidateSubtitleCaches()`를 동기 실행하는 write-path 캐스케이드입니다. 따라서 남는 responsiveness 레버는 "더 올리기"가 아니라 "쓰기/무효화/저장 경로를 분리·지연·오프메인"입니다.

findings:
1) [제외 — 이미 live] 다음은 ACTION_ITEMS와 겹쳐 신규 제안에서 제외: retained CALayer/Metal surfaces·단일 render clock(`nle-render-engine-restructure`), coalesced/predicted touch·os_signpost touch-to-photon(`touch-latency`), dense subtitle aggregation, waveform/VAD disk·memory cache + vDSP, 진단 로거 ring-buffer 오프핫패스, fan-out teardown·81-`@Published` 분리, snapshot 배열 binary-search hit-test, edit-time proxy frame scrubbing, Photos reopen, recognition lifecycle.

2) [신규·비중복 아이디어 3–5]
   - (A) Optimistic edit acknowledgment: 편집 조작의 시각 확정(하이라이트/핸들 위치)을 model commit과 분리해 즉시 그리고, `subtitles.didSet` 캐스케이드(revision bump + 전역 캐시 invalidate)와 autosave는 다음 runloop로 debounce. draw-path가 아니라 write-path 대상이라 render-engine 항목과 성격이 다름.
   - (B) Autosave/project-save 오프메인 + coalesce: `SubtitleAutosaveBackupStore`/`LocalAISSProjectStore`의 SRT 직렬화·디스크 쓰기가 편집 중 메인에서 돌면 히치 유발. enqueue-시점 스냅샷으로 백그라운드 직렬화·throttle. 저장 포맷은 불변 유지.
   - (C) 콜드런치/프로젝트 재오픈 perceived responsiveness: editor를 progressive reveal(스켈레톤 후 채우기)하고 무거운 서브시스템(waveform/VAD/모델 워밍업) 초기화를 첫 상호작용 이후로 defer. 완료된 launch-path C163와 달리 "time-to-interactive 체감" 축.
   - (D) 자막 에디터 리스트 가상화 확인/보강: 타임라인 캔버스와 별개로 `SubtitleEditorPanelView` 행 리스트가 매우 긴 자막에서 전량 렌더되면 스크롤 잰크. LazyVStack/List 가상화 여부를 확인하고 아니면 windowing. (구현 전 실제 가상화 여부 확인 필요.)

3) [자막 메모리 전략 판정] "메모리에 다 올려 쓰기"는 유효하고 이미 그렇게 함 — SubtitleSegment는 소형 value struct(id/index/start/end/text/speaker/lineAssignments/isGap/source), 수백~수천 세그먼트는 KB~저MB 수준. 반대로 전량 상주하면 안 되는 것은 자막이 아니라 waveform PCM/디코딩 오디오/비디오 프레임 — DeviceResourceManager tiering·memory-warning flush로 스트리밍/캐시 유지해야 함(저사양 iPad 압박). 즉 "자막=상주 OK, 미디어 샘플=상주 금지"가 경계.

defer:
- (A)는 개념상 render-engine slice-7(fan-out/monolith 분리) 및 undo/redo focus(`SubtitleEditHistoryFocusResolver`)와 소유권이 겹침 → 별도 top-level 항목보다 그 slice 하위 노트로 기록 권장.
- (D) 가상화 실측(현재 ForEach vs Lazy 여부) 미확인 — 구현 전 1-파일 확인 필요, 이번 read-only 범위 밖.

덱스 확인 포인트:
- 리스크/게이트: (A)(B)(C) 모두 `ContentViewModel`(보호 파일) 및 autosave 내구성/undo focus/NLE timing 의미에 인접 → owner/Dex 승인 게이트, subtitle timing·save-format 변경 금지 경계 준수. (B)는 스냅샷-at-enqueue race 주의, 크래시 시 데이터 손실 0 보장 필요.
- 검증: 전부 behavior/perf 변경 → focused test + connected-iPad proof 필요, touch 지연은 simulator 증거 inadmissible(waste ledger).
- ACTION_ITEMS 승격 후보: (B) autosave 오프메인·debounce가 가장 분리 가능·저위험 → 소형 companion 항목 또는 slice-7 하위. (A)는 render-engine 항목 노트로. (C)(D)는 audit 규모라 owner 승인 시 backlog.
- 본 산출물은 read-only 논의이며 파일 수정·범위 확장·dirty worktree 변경 없음.
