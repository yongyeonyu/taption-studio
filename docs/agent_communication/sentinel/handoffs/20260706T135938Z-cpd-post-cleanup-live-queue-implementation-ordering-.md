DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T135938Z-cpd
TIMESTAMP=2026-07-06T14:01:19Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T135938Z-cpd.json

역할: 크피디 (KPD)
범위: post-cleanup live queue implementation ordering audit (after `e07f8ee0a`)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `docs/agent_communication/sentinel/handoff.md`
- (참고) `git status` snapshot: M handoff.md / ACTION_ITEMS.md / complete_action_item.md, ?? 2x new KPD handoff files

결론:
- Cleanup 구조 자체는 건전하다. 11 live items가 blocked로 유지되고, owner-decision queue가 별도 섹션으로 분리됐고, completed sub-bullets는 `complete_action_item.md`로 이동됐다. Live queue는 의도적으로 직렬화(serialized)돼 있어 slice-1 이후 surface는 순서대로만 이동한다.
- 실질적 "다음 구현"은 넓게 열려 있지 않다. Item #1(`nle-render-engine-restructure`)이 active이고, spine은 이미 dark flag 뒤로 landed(commit `337cfc4da`/`f0b57f2d7`)했으므로 다음 게이트는 **구현이 아니라 device proof**다.
- Commit/push 자체는 doc-only 변경이지만, KPD 범위 밖(commit/push는 Dex 결정)이며 아래 false-confidence 리스크 4건을 먼저 닫는 것을 권한다.

findings:

(1) 다음 3 구현 레인 (우선순위 순)
1. **Slice-1 spine device proof (go/no-go 게이트)** — Dex-only.
   - 요구 증거: connected-iPad에서 zoom>1 playhead 120Hz motion(현재 C112/C148 policy가 24Hz cap), flag-on CPU <= flag-off, text-visible probe. 이게 프로그램 전체의 go/no-go다. 통과 전에는 slice-2 이하 teardown/삭제를 절대 시작하면 안 된다(`Dex 확인: slice-1 go/no-go device proof before any teardown`).
2. **Slice-0 잔여 conditional 레인 — InteractionDiagnosticsLogger ring-buffer / utility-QoS drain follow-up** — 조건부, support-reviewable.
   - blockers 0번이 "slice-0 local gates now closed"라 적었지만, slice-0 plan에는 "device proof still shows diagnostic I/O pressure면 finish"라는 **conditional live 항목이 남아 있다**. slice-1 proof가 I/O pressure를 드러내면 이게 즉시 실질 blocker가 된다. automation log schema는 바꾸지 않는 제약이 있어 file-scoped review로 안전하게 위임 가능.
3. **비-엔진 병렬 레인 — item #5 `manual-vad-cut-boundary-detection` 정밀 desktop-style cut 검출 / 지속화 기반** — 부분 support, 최종 Dex.
   - render-engine에 의존하지 않는 유일하게 실구현 가능한 트랙이다(item #6 Recognition Medium은 owner-decision, #7 app-store는 owner-account 차단). desktop parity 알고리즘 어댑트/persistence 확장은 진행 가능하나 ruler UI·snapping은 protected files(`TimelineRulerView`, `SubtitleBoundarySnapping`)를 건드리므로 최종 patch는 Dex가 잡아야 한다.
   - 주의: touch-latency(item #2) 물리 UITouch proof는 구조적으로 render-engine slice-6 gesture 캡처로 **의도적으로 커플링**돼 있으므로 별도 병렬 레인으로 세우지 말 것.

(2) support-safe vs Dex-only
- Dex-only: slice-1 go/no-go device proof, 모든 surface deletion(2회 연속 device pass 후), gate-profile fork 승인, protected timeline files 최종 patch(item#1 owner-grant도 `Dex owner: entire item`), commit/push.
- Support-safe(위임 가능): dense-subtitle aggregation의 desktop parity audit(`ai_subtitle_studio/ui/timeline/paint_passes.py`), scene builder/test plan 초안, analyzer/scripts gate profile 초안, aggregate threshold·model-mutation boundary file-scoped review, fullscreen device-proof 체크리스트, cut-boundary desktop 알고리즘 parity audit. (엔진 배분 힌트가 item#1 slice-5에 이미 명시됨: 보조1~3 + 크PD review.)

(3) commit/push 지금 하면 false-confidence 리스크
1. **untracked 2개 handoff 파일 미포함 위험 (高)**: `handoff.md`(M)가 새 파일 `20260706T135054Z-...`, `20260706T135057Z-...`를 "Latest/Previous KPD Handoff"로 가리키는데 두 파일은 `??`(untracked)다. tracked 파일만 커밋/push하면 push 후 dangling 포인터가 된다. → 같은 커밋에 두 handoff 파일을 반드시 `git add` 포함.
2. **버전 skew (中)**: `ACTION_ITEMS.md`는 latest checkpoint `01.00.63 (120)`인데 `AGENTS.md` 스냅샷은 `01.00.59 (116)`로 남아 있다. AGENTS.md 하나로 부트스트랩하는 새 채팅은 잘못된 checkpoint를 복구한다(단일 부트스트랩 문서 원칙과 충돌). connected-iPad install/launch truth는 여전히 116이라 120은 TestFlight-only인 점까지 AGENTS.md에 반영 필요.
3. **"slice-0 local gates now closed" 과대표현 (中)**: slice-0에 device-proof-conditional 잔여 항목(diagnostics I/O drain)이 남아 있는데 blockers 0번이 "closed"로 단정한다. slice-1 proof가 I/O pressure를 보이면 "closed"를 되돌려야 한다. → "local gates closed except device-conditional diagnostics drain"으로 완화 권장.
4. **blocker 인덱스 0-based vs order 1-based (低, 가독성)**: `Current blockers by item` 0~10 과 `order` 1~11 이 한 칸씩 어긋나(blocker N = order N+1). 데이터 오류는 아니지만 리더가 blocker #7(NLE compat)을 order #7(app-store)로 오인할 수 있다. 헤더에 "(0-based, maps to order+1)" 주석 한 줄 권장.

defer:
- complete_action_item.md로 이동된 sub-bullet들이 live blocker의 증거 포인터를 잃지 않았는지의 라인별 대조는 이번 read-only 범위에서 하지 않았다(요청이 "conceptual review, avoid re-reading huge reports"). 필요하면 별도 좁은 diff-audit slice로 지시 바람.
- slice-1 device proof 수치 검증, 실제 build/install, 어떤 flag가 launch-resolved인지의 코드 확인은 Dex device 레인.

덱스 확인 포인트:
- 커밋 전 `git add`에 신규 2개 handoff 파일 포함 여부 확인(리스크 #1).
- AGENTS.md checkpoint를 `01.00.63 (120)` TestFlight / `01.00.59 (116)` device로 동기화할지 결정(리스크 #2).
- slice-0 "closed" 문구를 device-conditional 잔여와 함께 완화할지 판정(리스크 #3).
- 다음 실행을 slice-1 device proof(Dex-only)로 고정하고, 병렬 support 위임은 dense-aggregation parity audit / cut-boundary parity audit로만 열지 승인.

(파일은 수정하지 않았고 dirty worktree는 보존했습니다. 이 결과는 advisory이며 Dex wrapper가 물리 handoff 파일로 저장합니다.)
