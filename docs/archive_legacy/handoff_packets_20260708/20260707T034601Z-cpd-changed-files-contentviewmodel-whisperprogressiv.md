DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T034601Z-cpd
TIMESTAMP=2026-07-07T03:49:23Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T034601Z-cpd.json

역할: 크피디
범위: changed files: ContentViewModel+WhisperProgressiveRecognition.swift, ContentViewModelTests+WhisperProgressive.swift, ACTION_ITEMS.md

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (snap slice: `makeWhisperProgressiveSnapshotApplyPlan`, `snapWhisperGeneratedSubtitleEdgesToCutBoundaries`, `whisperProgressiveCutBoundarySnapThresholdFrames`, publish/plan/log path)
- ios/TaptionTests/UI/ContentViewModelTests+WhisperProgressive.swift (`whisperProgressiveCutBoundarySnapAlignsGeneratedEdgesAndPreservesProtectedRows`, source-shape guard test)
- ios/Taption/UX/Release/SubtitleBoundarySnapping.swift (`TimelineCutBoundaryCandidateStore`, `nearestCandidate`, `.exact`/`.detected` kinds)
- docs/planning_queue/ACTION_ITEMS.md (item 8, Group C, `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` evidence #6/#7, validation gate, distribution)

결론:
- exact-only boundary authority와 protected-row preservation은 코드/테스트상 정확하다. Snapping은 `$0.kind == .exact` 후보만 rebuild하여 사용하고(detected 제외), protected row는 snap 대상에서 빠져 owner timing(7.0/8.0)을 그대로 유지하며, snap 후 protected 범위와 겹치는 generated row는 drop된다. `cut_boundary_edge_alignment_policy = "generated_rows_exact_cut_only"` 로그 문구도 실제 동작과 일치한다.
- **ACTION_ITEMS는 overclaim 없음.** 증거 #7과 remaining-action 6의 하위 불릿이 "Focused source/runtime tests + generic build pass"로만 한정하고 "detected/provisional cut policy, ruler handles, connected-iPad visual proof remain open", "keep device proof ... open"을 명시한다. device proof/detected-boundary proof를 닫았다고 주장하지 않는다.
- 다만 false-confidence 관점에서 2건(+1 관찰)이 남는다: (1) fps 검증이 30fps 한 케이스뿐이라 ACTION_ITEMS 자체 gate(#2, 59.94fps drift)와 어긋나고, (2) `cut_boundary_snapped_edge_count`가 drop된 row까지 세어 published 타임라인에 적용된 edge 수를 과대표시할 수 있다.

findings:
1. [frame/fps 커버리지 — medium] Snap slice의 프레임 변환은 `FrameClockSync.frame(for:fps:)`/`normalizeFPS(fps)`에 의존하지만, 유일한 alignment 테스트(`whisperProgressiveCutBoundarySnapAligns...`)가 fps=30, 정수 프레임 경계(60/150)만 사용한다. ACTION_ITEMS validation gate #2가 명시적으로 "non-30-fps clip such as 59.94 fps to block 2x drift"를 요구하는데, 이 slice에는 비정수 fps snap 회귀가 없다. → "exact cut" 정렬이 실제로는 30fps에서만 입증됨. 로그 policy 문구가 fps 무관하게 exact처럼 읽힐 위험.
2. [diagnostic 정확도 — medium] `snappedEdgeCount`는 `snapWhisperGeneratedSubtitleEdgesToCutBoundaries` 내부에서 **모든** generated segment에 대해 합산된 뒤 반환되고, 그 후 `visibleGeneratedSegments` 필터(protected-overlap drop)가 적용된다. 즉 snap된 뒤 protected 겹침으로 제거되는 row의 edge도 `cut_boundary_snapped_edge_count`에 포함되어, `plan.merged`(실제 published)에 반영되지 않은 edge를 카운트할 수 있다. 현재 단일 테스트는 drop된 row가 snap되지 않아 우연히 2==2로 맞아 이 괴리를 가린다. published row 기준 카운트가 아니라는 점이 로그 소비자에게 오해를 줄 수 있음.

defer:
- [low/관찰] Snapping은 segment별 독립 처리로 인접 generated row 간 monotonicity(비겹침)를 보장하지 않는다. threshold(≈6~9 frame)로 인해 두 인접 row가 같은/근접 exact 경계로 snap되면 경계에서 정확히 맞닿는 정상 케이스가 대부분이나, 입력이 촘촘할 때 1프레임 교차 가능성이 이론상 존재. 테스트는 단일 generated row만 검증. 실제 발생 가능성은 낮아 device/multi-row 회귀로 미룸.
- [관찰] Snap이 edge를 확장시켜 이전엔 안 겹치던 generated row가 protected 범위와 새로 겹쳐 drop될 수 있음. protected 우선 정책상 수용 가능하나, "snap 때문에 사라지는 row" 동작은 device UX proof에서 한 번 눈으로 확인 권장.

덱스 확인 포인트:
1. Frame/fps: 59.94fps(또는 비정수 fps) 한 케이스에 대한 snap alignment focused test를 추가할지, 아니면 connected-iPad frame-semantics proof로 커버할지 결정. 현재 ACTION_ITEMS gate #2가 요구하므로 slice가 gate를 충족했다고 읽히지 않도록 유지 필요.
2. Diagnostic: `cut_boundary_snapped_edge_count`를 (a) published/visible row 기준으로 재계산할지, (b) 로그 필드명을 "candidate 기준"임이 드러나게 둘지 결정. 현행 카운트가 published edge 수라고 가정하는 후속 proof/집계가 있으면 어긋남.
3. exact-only 권위·protected preservation·ACTION_ITEMS 문구는 채택 가능(overclaim 없음). detected/provisional 및 device proof는 문서대로 open 유지가 맞음 — 이번 slice로 닫지 말 것.

(dirty worktree 보존, 파일 미수정, app-facing string 변경 없음. release/commit/push 판단 없음.)
