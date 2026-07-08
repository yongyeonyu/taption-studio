DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T054411Z-cpd
TIMESTAMP=2026-07-07T05:46:58Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T054411Z-cpd.json

역할: 크피디
범위: KPD executor assignment for ACTION_ITEMS nle-render-engine-restructure-retained-surfaces / full structural overhaul Lane A+B — KPD_LANE_CLAIM only (no source/doc edits; dirty worktree 없음/보존 확인; Jammini/Antigravity 미사용)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (Operating Rules, Current Context, Live order 1/16, Execution Grouping/Group A, `nle-render-engine-restructure-retained-surfaces` body 302–655, `touch-latency…` 657–773)
- ios/Taption/UI/Release/TimelineTrackHostView.swift (slice-1 host, 1–60)
- Grep 확인: AISS_NLE_RENDER_SPINE / TimelineSnapshot / TimelineRenderClock / TimelineTrackHostView 존재 위치, VideoTimelinePanels.swift (플래그/호스트 참조 **없음**)
- 최신 slice-1 핸드오프: docs/agent_communication/sentinel/handoffs/20260706T190215Z-cpd-group-a-retained-render-spine-touch-physical-pro.md

결론 (상태 판정 먼저):
1. **Lane A slice-1 spine 은 이미 dark 로 랜딩되어 있음.** `TimelineSnapshot.swift`, `TimelineRenderClock.swift`, `TimelineTrackHostView.swift` 실존, facade 통합은 `TimelineViewportCanvas.swift`(플래그 매칭) 쪽. VideoTimelinePanels.swift 는 아직 플래그/호스트 미참조. 핸드오프 체인(134151Z spine landed dark → 142126Z proof → 143125Z facade integration → 144131Z blockers cleared)로 확인. **따라서 slice-1 을 다시 랜딩하거나 slice-2 로 점프하는 것은 부적절하다** — slice plan 은 slice-1 go/no-go device pass ×2 이후에만 다음 surface 이관을 허용한다.
2. **slice-1 의 실제 blocker 는 소스가 아니라 go/no-go 증명 게이트다.** 20260706T190215Z 핸드오프 F1: `run_nle_retained_engine_playhead_probe.sh` 가 `AISS_NLE_RENDER_SPINE=1` 단일 패스만 돌리고 flag-off 대조/`flag-on CPU ≤ flag-off` 비교가 어디에도 없어, 지금 wrapper 로는 ACTION_ITEMS 450–462 의 핵심 게이트를 기계로 증명하지 못한다. `--max-cpu-p95 80` 은 legacy 와 동일 상한이라 "개선"을 못 보인다.
3. 따라서 KPD executor 로서의 **첫 슬라이스는 slice-1 go/no-go 게이트를 닫는 harness 강화(F1)** 가 가장 레버리지가 크고, KPD 능력(read+build+python unittest, no device/commit)으로 완결 가능하다. 단 이 작업은 item Owner files 의 `ios/Scripts/* analyzer gate profiles` 범위에는 들어가지만, **본 packet 이 명시한 좁은 "Lane A render-engine files only" 열거에는 없다** → Dex scope 확인이 필요하다(아래 확인 포인트 1).

findings — **KPD_LANE_CLAIM (제안, 편집 전)**:

