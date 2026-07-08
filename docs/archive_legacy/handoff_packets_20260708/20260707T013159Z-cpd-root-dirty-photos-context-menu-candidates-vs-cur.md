DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T013159Z-cpd
TIMESTAMP=2026-07-07T01:37:19Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T013159Z-cpd.json

역할: 크피디
범위: root dirty Photos/context-menu candidates vs current main (`/tmp/taption-project-open-next`)
검토 방식: Read-only. 두 트리 대조 + 콜사이트 역추적. Jammini/Antigravity 미사용. dirty worktree 보존.

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- `/tmp/taption-project-open-next/docs/planning_queue/ACTION_ITEMS.md` (Group D, 739–869행)
- analyze_photos_project_reopen_log.py (root dirty + /tmp clean 양쪽), test_analyze_photos_project_reopen_log.py (root)
- ContentViewModel+NLEMulticlip.swift (2170–2230, 2610–2680), ContentViewModel+ProjectImports.swift (sourceURL/deleteSubtitleRow), ContentViewModel+SubtitleSegmentEdit.swift 161–190
- SubtitleEditorRowView.swift, SubtitleEditorRowComponents.swift(478–507), SubtitleEditorPanelView.swift(200–247), EditorCanvasView+Widgets.swift:398, EditorCanvasView+Actions.swift 855–928, AppUIStrings+Help.swift 23–25, ContentView.swift 484

---

## 결론 (한 줄 우선)
- **Context-menu 후보는 콜사이트가 전부 연결되어 있고 문자열도 English라 채택 가능**하나, focused test 0건 + delete가 즉시/무확인 destructive라 unit+device proof가 남아 있다.
- **Photos analyzer 후보(recovered_project_level_fallback / early skip-recovery)는 Swift emit과 연결되어 있어 로직상 안전**하나, 최대 리스크는 **root dirty analyzer가 clean main의 stale-trace(app_launched) 필터와 not_observed 로직을 갖고 있지 않다**는 점 — 파일 통째 커밋 시 clean main의 follow-up #1을 회귀시키는 **concurrent-worktree false-confidence 위험**이 가장 크다.

---

## findings

### F1 (최우선) — analyzer.py / 테스트 divergence: 파일 통째 병합 금지
- clean `/tmp` main: `APP_LAUNCH_EVENTS=("app_launched",)` + `--latest-trace` stale-trace 필터(select_events 5-tuple) + `classify_project_reopen`의 `not_observed`/`no_current_project_reopen_attempt` early-return **있음**, 대신 `recovered_project_level_fallback`·skip-recovery **없음**.
- root dirty: `recovered_project_level_fallback`(successful_status L363–372, reattach 특례 L522–527) + early skip-recovery(L550–562) **있음**, 대신 `app_launched` stale 필터·`not_observed` **없음**. 테스트도 `app_launched` 참조 0건.
- 두 트리는 선형 진행이 아니라 follow-up #1(#stale)과 #2(#fallback)로 **분기**. root dirty를 그대로 커밋/replace 하면 clean main의 stale-trace 필터·`not_observed`(ACTION_ITEMS proof gate의 `blocked_no_current_reopen_attempt`)와 그 테스트가 소실됨.
- 근거: dirty와 clean 양쪽 원문 대조 확인. 어느 커밋이 최신인지는 read-only라 단정 불가하나, **integration target = current clean main + 후보 재적용(union)** 방향이어야 한다.

### F2 — recovered_project_level_fallback: 콜사이트 연결 확인, 로직 안전 (수정채택)
- Swift emit 확인: `ContentViewModel+NLEMulticlip.swift:2198–2204`가 `projectLevelFallbackAttachedCount > 0`일 때만 `"recovered_project_level_fallback"` status를 `nle_photo_library_runtime_reattachment_completed`에 emit. analyzer의 `successful_status`/`classify_failure` 특례와 문자열 정합.
- false-confidence 방어: `player_ready`는 여전히 `item_status ∈ {ready_to_play,…}`를 독립적으로 요구(L375–383)하므로, reattach 실패를 fallback으로 가려도 chain은 실제 player-ready 없이는 pass 불가 → analyzer 단독으로는 false-pass 안 남.
- 수정 포인트: analyzer가 이 status를 accept한다는 것 ≠ reopen closure. ACTION_ITEMS Group D proof gate(BMW iX3 연결 iPad 재오픈, `run_photos_project_reopen_log_gate.sh` = `passed_multiclip_nle_ready`)를 별도로 요구.

### F3 — early missing-runtime skip-recovery: line_number 정렬 취약 (수정채택)
- L555–560: `completed_after_skip.line_number > skipped.line_number`로 "skip 뒤 성공 rebuild"를 판정. 그러나 `first_event`는 **timestamp** 기준 최초 이벤트를 반환하고, `--log`는 multi-file(append) 지원. skip과 completed가 **다른 로그 파일**에서 오면 line_number 비교가 무의미(파일 A L5 vs 파일 B L100 → 오판 가능).
- Swift 정합은 OK: `nle_multisource_composition_rebuild_skipped` + `status="missing_runtime_asset"`는 실제로 restore/reattach 이전 early skip으로 emit(NLEMulticlip 2663–2676), analyzer 주석 가정과 일치.
- 수정 제안: 정렬 기준을 `timestamp_ms`로(동일 `source_path` 내에서만 line_number fallback), multi-`--log` 회귀 테스트 1건 추가.

