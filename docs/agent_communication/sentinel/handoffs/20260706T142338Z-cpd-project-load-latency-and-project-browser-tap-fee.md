DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T142338Z-cpd
TIMESTAMP=2026-07-06T14:26:41Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T142338Z-cpd.json

역할: 크피디 (KPD)
범위: project load latency + project browser/recent-row tap feedback action item (read-only review, no edits)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift
- ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift
- ios/Taption/Core/Common/Project/RecentProjectStore.swift
- ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift, AISSProjectReader.swift
- ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift (load/metadata/waveform 경로)
- ios/Taption/UI/Common/SharedEditorHomeViews.swift (HomeRecentProjectsView, ProjectBrowserView)
- ios/Taption/ContentView.swift (open 라우팅)

---

## 결론

두 증상은 서로 다른 원인이며 둘 다 작은 owner-scoped 개선으로 닫을 수 있습니다.
1. **로딩 지연**: 영상/웨이브폼 파이프라인이 아니라 **프로젝트 파싱 전체가 @MainActor에서 동기 실행**되는 것이 병목입니다. (metadata/waveform/cut-boundary는 이미 async·deferred 처리되어 있음 — 즉 미디어가 아니라 파싱이 time-to-interactive를 잡고 있음.)
2. **탭 피드백 없음**: recent/project row가 `.buttonStyle(.plain)`이라 pressed 상태(dim/fill/scale)가 **구조적으로 아예 없습니다**. 이게 대표님이 말한 "눌린 느낌 없음"의 정확한 원인.

---

## 1) Load path 병목 가설 (증거 기반)

- **동기 파싱 전량이 main 스레드 점유** — `loadAISSProject(from:)`는 ContentViewModel(@MainActor) 동기 함수이고, 탭→첫 페인트 사이에 다음이 전부 main에서 직렬로 돕니다:
  - `AISSProjectReader.load` = manifest `Data(contentsOf:)` + `JSONSerialization` (동기 파일 I/O)
  - `AISSProjectEditableTrackLoader.loadEditableFinalTrack` = `String(contentsOf:)`로 final.srt **+ 모든 reference track 각각** 동기 read, 각각 `SRTParser.parse(content)`
  - 이어서 `normalizedImportedSubtitles` → `applyFrameQuantizationOverlapCorrectionIfNeeded` → `autoRepairImportedSubtitleErrorsIfNeeded` → metadata sidecar load/apply까지 전부 동기
  - → 자막/레퍼런스가 많은 프로젝트일수록 탭 후 첫 프레임까지 눈에 띄는 main-thread stall. 이게 "상용앱보다 느리다"의 1차 원인일 가능성이 가장 높음.
- **dismiss+load 직렬화** — ProjectBrowser 경로(ContentView `projectBrowserSheet`)는 `dismissProjectBrowser()` 직후 같은 클로저에서 `openRecentProject(entry)`를 호출. 무거운 동기 로드가 시트 dismiss 애니메이션과 겹쳐 체감 jank를 가중.
- **open 부수경로 동기 비용** — `openRecentProject`→`recentProjectStore.resolvedAccess`는 `URL(resolvingBookmarkData:)` 북마크 해석을 동기 수행(느릴 수 있음), 뒤이어 `restoreRecentAutosaveNLETimelineIfAvailable`가 autosave backup을 동기 decode + `replaceNLETimeline`.
- **autosave backup 이중 decode** — media-session 경로에서 `hasRecentAutosavedNLETimeline`가 backup을 decode하고, 직후 `restoreRecentAutosaveNLETimelineIfAvailable`가 **같은 backup을 다시 decode**. 큰 타임라인일수록 낭비.
- **RecentProjectStore load/save 반복** — record/merge/update마다 `load()`(전체 JSON decode)→`save()`→일부 다시 `load()`. 주 병목은 아니지만 open마다 중복 직렬화.
- (참고: `prepareLoadedMediaPlayer`/`startMetadataLoad`는 의도적 delay+Task, waveform은 async, cut-boundary는 utility Task로 이미 잘 분리되어 있음 — 이 경로는 손대지 말 것.)

## 2) 상용앱 스타일 개선 모델

- **Time-to-interactive = 파싱 off-main**: `AISSProjectReader.load`+SRT parse+reference read+normalization을 background Task로 옮기고, `subtitles`/`styleSettings`/`videoState` 등 **작은 상태 대입만 MainActor hop**. loader는 이미 `nonisolated`/`Sendable` 구조라 이식 부담 낮음.
- **Progressive shell**: 탭 즉시 browser dismiss + 에디터 셸/로딩 스켈레톤을 먼저 표시하고, background 파싱 완료 시 자막을 채움(FCP/LumaFusion식 "타임라인 먼저, 내용 뒤채움").
- **Deferred warmups**: reference tracks는 reference 패널에서만 필요 → open 임계경로에서 빼고 lazy 로드. metadata sidecar apply도 지연. 북마크 해석·autosave decode도 background로. autosave 이중 decode 제거(한 번 decode해 재사용).
- **측정 게이트 먼저**: os_signpost로 tap→first-subtitle-paint 구간을 측정해 "파싱이 실제 지배 요인"임을 go/no-go로 증명한 뒤 착수(추측 금지, render-engine 항목과 동일한 규율).

