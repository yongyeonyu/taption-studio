DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T141008Z-cpd
TIMESTAMP=2026-07-06T14:12:00Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T141008Z-cpd.json

I have enough. Note: the packet-referenced `docs/nle_engine/NLE_Action.md` does not exist in the repo (only `NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md` and a `design_cut_boundary_snap_20260625.md` archive), so I flag that rather than invent from it. Here is the read-only review.

---

DEX_REVIEW_READY
역할: 크피디
범위: manual VAD desktop video-frame cut-boundary action item

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (item 4·5, blockers 3·4)
- desktop: `core/cut_boundary_ffmpeg_scene.py`, `core/cut_boundary_auto_scan.py`, `core/cut_boundary_auto_verify.py`, `core/cut_boundary_verify_strategy.py`, `core/cut_boundary_fps.py`, `core/cut_boundary_candidate_fusion.py`
- tools: `verify_cut_boundary_source_fps_scout.py`, `audit_cut_boundary_visual_window.py`, `audit_cut_boundary_frame_semantics.py`
- (부재) `docs/nle_engine/NLE_Action.md` — 존재하지 않음 (defer 참고)

결론:
**새 top-level item 불필요.** 대표님 요청("VAD 실행 시 video-frame 분석 기반 desktop cut-boundary 탐지 추가")은 이미 live item #5 `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`의 Owner request + Remaining action 1·2에 그대로 존재한다. 단, 현재 구현은 **provisional background scan**까지만 있고 "VAD 트리거 → desktop pioneer/follower 정밀 탐지" wiring은 아직 미구현이므로, item #5 안에 **concrete sub-slice 문구를 추가**하는 것을 권고한다 (신규 item 아님).

findings:

1) **기존 ACTION_ITEMS overlap**
   - item #4(blocker 3, `manual-vad-menu`): manual VAD가 provisional cut-candidate scan/merge를 이미 트리거함. item #5(blocker 4): `VideoCutBoundaryBackgroundDetector` / `TimelineCutBoundaryCandidateStore` / `cut_boundaries`·`cut_boundary_provisional_boundaries` 프로젝트 메타 / `cut_exact`·`cut_detected` 스냅 후보가 이미 존재. 즉 "VAD 시 cut-boundary finding 추가"는 **item #5 Remaining action 1이 문자 그대로 커버** → 중복 신규 항목 금지(Operating Rules 위반).
   - 실제 gap은 "precise desktop-style detection"(action 1)과 "camera-motion false-positive veto"(action 2)이며 아직 open.

2) **신규 item vs sub-slice**
   - 권고: item #5 Remaining action 1 아래에 **VAD-triggered pioneer/follower sub-slice** 한 줄 추가. 별도 item은 queue 분산 유발이라 지양. provisional scan은 preview로 유지하고 정밀 경로만 확장(기존 저장 exact/user boundary 덮어쓰기 금지 — action 1의 non-overwrite 계약 유지).

