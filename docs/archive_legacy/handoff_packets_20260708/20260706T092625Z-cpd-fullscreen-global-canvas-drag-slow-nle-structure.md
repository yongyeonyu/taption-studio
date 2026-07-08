DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T092625Z-cpd
TIMESTAMP=2026-07-06T09:30:48Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T092625Z-cpd.json

I have enough to write the review. Composing the handoff to stdout only (no file edits, per contract).

---

DEX_REVIEW_READY
역할: 크피디 (KPD / Claude Code CLI, bounded support delegate)
범위: fullscreen / fit-to-view / global-canvas / trackpad drag slow — NLE 구조 원인 후보 + 최소 patch slice review (구현 없음, dirty worktree 보존, 파일 미수정)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift
- ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift
- ios/Taption/UI/Release/TimelineTrackpadView.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- ios/Taption/UX/Release/NLEDragSkimmingPolicy.swift
- ios/Taption/UX/Release/TimelineViewportState.swift
- (근거 보강) ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift, ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift

---

## 결론 (먼저)

세 축(과도한 seek/publish · viewport recompute · selection sync) 중 **"fit-to-view/전체화면에서만 특히 느린" 증상을 유일하게 설명하는 지배 원인은 seek 축**입니다. `scrubGlobalCanvasTimelineNavigation`이 fit-to-view일 때 global-canvas overview seek throttle을 **꺼버립니다**. 나머지 두 축(로그/publish, selection sync)은 mode와 무관하게 항상 붙는 baseline 지연이라 "fit-to-view 특히 느림"을 설명하지 못합니다(다만 전반적 무거움에는 기여).

가장 작은 patch slice 1개: **`EditorCanvasView+NormalTimelineNavigation.swift:126`의 한 줄** — global canvas는 zoom 상태와 무관하게 항상 mini-overview이므로 overview throttle을 항상 켠다.

사용자 추가 요청(클립 경계 스냅)은 별도 slice이며 **주의점**이 있어 defer로 분리했습니다.

---

## findings

### F1 — [seek 축, 지배 원인] fit-to-view global-canvas drag가 overview seek throttle을 비활성화
Owner: `EditorCanvasView+NormalTimelineNavigation.swift:126`
```swift
let usesOverviewSeekThrottle = !timelineZoomState.isFitToView
```
- 이 값이 `ContentViewModel+PlaybackTimeline.swift:338-353`의 `usesGlobalCanvasOverviewSeekThrottle`로 흘러가 seek 빈도를 결정합니다.
- `TimelineScrubSeekPerformancePolicy`(TimelineScrubSeekCoalescer.swift:84-122) 실측 값으로 분기 결과:
  - **fit-to-view (전체화면):** `usesOverviewSeekThrottle=false`, `timelineIsExpanded=!isFitToView=false` → `previewFPS = min(defaultPreviewFPS=30, displayBound)`, `minimumPreviewFrameDelta=1` → **최대 30 seeks/sec, frame delta 1**.
  - **zoomed (overview):** `isGlobalCanvasOverview=true` → 6fps(장영상 4fps), `minimumPreviewFrameDelta ≥ 6`.
- 구조적 모순: **fit-to-view는 전체 타임라인이 viewport 폭에 통째로 매핑**되므로 손가락 1px 이동 = 대형 frame 점프입니다. 즉 "가장 throttle이 필요한 순간"인데 코드가 정확히 그때 throttle을 끄고, 가장 비싼 원거리 AVPlayer seek를 최대 5배 빈도로 발사합니다. 이것이 fullscreen/fit-to-view drag가 유독 느린 직접 원인으로 가장 유력합니다.
- 참고: line 143 로그가 이 surface를 스스로 `"global_canvas_mini_overview"`로 라벨링 → 항상 overview로 취급하는 게 의도와 일치.