## 3) Popup tap feedback 액션 문구 (제안)

현상: `HomeRecentProjectsView`, `ProjectBrowserView` 모두 row Button이 `.buttonStyle(.plain)` → pressed 시 무반응.
제안 문구(영어 UI 문자열 변경 아님, 상호작용/시각 스타일만):
> "Recent-project and Project-browser rows must render an immediate pressed state on touch-down. Add a shared custom `ButtonStyle` that reads `configuration.isPressed` to apply an animated pressed background fill (e.g. raise the row background/stroke opacity) plus a subtle scale/opacity change, reverting on release. Paint-only: no model mutation, no change to `onOpenProject` semantics, accessibility labels/identifiers preserved, user-visible strings unchanged. Prove with a connected-iPad touch-down/up visual capture showing fill on press and revert on release."

※ 이건 owner가 명시 요청한 UI 변경이므로 진행 가능하나, 최종 스타일 값/색은 owner 확인 대상(크피디 결정 아님).

## 4) ACTION_ITEMS 배치 (섹션/신규 vs 서브슬라이스/게이트/owner)

- **권장: 신규 live item 1개 추가**(두 증상을 owner가 함께 보고 → 한 항목 2 sub-slice). 위치는 `P0. Complete NLE / Playback Speed` 아래 별도 항목 또는 UI/editor 성격상 신규 UI item. render-engine restructure(#1)와 **혼입 금지** — 이건 timeline 렌더가 아니라 project-open 경로임.
  - 제안 id: `project-open-time-to-interactive-and-recent-row-tap-feedback`
  - Slice A (load): 파싱 off-main + progressive shell + reference/북마크/autosave 지연·중복 decode 제거.
    - Validation gate: (1) focused test — loader가 background에서 파싱, main hop은 상태 대입만; autosave single-decode 회귀 테스트. (2) connected-iPad open-latency proof — os_signpost tap→first-subtitle-paint p95 개선, main-thread stall 감소, 기능 회귀 0.
  - Slice B (tap feedback): 공용 pressed `ButtonStyle` 적용.
    - Validation gate: pressed fill/revert 시각 proof + 접근성 식별자·label 무회귀.
- **order/count 갱신**: `remaining live action item count` 12→13, order 리스트 말미 또는 UI 우선순위 위치에 삽입(대표님 우선순위 지정 필요).
- **Owner 분배(초안)**: Dex owner = 구현·삭제·connected-device proof / 크PD = file-scoped review(main-thread 파싱 경계, off-main 이후 상태 대입만 MainActor인지, ButtonStyle의 model-mutation-free 경계) / 보조1 = background-parse & single-decode 테스트 플랜 / 보조2 = tap→paint os_signpost 측정·기기 체크리스트. device proof 필수, release proof 없음(behavior proof 닫기 전 TestFlight 태스크 없음).

---

findings:
- loadAISSProject 전체가 @MainActor 동기: manifest JSON + final.srt + 모든 reference track `String(contentsOf:)` + SRT parse + normalization/autoRepair/sidecar까지 직렬 → 로딩 지연 1차 원인.
- ProjectBrowser open 경로가 dismiss 직후 동기 load 직렬화로 jank 가중.
- 북마크 resolve·autosave backup decode 동기, media-session 경로는 autosave backup **이중 decode**.
- HomeRecentProjectsView / ProjectBrowserView row가 `.buttonStyle(.plain)` → pressed 시각 피드백 전무(대표님 증상과 정확히 일치).
- 미디어/metadata/waveform/cut-boundary 경로는 이미 async·deferred → 이번 범위에서 건드릴 필요 없음.

defer:
- 실제 open-latency 수치(os_signpost tap→paint)와 대표님 기기의 자막/reference 규모는 미측정 — Dex가 측정 게이트로 먼저 확인 후 착수 권장(추측 patch 금지).
- ButtonStyle 최종 색/scale 값, 신규 item의 order 삽입 위치·우선순위는 owner 결정.
- Slice A off-main 이식이 SubtitleAutosave/보안스코프 접근 순서에 미치는 영향은 구현 시 Dex 검증 필요(범위 확장 안 함).

덱스 확인 포인트:
1. 신규 live item 단일화(A load + B tap-feedback 2 slice) vs 2개 분리 중 택1, order/count(12→13) 및 삽입 위치 승인.
2. Slice A 착수 전 os_signpost tap→first-subtitle-paint 측정을 go/no-go 게이트로 둘지 확정(render-engine 항목과 동일 규율).
3. 파싱 off-main 시 보안스코프/autosave decode/북마크 resolve까지 background 이동 범위 승인(대표님 데이터 무손상 경계).
4. Tap-feedback은 owner 명시 UI 변경이므로 pressed 스타일 값 방향만 확정하면 크피디가 file-scoped review로 후속 지원 가능.