### F4 — context-menu 콜사이트: 완전 연결 (채택)
- 체인 확인: `SubtitleEditorRowContextMenuModifier`(RowComponents 487–504) → `SubtitleEditorRowView`(43/80/187) → `SubtitleEditorPanelView`(40/246 `onSegmentContextAction`) → `EditorCanvasView+Widgets.swift:398 handleSubtitleEditorRowContextAction` → `EditorCanvasView+Actions.swift:858`에서 3 액션 모두 실동작 디스패치. no-op 기본값이지만 panel~widgets에서 실제 핸들러 주입됨(초기 우려였던 default no-op 미연결 아님).
- 문자열 English 확인: "Split at playhead" / "Add marker" / "Delete subtitle" (AppUIStrings+Help 23–25).

### F5 — keyboard/text-edit 충돌 가드: 존재 (채택)
- Modifier가 `segment.isGap || isEditingText`면 contextMenu 미부착(RowComponents 484–486). 편집 중/gap row에서 키보드·selection과 경합하지 않음. 설계 의도대로.

### F6 — split/addMarker/delete 완성도 (채택, 단 proof 필요)
- split: playhead가 segment 내부면 playhead, 아니면 midpoint fallback → `requestSubtitleSplit`이 `pendingSubtitleSplitDraft`를 **arm(프리뷰)** 함. 즉시 컷이 아니라 기존 split-preview UX와 동일 흐름(정상, 단 "즉시 잘림" 아님).
- addMarker: segment.start frame으로 `onAddMarkerAtFrame` → `model.addMarker(atFrame:)`(연결 확인).
- delete: `onDeleteSubtitleRow(segment.id)` 직접 호출. `deleteSubtitleRow(for:)`(SubtitleSegmentEdit 161)는 **id 기반 self-contained**라 selection 비의존 → 대상 오삭제 위험 없음. 단 **즉시·무확인 destructive**이며 `TimelineRippleEditPolicy.usesRippleOnDelete` on이면 ripple 삭제까지 수행. undo 복원/리플 동작을 device로 확인 필요.

### F7 — context-menu focused test 0건 (test-coverage gap)
- `TaptionTests`에서 `handleSubtitleEditorRowContextAction`/`SubtitleEditorRowContextAction`/`segmentContextMenu` 참조 0건. 현재 wiring 검증이 전적으로 device에 의존.

---

## defer (보류)
- **sourceURL healing**: 별도 "heal" 심볼은 없음. 실체는 `attachProjectLevelPhotoAssetAfterReattachFailure`(NLEMulticlip 2217~)의 project-level identifier fan-out이며 이게 F2 status의 근원. per-clip 실패 후 project-level asset load→composition rebuild 스케줄→`nle_multisource_player_ready` 도달 여부는 **소스만으로 closure 불가** → ACTION_ITEMS Group D 연결-iPad proof까지 보류.
- Metal/retained 등 무관 항목: 범위 밖, 미검토.

---

## 덱스 확인 포인트
1. **[병합 방향]** analyzer.py + 테스트는 clean main 위에 F2/F3 후보를 **재적용(union)**. dirty 파일 통째 replace 시 clean main의 `app_launched` stale-trace 필터·`not_observed`/`no_current_project_reopen_attempt`와 그 테스트가 회귀함. 병합 후 `python3 -m unittest ios/Scripts/test_analyze_photos_project_reopen_log.py`가 **양쪽 테스트(fallback + stale-trace)** 모두 green인지 확인.
2. **[F3]** skip-recovery 정렬을 `line_number`→`timestamp_ms`로 교체 여부 결정 + multi-`--log` 케이스 테스트 추가.
3. **[proof 분리]**
   - build/install proof: `onContextAction` default 값 유지로 API 후방호환 → generic iOS build 컴파일만 확인. (UX와 섞지 말 것)
   - UX/log proof(별개): (a) 연결 iPad BMW iX3 album 프로젝트 재오픈 → `run_photos_project_reopen_log_gate.sh` = `passed_multiclip_nle_ready` 동일-trace `ready_to_play`; (b) 자막 에디터 row long-press → split-preview arm / marker@start / delete(무확인·ripple·undo) 실기기 관찰.
4. **[F7]** context-menu 액션 디스패치(split draft armed, addMarker frame, delete-by-id)에 대한 focused unit test 1건을 device 이전에 추가할지 결정.
5. **[F6-delete]** 즉시·무확인 destructive delete가 owner 의도한 UX인지(프리뷰/확인 불요) 확인 — split은 arm, delete는 즉시로 비대칭.
