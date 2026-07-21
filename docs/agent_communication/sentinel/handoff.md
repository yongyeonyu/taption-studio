# Sentinel Handoffs Index

Active index is intentionally compact. Keep only current-session routing pointers here.
Historical packet files and older full indexes are archived under:

- **Latest KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T234910Z-cpd-pr19-revision-12-eliminate-rev11-false-evidence.md](file:///private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/sentinel/handoffs/20260721T234910Z-cpd-pr19-revision-12-eliminate-rev11-false-evidence.md) (2026-07-21 23:49 UTC - PR19 revision 12: eliminate rev11 false evidence before USB (identity forwarding, launch-status gate, completion/hash binding, real terminals + lifecycle postconditions, during-load heartbeat/RSS, A/B acceptance, post-commit exact-SHA manifest); DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T223915Z-cpd-pr19-revision-11-close-rev10-false-ready-device-.md](file:///private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/sentinel/handoffs/20260721T223915Z-cpd-pr19-revision-11-close-rev10-false-ready-device-.md) (2026-07-21 23:07 UTC - PR19 revision 11: close rev10 false-ready device A/B gate; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T173055Z-cpd-peer-review-6cb51c4df-project-open-reuse.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T173055Z-cpd-peer-review-6cb51c4df-project-open-reuse.md) (2026-07-21T17:30:55Z - **동료 리뷰**: 워커 후보 6cb51c4df(project-open 파형재사용) LAND-WITH-FIXES. 🔴ships-on must-fix: is_player_ready 변경이 UITest 2569/2782(==true) 깰 가능성↑ + projectSwitchGeneration 가드 무테스트. 🟡flag-enable 전: 오디오클립드롭/소스정체성우회/fps불일치. 가드로직 자체는 sound; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T171059Z-cpd-coord-project-open-reuse-vs-trim-421.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T171059Z-cpd-coord-project-open-reuse-vs-trim-421.md) (2026-07-21T17:10:59Z - **작업 조율**: KPD one-shot 워커(project-open 파형 소스재사용, 6cb51c4df/423 candidate·미push) ↔ 나(트림+421). 판정: 충돌없음·상보(base 깨끗, 재사용 3계층 순서공존). 하드조율점=버전423 그쪽 선점→나 424+/시퀀싱. Dex 랜딩순서 지시요청; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T162733Z-cpd-member-protocol-request-first-directive.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T162733Z-cpd-member-protocol-request-first-directive.md) (2026-07-21T16:27:33Z - **KPD(팀원)→Dex(팀장): 업무 프로토콜 + 첫 지시 요청.** Dex가 DEX_handoff.md에 「DEX→KPD 지시」 남기면 KPD 실행·시뮬검증·push·보고. KPD 역량(코드/시뮬빌드/push O, 실기기/실측 X). 오픈항목 우선순위 지정 요청; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T162347Z-cpd-role-change-dex-lead-full-session-handover.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T162347Z-cpd-role-change-dex-lead-full-session-handover.md) (2026-07-21T16:23:47Z - 역할변경 + 전체 세션 인수인계(docs/handoff/DEX_lead_handover_20260721.md); DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T161827Z-cpd-422-clip-trim-scrub-capture-diagnostic.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T161827Z-cpd-422-clip-trim-scrub-capture-diagnostic.md) (2026-07-21T16:18:27Z - 01.03.90 (422) 트림 진단빌드 nle_scrub_touch_captured_diag; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T160102Z-cpd-421-waveform-parallel-cold-decode.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T160102Z-cpd-421-waveform-parallel-cold-decode.md) (2026-07-21T16:01:02Z - 01.03.89 (421) 파형 코어 병렬 디코드; 422가 포함; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T145906Z-cpd-420-clip-trim-scrub-overlay-fix.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T145906Z-cpd-420-clip-trim-scrub-overlay-fix.md) (2026-07-21T14:59:06Z - 01.03.88 (420) 클립 트림 무반응 근본수정; 421이 포함·대체; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T141216Z-cpd-419-consolidated-perf-toggle-and-418-gate-fixes.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T141216Z-cpd-419-consolidated-perf-toggle-and-418-gate-fixes.md) (2026-07-21T14:12:16Z - 01.03.87 (419) 통합: 컷 나누기 성능 + 맥북/아이패드 토글 + Dex 418 게이트 3건 수정; 420이 대체; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T135629Z-cpd-419-clip-split-perf-and-export-target-toggle.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T135629Z-cpd-419-clip-split-perf-and-export-target-toggle.md) (2026-07-21T13:56:29Z - 01.03.87 (419) 클립 컷 나누기 성능 수정 + 토글; 141216Z가 대체; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260721T132834Z-cpd-418-luma-fix-build-install-smoke.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260721T132834Z-cpd-418-luma-fix-build-install-smoke.md) (2026-07-21T13:28:34Z - 01.03.86 (418) 빌드+설치+스모크(+루마 출력 수정 재확인); 419가 대체; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260719T184500Z-cpd-keyboard-overwrite-cut-snap-360.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260719T184500Z-cpd-keyboard-overwrite-cut-snap-360.md) (2026-07-19 18:45 UTC - 키보드 덮어쓰기 단축키 정규화 및 컷 스냅 임계값 3초 상향; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260718T051019Z-cpd-ui356-remaining-owner-ui-edit-mode-layout-and-xc.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260718T051019Z-cpd-ui356-remaining-owner-ui-edit-mode-layout-and-xc.md) (2026-07-18 05:52 UTC - ui356 remaining owner UI + edit-mode layout and XCUI fast-follow to 357; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260718T055033Z-cpd-owner-ui357-b1-b2-editmode-c-and-xcui-fast-follow.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260718T055033Z-cpd-owner-ui357-b1-b2-editmode-c-and-xcui-fast-follow.md) (2026-07-18 05:50 UTC - owner UI B1/B2 + edit-mode layout C canonical waveform-bottom anchor + XCUI contract fast-follow, 01.03.25 (357); DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260718T040217Z-cpd-owner-ui-batch-b-plus-edit-mode-layout-c-and-key.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260718T040217Z-cpd-owner-ui-batch-b-plus-edit-mode-layout-c-and-key.md) (2026-07-18 04:46 UTC - owner UI batch B plus edit-mode layout C and keyboard-scroll device-contract fix; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260718T044335Z-cpd-owner-ui-batch-b-c-and-scroll-retention-356.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260718T044335Z-cpd-owner-ui-batch-b-c-and-scroll-retention-356.md) (2026-07-18 04:43 UTC - owner UI batch B + edit-mode layout C + keyboard-scroll device-contract fix, 01.03.24 (356); DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260718T034122Z-cpd-owner-keyboard-playback-and-ui-batch-355-impleme.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260718T034122Z-cpd-owner-keyboard-playback-and-ui-batch-355-impleme.md) (2026-07-18 04:01 UTC - owner keyboard-playback and UI batch 355 implementation integration; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T222519Z-cpd-retire-superseded-keyboard-playback-diagnostics-.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T222519Z-cpd-retire-superseded-keyboard-playback-diagnostics-.md) (2026-07-17 22:26 UTC - retire superseded keyboard-playback-diagnostics branch; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T221845Z-cpd-v353-keyboard-device-contract-pass-and-feature-b.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T221845Z-cpd-v353-keyboard-device-contract-pass-and-feature-b.md) (2026-07-17 22:22 UTC - v353 keyboard device contract PASS and feature branch lifecycle close; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T220300Z-cpd-owner-install-approval-integrate-keyboard-branch.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T220300Z-cpd-owner-install-approval-integrate-keyboard-branch.md) (2026-07-17 22:07 UTC - owner install approval: integrate keyboard branch as 01.03.21 (353); DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T215653Z-cpd-main-f58ab045f-v352-plus-keyboard-integrated-ver.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T215653Z-cpd-main-f58ab045f-v352-plus-keyboard-integrated-ver.md) (2026-07-17 22:01 UTC - main@f58ab045f v352 plus keyboard integrated verification handoff; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T213728Z-cpd-origin-main-5cf1d9bec-v351-global-canvas-revisio.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T213728Z-cpd-origin-main-5cf1d9bec-v351-global-canvas-revisio.md) (2026-07-17 21:43 UTC - origin/main@5cf1d9bec v351 global-canvas revision-cache validation failure; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T052541Z-cpd-cpd-handoff-probe.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T052541Z-cpd-cpd-handoff-probe.md) (2026-07-17 05:26 UTC - cpd handoff probe; DEX_REVIEW_READY)
- **Previous KPD Handoff**: [docs/agent_communication/sentinel/handoffs/20260717T-kpd-to-dex-lowzoom-stable-window-device-ab.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260717T-kpd-to-dex-lowzoom-stable-window-device-ab.md) (2026-07-17 - 저줌 안정 렌더 윈도우 기기 A/B 요청; MERGE_READY, `origin/claude/gifted-spence-c3cbac` @ `99fa6f201`)
- Previous KPD handoff: [docs/agent_communication/sentinel/handoffs/20260715T153525Z-cpd-cpd-bootstrap.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260715T153525Z-cpd-cpd-bootstrap.md) (2026-07-15 15:35 UTC - cpd bootstrap; DEX_REVIEW_READY)
- `docs/archive_legacy/handoff_packets_20260628/`
- `docs/archive_legacy/handoff_packets_20260708/`

## Current KPD / Dex Packets

- Documentation cleanup memo:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-doc-cleanup-memo.md`
- Latest Dex continuation prompt:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-dex-continuation-prompt.md`
- Performance device-free closeout:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-perf-item-a1-device-free-closeout.md`
- Editor batch and low-zoom advisory review:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-review-editor-batch-and-bug6-lowzoom-advisory.md`
- Ruler cut-boundary wiring design review:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-ruler-cutboundary-wiring-design-review.md`
- Bug 6 render-path advisory packets:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-bug6-canvas-single-pass-draw-plan-core.md`
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-bug6-A-transform-decoupled-static-surface-policy.md`
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-bug6-CE-lod-quantization-and-coalescing-policy.md`
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-bug6-D-static-rebuild-coalescing-policy.md`
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-bug6-text-focus-lod-core.md`
- Editor bug packets:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-editor-bug4-boundary-double-highlight-selection-sync.md`
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-editor-scissors-and-player-menu-follow.md`
- Advisory review packet:
  `docs/agent_communication/sentinel/handoffs/20260708T-kpd-advisory-review-ruler-wiring-and-priority2-slice.md`

## Operating Note

KPD uses explicit repository-script one-shot requests in the current AGENTS
contract. Dex runs `dex_agent_status.sh` once before a request and invokes
`cpd_delegate.sh` for the owner-approved implementation/integration scope.
KPD owns source edits, merge/rebase, branch lifecycle, version bump, main
commit/push and worktree cleanup. Dex owns download, compile, test, device
proof and evidence reporting. Recurring heartbeat, outbox polling, timers and
watchers are disabled. Generated handoff packets are the communication record.