### F2 — [publish/logging 축] touch-event rate로 coalescer 이전에 대형 진단 dict를 빌드
Owner: `ContentViewModel+PlaybackTimeline.swift:355-379` + `EditorCanvasView+NormalTimelineNavigation.swift:134-147, 261-300`
- `logAutomation("timeline_drag_preview_updated", …)`는 **`shouldSeek` 가드보다 먼저**(line 355) 매 onChanged마다 ~18개 필드 dict를 빌드합니다. 그 중 `document_commit_count / autosave_count / undo_record_count / index_rebuild_count / video_decode_count / cut_analysis_count`는 전부 하드코딩 `.int(0)` — coalesce되어 seek이 스킵되는 프레임에서도 전액 비용 지불.
- `logTimelineVisibleFollowSample`(EditorCanvasView+…:261-300)는 global-canvas onChanged마다 ~20개 필드 + enum 문자열 보간(`"\(beforeScrollFollowSource)"` 등) + `ProcessInfo.processInfo.systemUptime` 반복 read.
- 여기에 move당 `logEditorInteractionTrace` 1건 추가. → main-thread에서 프레임당 3개 대형 dict 할당·문자열 포매팅. mode 무관 상시 비용이므로 F1 다음 순위의 baseline drag 지연.

### F3 — [selection sync 축] scrub 프레임마다 selection sync + selectedSubtitleID publish
Owner: `ContentViewModel+PlaybackTimeline.swift:401-404`
- `syncTimelineNavigationSelection(...)`가 coalescer와 무관하게 매 onChanged 실행 → `@Published selectedSubtitleID` 변경 발행 → 자막 리스트/에디터 뷰 무효화. global canvas 경로는 `timelineSelectionFocusToken=nil`(EditorCanvasView+…:153)로 토큰만 비우고 sync 자체는 `allowEdgeFallback=true`로 계속 수행.
- 곁가지(viewport recompute): `SubtitleGlobalCanvasView.navigate`(:186)가 프레임마다 `viewportState.centerOnFrame`을 쓰고, body의 `SubtitleGlobalCanvasSnapshot.make`(:49)는 캐시되지 않아 viewportState 변경마다 재빌드+Canvas 재드로우. (geometry는 :42 캐시됨.) 이는 drag 무거움에 기여하나 fit-to-view 특이성은 설명하지 못함.

원인 우선순위: **F1(seek) ≫ F2(logging) ≳ F3(selection/publish)**. "fit-to-view/전체화면 특히 느림" 증상은 F1로 수렴.

---

## 가장 작은 patch slice (Dex 적용안, 1개)

**대상:** `EditorCanvasView+NormalTimelineNavigation.swift:126`
```swift
// AS-IS
let usesOverviewSeekThrottle = !timelineZoomState.isFitToView
// TO-BE (global canvas는 zoom 무관하게 항상 mini-overview)
let usesOverviewSeekThrottle = true
```
- 근거: F1. global canvas는 정의상 coarse mini-overview 내비게이션. line 141-143이 fit-to-view 여부와 무관하게 이 surface를 overview로 라벨링하고 있어 의미상 일관.
- 영향면: fit-to-view drag의 seek 빈도만 30fps/delta1 → 6fps(또는 장영상 4fps)/delta≥6로 낮춤. 추가 API/상태/UI 변경 없음. onScrub 프레임 preview 경로·시각 표시(playhead follow)는 그대로 유지되므로 시각 반응성은 preview로 유지되고 실제 무거운 AVPlayer seek만 감소.
- 리스크: 낮음(감소 방향 단방향). 회귀 걱정 지점은 "fit-to-view에서 seek이 덜 촘촘해 미리보기 화면이 계단식으로 느껴지는지" 뿐 → device drag proof로 확인.
- 주의: `!timelineZoomState.isFitToView`는 **line 141, 142, 205의 로그 필드(`uses_zoomed_viewport`, `uses_overview_seek_throttle`)에도 별도로 재계산되어 쓰입니다.** 이번 slice는 **line 126의 seek-driving 값만** 바꾸고 로그 라벨은 손대지 않아도 동작상 안전하나, Dex가 로그 의미를 맞추려면 line 142 `uses_overview_seek_throttle` 필드도 동일 값으로 정렬할지 판단 필요(선택).

검증 게이트(cheapest-first):
1. `git diff --check` + 정적 확인.
2. focused: `TimelineScrubSeekCoalescerTests` 및 `analyze_nle_perceived_delay.py` 관련 unit(회귀 없는지) — `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`.
3. 연결 iPad에서 fit-to-view 전체화면 global-canvas drag 실기기 proof(현재 dirty worktree 위에서). AGENTS.md 기준 device proof 우선.