- 제안 첫 슬라이스 (Option A, 권장): **slice-1 retained-playhead go/no-go proof-gate 강화** — probe wrapper 에 `AISS_NLE_RENDER_SPINE=0` 짝 실행 + 두 요약 JSON 비교, analyzer 에 `flag-on CPU p95 ≤ flag-off baseline` fail-closed 게이트 추가. 추가로 F2 sample-floor(프로브 창×~120Hz 에 맞춘 `frame_input_sample_count`/render-packet floor, `layer_pool_reuse_count>0`) 상향. 전부 additive, dark, legacy 삭제/컷오버 없음.
- 제안 worktree 경로: `/Users/u_mo_c/Documents/taption-worktrees/kpd-nle-render-spine` (main 트리 밖 sibling → Dex 의 uncommitted 트리 절대 미접촉). **생성은 Dex 가 수행**(HANDOFF_CONTRACT #1: KPD 는 Bash/파일생성 owner 아님). 제안 명령:
  `git -C /Users/u_mo_c/Documents/taption worktree add /Users/u_mo_c/Documents/taption-worktrees/kpd-nle-render-spine -b kpd/nle-render-spine-slice1-proof-gate`
- 제안 branch: `kpd/nle-render-spine-slice1-proof-gate`
- exact file list (Option A):
  - `ios/Scripts/run_nle_retained_engine_playhead_probe.sh` (flag-off 짝 패스 + 요약 캡처)
  - `ios/Scripts/analyze_nle_perceived_delay.py` (retained-engine-v1 프로파일에 `--baseline-summary` + CPU-p95 delta 게이트)
  - `ios/Scripts/test_analyze_nle_perceived_delay.py` (신규 delta 게이트 테스트)
  - `ios/Scripts/test_run_nle_retained_engine_playhead_probe.py` (paired-pass 구조 테스트)
- 명시적 제외 (이번 슬라이스 미접촉):
  - 모든 Lane A 런타임 파일: TimelineRenderClock/TimelineTrackHostView/TimelineSnapshot/TimelineViewportCanvas/SubtitleFrameTrackView/TimelineRulerView/WaveformPanelView (harness-only 슬라이스라 코드변경 불필요)
  - VideoTimelinePanels.swift (이번엔 flag-branch 한 줄도 불필요)
  - Lane B 전부 — 특히 Dex in-flight `ContentViewModel+MediaOpen` / `+Waveform` / `+WhisperProgressiveRecognition` / `+NLEMulticlip`
  - Group C(VAD cut)/D(project-open·Photos)/E(staged trim) owner 파일, Whisper edge 파일
  - legacy 삭제·cutover 없음 (dark-only)
- proof plan:
  - KPD 실행 가능: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py ios/Scripts/test_run_nle_retained_engine_playhead_probe.py` 통과, wrapper 구조 dry 확인, `git diff --stat` 이 claimed lane 밖 파일 0.
  - Dex 전담 (KPD 불가): connected-iPad paired flag-off/flag-on device proof(zoom>1 120Hz playhead, flag-on CPU p95 ≤ flag-off), main commit/push, 최종 통합. KPD 는 device/commit/push 수행하지 않음.
- Option B (Dex 가 "Lane A 파일 안에만 머물라" 하면 대안): slice-1 spine 내부 계측만 강화 — `TimelineRenderClock.swift` + `TimelineTrackHostView.swift` 에 per-frame alloc-zero signpost / `layer_pool_reuse_count` 카운터 추가(F2 지원), XCTMemoryMetric zero-growth 테스트. 이건 packet 의 Lane A 파일 열거 안이라 scope 확장 없이 진행 가능하나, go/no-go 게이트 자체(F1)는 여전히 열려 있어 Dex 가 harness 를 별도로 채워야 함.

defer (이번 claim 범위 밖):
- slice 2–8(waveform/ruler/mini-map tile layers, subtitle-track pooled CALayer, input 6a, fan-out teardown, Metal phase-3) — slice-1 device pass ×2 전이라 defer.
- Lane B strangler-fig 첫 도메인(export/markers/undo 등 quiet extension) 분해 — Lane A first 시퀀싱 및 Dex coordination window 전이라 defer.
- `TimelineDragPreviewClock` 삭제, F3 XCUITest-synthetic provenance 마커 — device 2연속 pass / 보조1·Dex 소유권 분리 전이라 defer.

덱스 확인 포인트:
1. **Scope 조정(핵심):** 첫 슬라이스로 F1(=`ios/Scripts/*` analyzer gate profiles) 을 승인할지. 이는 item Owner files 목록에는 있으나 본 packet 의 "Lane A render-engine files only" 열거에는 없다. 승인하면 Option A, 아니면 Option B(Lane-A 파일 내부 계측)로 전환한다.
2. **Worktree/branch 확정 + 생성 주체:** 제안 경로/브랜치 수용 여부, 그리고 KPD 는 Bash 차단이므로 Dex 가 worktree 를 생성해 줄지(또는 Dex 가 다른 경로 지정할지).
3. **시퀀싱 확인:** slice-1 소스가 이미 dark 랜딩된 상태이므로, 첫 KPD 슬라이스 의도가 "slice-1 go/no-go 증명 게이트 닫기"가 맞는지 — slice-1 재랜딩/slice-2 조기 진입이 아님을 확인.
4. **소유권 충돌:** F1 Scripts/analyzer 는 AGENTS 상 Dex owner 영역이자 보조2(snapshot/FrameInput/test matrix)와 인접하다. 이 4개 Scripts 파일에 대해 보조2 와 lane 충돌이 없는지 Dex 확인.
5. KPD 는 이번 턴 편집 0, main clean/보존, device·commit·push 미수행. 슬라이스 승인 시 다음 턴에 새 KPD_LANE_CLAIM 없이 바로 구현하지 않고, 확정된 lane 으로 재확인 후 진행한다.
