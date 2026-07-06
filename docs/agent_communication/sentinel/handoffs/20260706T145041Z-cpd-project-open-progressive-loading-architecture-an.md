DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T145041Z-cpd
TIMESTAMP=2026-07-06T14:53:55Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T145041Z-cpd.json

역할: 크피디 (KPD)
범위: project-open progressive loading architecture and tap feedback — file-scoped review (read-only)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (§ `project-open-time-to-interactive-and-browser-tap-feedback`, L570–669)
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift (전체)
- ios/Taption/ContentView.swift (L36–158 sheet/home wiring, L540–563 editor recent wiring)
- ios/Taption/UI/Common/SharedEditorHomeViews.swift (전체)
- ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift (전체)
- ios/Taption/Core/Common/Project/AISSProjectReader.swift (L170–199)
- ios/Taption/Core/Common/Project/RecentProjectStore.swift (L85–158, L285–371)
- ios/Taption/UI/Release/ContentViewModel.swift (L1427–1446 present/dismiss browser)
- ios/Taption/UI/Release/ContentViewModel+SecurityScope.swift (L205–243)

결론:
ACTION_ITEMS 4개 경계 가설(main-thread parse / security-scope lifetime / autosave 단일 decode / row pressed no-model-mutation)은 모두 코드로 확인됩니다. 진행성 로딩으로 전환할 때 가장 큰 리스크는 **security-scope defer 수명이 현재 동기 함수 반환에 묶여 있어**(loadAISSProject L219–224, openRecentProject L583–586), parse를 background Task로 옮기면 background read 전에 scope가 해제된다는 점입니다. 긍정 신호: loader 결과 타입이 이미 `nonisolated ... Sendable`이라 parse는 새 Sendable 작업 없이 off-actor로 옮길 수 있습니다. 아래는 file/line 구현 지도입니다.

findings:

1) Main-thread parse boundary — `ContentViewModel+ProjectImports.loadAISSProject(from:)` L217–362 전체가 main-actor 동기 체인:
   - L218 flushAutosaveBackupIfNeeded (write)
   - L227 `AISSProjectEditableTrackLoader.loadEditableFinalTrack` → `AISSProjectReader.load` L170–172 `Data(contentsOf:)` + L178 `JSONSerialization` + final.srt read L69 + `SRTParser.parse` L79 + **reference tracks N개 각각 read+parse** L80–83 (가변 비용의 핵심)
   - L229 normalizedImportedSubtitles / L233 sidecar read / L237 sidecar apply
   - L254–262 file media는 loadVideo/replaceSelectedVideoURL 동기 attach
   - L303 frame-quantization repair / L304 auto-repair / L308 reacquireSelectedFileSecurityScopes / L309 recordProject / L317–318 history/baseline reset
   → 권장 background 구간: **L226–305의 순수 parse/read/parse 부분**. loader 결과 타입(`AISSProjectEditableTrackLoadResult` L20, `AISSProjectReferenceTrackSnapshot` L29)이 이미 Sendable이라 detached task 이관 가능. main hop은 최종 state apply(subtitles=, styleSettings=, statusMessage=)만.

2) First interactive shell vs subtitle first paint vs media/waveform readiness 표지점:
   - Shell: 현재 `projectBrowserSheet` onOpenProject(ContentView L141–144)이 `dismissProjectBrowser()`→`openRecentProject()`를 **같은 closure에서 동기 호출** → sheet dismiss 애니메이션과 heavy load 충돌(가설2 확정). 동일 커플링: ContentView L52, L562, SharedEditorHomeViews HomeRecentProjectsView L19.
   - Subtitle first paint: `subtitles = appliedProjectMetadata.subtitles` L298 — 이 지점이 첫 의미 있는 paint. 첫 main-actor hop의 목표점.
   - Media readiness: file media loadVideo L261(현재 동기). photo restore는 **이미 async/deferred** (Task L268, restorePhotoLibraryVideoForProjectLoad L364/L392). waveform도 이미 deferred(scheduleWaveformLoad L456) → scope boundary #2대로 유지.
   - 무거운 deferred 후보: reference tracks(projectReferenceTracks L305), autosave env restore(openRecentProject L610).

