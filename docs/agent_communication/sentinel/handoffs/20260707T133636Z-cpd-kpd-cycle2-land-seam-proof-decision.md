DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T133636Z-cpd
TIMESTAMP=2026-07-07T13:37:30Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T133636Z-cpd.json

Both required files read. Bash/Edit/Write are outside my delegate tool set, so I won't run git or touch the worktree — this is a draft-only consolidation of the Dex decision packet into a review pack, returned via stdout.

DEX_REVIEW_READY
역할: 크피디
범위: KPD cycle2 land/seam/proof decision
읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md

결론:
- 새 기능 착수 없이, Dex cycle2 판정을 land-readiness 순으로 정렬한 "Dex review pack"만 제출합니다. main source merge / default-on / release / device proof는 전부 Dex 소관으로 남겨둡니다.
- Land review로 바로 올릴 후보는 4건(P1 조건부 포함), 단순 채택 후보는 6건, 수정채택(docs/scoping only) 1건, HOLD 유지는 P2·STT·iP-A/iP-D·dynamic highlight·keyboard-device-proof 축입니다.
- 성능/디바이스 closure 주장은 전부 connected-iPad visual/CPU proof 전까지 보류 문구로 강제했습니다.

findings:

[Tier A — land review candidate, 조건 충족 시 Dex diff review 진행]

A1. Resize `72abe1776` — 수정채택 후보
- Gate: focused `EditorWidgetLayoutTests` + generic build.
- Framing 교정: "external-keyboard-only"라고 쓰지 말 것. 정확히는 non-landscape fallback clamp 동작임.
- Device closure: connected-iPad visual proof 필요 (미제출 시 closure 주장 금지).

A2. Double-tap centering `241921600` — 채택 후보
- Gate: focused `SubtitleEditorFocusCenteringPolicyTests` + generic build.
- Closure: connected-iPad visual proof 전까지 보류.

A3. P1 AnyView fence `c03a823df` — 수정채택 후보 (즉시 land-GO 아님)
- Scope OK: 허용 파일 5개 안, `EditorWidgetHostView.swift`는 "around EditorWidgetHostView" 범위 포함.
- 착수 필요 보강 2건 (둘 중 하나로 처리):
  (a) branch에서 duplicate same-kind spec collapse risk + equal-zIndex `.subtitleEditor`/`.videoPlayer` ordering risk를 test/source guard로 보강한 새 commit으로 재보고, 또는
  (b) 위 두 risk에 대한 명확한 invariant proof를 handoff에 첨부.
- CPU p95 / device proof 없이 성능 closure 주장 금지.

[Tier B — 단순 채택 후보, 별도 조건 없음]

B1. `b5ce16102`
B2. `ef4292838`
B3. `87a055cb4`
B4. `b95407017`
B5. `73ac4fddc`
B6. `bdcb77e07`

[Tier C — 수정채택, 범위 제한 명시]

C1. `620bc271c` — docs/scoping only.
- iPhone release config flip 아님, implementation GO 아님. 문서 범위로만 채택.

C2. Keyboard 3개 커밋 — code-side/test coverage 한정.
- real external keyboard / owner workflow device proof는 pending으로 명시. 실기기 proof 전 closure/land closure 금지.

defer (HOLD 유지, 착수 금지):

D1. P2 SFTV cache/signature skip `1f0594838` — HOLD 유지.
- `SubtitleFrameTrackView.swift`가 Group E staged trim/touch/render proof surface와 직접 겹침.
- B/C generation-token carve-out 열지 않음. A-only도 Dex가 별도 source review window 열기 전 land 금지.

D2. STT exposure seam wiring — HOLD.
- BackendCatalog readiness seam + `+Widgets`/`+Popups` edit approval 전 착수 금지.

D3. iP-A / iP-D — implementation GO 아님.
- scoping docs는 수령 가능, config/source implementation은 Dex 별도 packet 대기.

D4. Dynamic retained subtitle highlight / drag / handle sub-slice — HOLD 유지.
- retained-tile negative verdict 이후 계속 보류.

덱스 확인 포인트:
- Tier A land 순서 제안: A1 → A2 먼저(gate 단순, test+build만), 그 다음 A3(P1은 guard 보강 or invariant proof 확인 후).
- A3 처리 방식 선택: KPD가 branch에서 duplicate/equal-zIndex guard 새 commit을 만들길 원하십니까, 아니면 invariant proof handoff만 원하십니까? (KPD는 직접 source 수정 owner가 아니므로, commit 필요 시 Dex가 apply owner)
- Framing 교정(A1 non-landscape fallback clamp, C1 docs-only, C2 device-proof-pending)이 Dex 최종 보고 문구와 일치하는지 확인 요청.
- 이 pack은 coordination decision 정리이며 final diff review / integration test / build / device proof / commit / main push는 Dex/root 소관으로 남겨둠 — proof boundary 미침범 확인 요청.