3) **Desktop algorithm anchors / semantics** (iPad 포팅 시 보존해야 할 것)
   - **2-stage pioneer→follower**: 빠른 provisional scout(`detect_ffmpeg_scene_boundaries` scene-filter / `_scan_packet_energy_rows` ffprobe packet-energy MAD threshold / `_scan_pioneer_pipe_rows` gray pixel+edge+flow) → 모든 row는 `refine_pending=True`, follower가 이동/삭제. follower = `_auto_grid_v3_manual_verify_strict`(auto_verify.py).
   - **Cut-boundary semantic**: "이전 프레임 → boundary 프레임으로의 전환". **frame이 canonical, sec은 frame/fps에서 파생**. `precise_cut_boundary_timing()` = timeline_frame 먼저 → `canonical_timeline_sec = frame/fps`. (item #5 evidence 3의 one-frame drift 방지 근거.)
   - **FPS 정확도(최우선 anchor)**: `_cut_boundary_row_fps`/`normalize_fps` — 59.94fps를 fallback 30으로 계산하면 시간 2배 밀림. row.fps → source_path probe fps 우선. iPad는 AVAsset `nominalFrameRate`/`CMTime` timescale로 source fps 확정 필요(fallback 30 금지).
   - **Strict follower 검증 계층**: gray adjacent(1f/2f) + gray window-rollback stages `[30,15,6,3,1]` → **YCrCb color-avg** 확정 → **dense optical flow motion-reject**(카메라 pan/줌을 컷으로 오탐하지 않게 veto; `_auto_dense_flow_cut_check`) → **same-scene color-similarity veto** + **brightness-trend fade protection**. rollback/forward window = `±round(fps*1.0)` 프레임 → item #5 action 2의 "local n-2…n+2 exact-frame verification"에 해당하는 refine 창.
   - **Candidate fusion**(`fuse_cut_boundary_candidate_rows`): window_sec 클러스터 + miss-probability 가중 → keep/verify 결정. **audio/VAD는 supporting only**: visual/scene/ml 없으면 `hard_cut_allowed=False`. → item #5 action 2 "audio/VAD as supporting evidence, not authority" 코드 근거.
   - **Snap priority**: verified row는 `absolute=True, locked=True`. → item #5 action 5의 `cut_exact > playhead/subtitle/VAD`, `cut_detected > VAD` 계층과 일치.

4) **정확한 doc 문구/gates 초안** (item #5 아래 삽입 제안, 앱 문구 아님 = 문서용)
   - Remaining action 1 하위 추가:
     "When the user confirms `VAD`, run a VAD-triggered pioneer→follower cut-boundary pass on video frames (not audio-only): bounded source-fps scout emits `refine_pending` provisional rows, then the strict follower (gray adjacent + window-rollback → YCrCb color-avg → dense-flow motion-reject → same-scene/fade veto) promotes only confirmed cuts to `cut_exact` (`absolute=True, locked=True`). Audio/VAD stays supporting evidence (`hard_cut_allowed=false` without visual/scene confirmation). Keep frame canonical and derive seconds as frame/fps from the real AVAsset source fps (never fallback 30) to avoid one-frame drift."
   - Gates (문서 게이트, connected-iPad proof 기준 유지):
     - go/no-go: VAD 확정 → provisional preview → follower-confirmed `cut_exact` 프레임이 desktop `audit_cut_boundary_frame_semantics.py` 규칙(frame 기준, ±1 frame 이내)과 일치.
     - camera-motion clip 1개에서 dense-flow veto로 오탐 0 (false-positive veto proof).
     - source fps ≠ 30(예: 59.94) 클립에서 timeline_sec = frame/fps 검증(2x drift 없음).
     - 기존 저장 exact/user boundary 비덮어쓰기 확인.
     - blocked 유지: threshold relaxation / STT policy change / UI 변경 없이(`audit_cut_boundary_frame_semantics.py` DEFAULT_BLOCKED_RUNTIME_CHANGES 준수).

defer:
- 패킷이 지정한 `docs/nle_engine/NLE_Action.md`는 repo에 없음. cut-boundary audit snippet은 `docs/archive_legacy/handoff_packets_20260628/design_cut_boundary_snap_20260625.md`에 있을 가능성. **덱스가 정확한 snap-priority 문구 source를 확정**해야 함(크피디는 read-only, 미열람).
- 실제 삽입 문구(index/order 갱신 포함)는 owner 파일 수정이므로 덱스 owner. 크피디는 draft만 제공.
- fps/timing 코드 포팅은 구현 slice(item #5 owner files) — 본 리뷰 범위 밖.

덱스 확인 포인트:
1. item #5에 위 sub-slice 문구를 **추가할지(권고) vs 신규 item 생성(비권고)** 최종 판정.
2. `NLE_Action.md` 부재 — 대체 source(`design_cut_boundary_snap_20260625.md`) 사용 여부 확정.
3. draft gate 문구를 `docs/planning_queue/ACTION_ITEMS.md` item #5 Remaining actions/gate에 반영 시 index·order·evidence row 정합성 검토.
4. VAD-triggered 정밀 탐지의 CPU 예산(iPad, no OpenCV/cv2 — AVAsset frame reader + Accelerate/Metal 대체) 실현성은 item #1 retained-engine 병렬 목표와 충돌 없는지 확인.