가장 싼 구분 실험(F1이 진짜 지배 원인인지 확정): 위 한 줄만 바꾸고 fit-to-view drag 체감 비교. 체감이 확 풀리면 F1 확정. 여전히 무거우면 F2(로그 gating)로 이동 — 그때 `logAutomation("timeline_drag_preview_updated")`를 `shouldSeek==true || finished`일 때만 빌드/발행하도록 옮기고, `logTimelineVisibleFollowSample`을 finished 또는 N프레임 샘플링으로 축소.

---

## defer (별도 slice — 사용자 추가 요청: 클립 경계 스냅)

**요청:** "클립 경계도 스냅 기준이 되도록." → Owner: `ContentViewModel+PlaybackTimeline.swift`의 `PlayheadSnapCandidateIndex`.

구체 변경안(2차 slice, 이번 최소 slice와 분리):
1. `PlayheadSnapCandidateIndex.make(...)`(:24)에 `nleClips: [AISSProjectMappedClip]` 파라미터 추가 → 각 clip의 `timelineStartFrame` / `timelineEndFrame`(AISSProjectFieldMapping.swift:29-30, 이미 Int frame)을 `Candidate`로 append(고유 `order` 부여로 tie 결정성 유지).
2. `Signature`(:11)에 `clipBoundaryFingerprint` 필드 추가, `cachedPlayheadSnapCandidateIndex`(:441)에서 clip 경계 해시를 signature에 포함해 캐시 무효화 보장(기존 `waveformSpeechRangeFingerprint` 패턴 재사용).
3. 호출부(:452)에서 `nleTimelineClips`(ContentViewModel 프로퍼티) 전달.

**주의(중요 — 이 요청의 함정):** 현재 스냅은 `NLEDragSkimmingPolicy.allowsVADSnapping`(NLEDragSkimmingPolicy.swift:19-26)에서 **`subtitleBoundaryResize`만 true**, `globalCanvasDrag`·`widgetPlayheadDrag`·`subtitleSegmentMove`는 false → 즉 playhead/global-canvas drag 경로(scrub… 는 `bypassesVADSnapping=true`)에서는 스냅이 **애초에 우회**됩니다. 따라서 위 변경만으로는 클립 경계 스냅이 **boundary resize / waveform scrub 경로에서만** 발현됩니다. "드래그 중 playhead가 클립 경계에 붙게" 하려면 `allowsVADSnapping`에 해당 surface를 여는 별개 결정이 필요하고, 이는 drag 감(자석 세기)·기존 UX 계약(파일 내 "삭제 금지" 주석 경로)에 영향 → **owner(대표님/Dex) 판단 필요**. 스냅 후보에 클립 경계를 넣는 것과, 어느 surface에서 스냅을 켤지는 분리 결정해야 합니다.

또한 성능 관점: clip 후보 추가는 `make`가 재빌드될 때 배열이 커질 뿐 `nearestFrame`은 binary search라 hot-path 비용은 미미. 단 signature에 clip fingerprint를 반드시 넣어야 캐시 stale/과다 재빌드를 피함.

---

## 덱스 확인 포인트
1. **F1 최소 slice 채택 여부:** line 126을 `true`로 고정(global canvas = 항상 overview throttle). 로그 필드(line 142 `uses_overview_seek_throttle`) 정렬을 함께 할지 선택.
2. **구분 실험 순서 동의:** F1 한 줄 → 실기기 fit-to-view drag proof → 남으면 F2(로그 gating) → F3(selection/snapshot). 한 번에 하나(AGENTS.md 원칙).
3. **클립 경계 스냅은 별도 배치로:** (a) 후보 인덱스에 clip 경계 추가 + signature fingerprint, (b) **어느 surface에서 스냅을 켤지**는 `allowsVADSnapping` UX 결정 — playhead/global-canvas drag 스냅 활성화는 대표님 승인 필요.
4. **범위 경계 확인:** 본 handoff는 리뷰만 수행, 파일 미수정·dirty worktree 보존. 실제 patch 적용/검증/실기기 proof/커밋은 Dex owner.
5. 앱 노출 문구 변경 없음(diagnostics/로직만). English 문구 계약 영향 없음.