3) Security-scoped resource lifetime (최우선 리스크):
   - loadAISSProject L219 start + L220–224 defer stop → 함수 반환 시 해제. background parse로 옮기면 read 전 해제됨.
   - openRecentProject L583 `resolvedAccess` + L585 defer `stopAccessingIfNeeded`; RecentProjectStore.resolvedAccess L289–299가 `startAccessingSecurityScopedResource` 동기 수행 → 동일하게 background 완료 전 해제.
   - reacquireSelectedFileSecurityScopes(L308 / SecurityScope.swift L210–219)가 project-url scope 해제 후 media 접근을 유지하는 장치 → 진행성 경로에서는 **scope 해제를 apply 단계로 미루거나 reacquire를 scope 해제 이전에** 실행해야 함.

4) Autosave 단일 decode 리스크:
   - **media-session 경로 이중 decode**: `hasRecentAutosavedNLETimeline` L702–709이 `backup(for: context)` decode → 이후 `restoreRecentAutosaveNLETimelineIfAvailable` L711–776이 **동일 backup 재-decode** L715. 큰 env payload가 open당 2회.
   - aissProject 경로는 단일 decode(L610 restore만). 권장: env snapshot을 한 번 decode해 has-timeline 판정과 restore에 공유.

5) Row pressed-style / no-model-mutation boundary:
   - ProjectBrowserView rows: SharedEditorHomeViews L100–139 Button + `.buttonStyle(.plain)`, pressed/opening 배경·상태 없음.
   - HomeRecentProjectsView rows: L17–66 Button + `.buttonStyle(.plain)`, 배경 L57·stroke L58–61이 index==0만 반영, pressed/opening 상태 없음.
   - Paint-only 요구: `configuration.isPressed` 기반 ButtonStyle + published "opening project ID"만. onOpenProject 의미(L143, L19, L52, L562) 불변, 모델 mutation 금지, accessibility 식별자 안정 유지 필수 — button.recent_project.\(index) L65, panel.recent_projects L73, sheet.project_browser L164, label L64/L140.

6) 신호(signpost) 삽입점 매핑(remaining-action #1):
   - project_row_touch_down → ButtonStyle press / onOpenProject 진입
   - project_browser_dismiss_started → ContentView L142 dismissProjectBrowser
   - project_shell_interactive → browser dismiss 직후, parse 이전
   - project_subtitles_first_painted → L298 subtitles= apply 직후
   - media_attach_started/ready → L261 loadVideo / prepareLoadedMediaPlayerIfNeeded(photo L448)
   - waveform_deferred_started → L456 scheduleWaveformLoad
   - project_open_complete → apply + restoreRecentAutosaveNLETimelineIfAvailable 종료

defer:
- LocalAISSProjectStore는 open critical path 밖(주로 save / isManagedProjectURL / projectDirectoryURL)이라 이번 검토에서 정독 보류. 필요 시 별도 slice.
- 실제 background 분할 구현/patch, 측정 게이트 계측, focused/parity 테스트, connected-iPad proof는 Dex owner 몫(ACTION_ITEMS suggested distribution). KPD는 review-only.
- 코드 수정·push·Jammini 실행 없음(요청대로). dirty worktree 없음(clean) 보존.

덱스 확인 포인트:
1. Security-scope 수명: loadAISSProject L219–224 및 openRecentProject L583–586의 defer 해제를, background parse/apply 완료 이후로 미루는 소유권 모델(예: apply 단계까지 scope 보유 후 명시적 release, 또는 reacquireSelectedFileSecurityScopes를 release 이전에 강제)로 재설계할지.
2. parse 이관 지점: L226–305를 loader 결과(Sendable)까지 detached로 옮기고 L244~ apply만 main hop으로 되돌리는 경계에 동의하는지.
3. autosave env 이중 decode(L702–709 vs L711–776) 단일화 여부 — 판정/restore가 동일 snapshot을 공유하도록.
4. pressed-state를 공유 ButtonStyle+opening-ID로 paint-only 구현(모델 mutation·문구·식별자 불변)하는 범위 확정, 그리고 projectBrowserSheet의 dismiss+open 동기 커플링(ContentView L141–144)을 tap ack 이후로 분리할지.
