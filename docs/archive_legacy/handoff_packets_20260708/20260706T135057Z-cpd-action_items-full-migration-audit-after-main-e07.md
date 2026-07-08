DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T135057Z-cpd
TIMESTAMP=2026-07-06T13:53:48Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T135057Z-cpd.json

역할: 크피디 (KPD, bounded read/search audit only — no edits)
범위: ACTION_ITEMS full migration audit after main e07f8ee0a

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (1–1051 전체)
- docs/planning_queue/complete_action_item.md (header/format + 2026-07-06 section)
- docs/validation_evidence/live_action_item_gates_20260706.json (1–1647 전체)
- docs/quality_validation/test_result.md (1–685, current snapshot)
- docs/workflow_operations/HANDOFF.md (전체)

---

## 결론 (conclusion first)

**11개 live item 중 complete_action_item.md로 통째로 옮길 수 있는 항목은 0개다.**
Live gate JSON이 이를 확정한다: `accepted_count: 0`, `ready_for_device_proof_count: 0`, `safely_blocked_count: 11`, `status: "blocked_external_gates"` (line 1640–1643). 11개 전부 `accepted:false` / `status:"blocked"` / `safely_blocked:true`.

따라서 "완료 이관"은 **item 단위가 아니라 sub-bullet 단위**로만 가능하다. Item 1–5는 이미 complete/HANDOFF에 중복 기록된 **완료 서브게이트(C-series, slice-0 등)** 를 body 안에 그대로 껴안고 있어 live queue를 부풀리고 false confidence를 만든다. 이 완료 bullet들만 trim/이관하고, 각 item은 "남은 device/external/owner proof"만 남겨 live로 유지해야 한다.

동시에 **대표님 결정이 실제 blocker인 항목 6건**은 별도 owner-decision 액션아이템으로 분리하는 것이 owner goal에 맞다 (특히 item 7, 10과 item 6/8/9/11의 결정 부분).

---

## findings

### 1) 11개 live item 분류

| # | id | 분류 | 근거 (line) |
|---|----|------|-----|
| 1 | nle-render-engine-restructure-retained-surfaces | **keep live: implementation** (active 1/11) | ACTION_ITEMS 58, 107; JSON 86–98 blocked on `slice1_connected_ipad_go_no_go_proof_missing`, `retained_surface_migration_not_implemented` |
| 2 | touch-latency-procreate-class-input-pipeline | **keep live: device proof** (physical UITouch만 남음) | ACTION_ITEMS 373–494; JSON 99–218, blocked `host_automation_mode_on_demand_timeout`, `physical_two_finger_slice_manual_uitouch_proof_missing` |
| 3 | ipad-keyboard-spurious-popup-stuck-dismissal | **keep live: device proof** (source fix 완료, owner-session repro만 남음) | ACTION_ITEMS 549–662; JSON 220–252, blocked `affected_owner_session_taption_log_missing` |
| 4 | manual-vad-menu-and-explicit-speech-region-detection | **keep live: device proof** (source 거의 완료, 2개 visual proof만) | ACTION_ITEMS 666–765; JSON 253–285, blocked `connected_ipad_manual_vad_visual_proof_missing` |
| 5 | manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment | **keep live: implementation** (진짜 미구현: 정밀 cut 검출, ruler handle, snap, Whisper edge forcing) | ACTION_ITEMS 767–839; JSON 286–312, 4 blocked reasons |
| 6 | recognition-model-lifecycle-hardening | **split: external/device + 대표님 결정** (Medium 대체 모델 채택) | ACTION_ITEMS 841–922; JSON 313–1037, blocked `medium_manifest_accepted_download_proof_missing`, `whisper_vad_accuracy_benchmark_not_accepted` |
| 7 | app-store-closeout | **대표님 결정 / account-blocked** | ACTION_ITEMS 928–939; JSON 1038–1111, blocked "App Store Text 미생성 + account-side fields unverified" |
| 8 | nle-project-compatibility-and-multiclip-editing | **split: device proof + external** (LumaFusion/VLLO vendor 스키마) | ACTION_ITEMS 943–974; JSON 1112–1207, blocked `connected_device_multiclip_touch_proof_missing` |
| 9 | ipad-portrait-refinement-and-iphone-support | **external/device + 대표님 결정** (Release target family 변경 = product 결정, post-release) | ACTION_ITEMS 976–986; JSON 1209–1308, blocked low-end phone proof + "release target iPad-only by design" |
| 10 | high-tier-stt1-stt2-vad-ensemble | **대표님 결정 blocked** (owner enablement 부재) | ACTION_ITEMS 988–1024; JSON 1310–1423, 유일 blocked reason `owner enablement decision is not present` |
| 11 | rnnoise-audio-noise-reduction | **external/license + 대표님 결정** (model license/App Review 승인, post-release) | ACTION_ITEMS 1026–1050; JSON 1425–1633, blocked model license 미채택 + App Review/privacy 미승인 |

**already-completed sub-gates (item 내부, complete로 이관 대상):** item 1의 slice-0 전부, item 2의 C162/C164–C170·C168·C169, item 3의 source-fix 슬라이스(evidence 3–9), item 4의 progress 1–11 source 대부분, item 5의 foundation 슬라이스(evidence 4–5). 이들은 이미 complete_action_item.md 2026-07-06 섹션 및 HANDOFF에 존재.

### 2) 정확한 이동 대상 bullet (ACTION_ITEMS → complete_action_item.md)

- **Item 1 (line 63–72, blocker "0.")**: slice-0 완료 나열은 line 219 "completed slice-0 support pieces moved to complete_action_item.md"와 중복. → 완료 나열 삭제, 남길 것은 "0." 잔여 한 줄(diagnostic I/O ring-buffer follow-up, line 220–222)뿐.
- **Item 2 (line 406–482, evidence 5–12)**: C162, C164, C165, C166, C167, C168, C169, C170 = 모두 완료 simulator/build/runtime 슬라이스. → complete로 이관. Live에 남길 것: evidence 1–4 + 13(physical gate open), Remaining actions 1–9.
- **Item 3 (line 566–637, evidence 3–9)**: source fix + focused proof 슬라이스. → 완료 서술은 complete로, Live엔 "source fix pushed(dfc006497), 그러나 affected-owner-session stuck 로그/device 회귀 proof 미확보" 결론 한 줄 + Remaining actions만.
- **Item 4 (line 671–755, progress 1–11)**: manual VAD menu/preflight/runtime-remap/progress-throttle source 완료. → complete로 요약 이관. Live엔 Remaining actions 1–2(device visual proof) + owner files.
- **Item 5 (line 795–806, evidence 4–5)**: manual-VAD provisional detection foundation + persistence foundation 완료. → complete로 이관. Remaining actions 1–6은 전부 live 유지.

> ⚠️ evidence 1–2(item 2), evidence 1–2(item 3), evidence 1–3(item 5) 같은 "still-open/root-cause/blocked" bullet은 **이관 금지** — device/owner proof가 아직 열려 있음.

### 3) 대표님 확인 필요 — 별도 액션아이템 후보

| 후보 | 결정 내용 | 왜 사용자(대표님) 결정인가 | 진행 전 필요한 증거 |
|------|-----------|----------------------------|---------------------|
| A. App Store closeout (item 7) | version text 생성 + metadata/privacy/screenshots/review notes/**paid pricing tier** account UI 확정 | account/App Store Connect 로그인·결제 tier·법무성 필드 = release/account 권한, delegate 금지(cooperation.md 33–42) | JSON 1094–1101 local packet `ready_for_account_entry:true` 이미 준비됨; 대표님이 account에 입력·검증만 하면 unblock |
| B. High-tier STT2 public 노출 (item 10) | 단일모델 default → 고티어 STT2/앙상블 public 노출 승인 여부 | 유일 blocker가 "owner enablement decision" (JSON 1312–1314); 품질/라이선스/UX 방향 = owner | connected-device mitigation proof는 이미 `passed`(JSON 1355). 승인 시 target build에서 mitigation proof 재실행(actions 2) |
| C. Medium 모델 route 채택 (item 6 일부) | 현 Medium route 계속 대기 vs "acceptable 대체 Medium 모델" 채택 | 어떤 모델을 release에 넣을지 = product/license 결정 (ACTION_ITEMS 877, 905–907) | 채택 모델의 Taption-controlled manifest/checksum/byte-count + connected-iPad manifest-accepted download + post-relaunch persistence proof |
| D. iPhone release target 확장 (item 9) | Release `TARGETED_DEVICE_FAMILY` iPad-only → iPhone 포함 여부 | "release target remains iPad-only by design" (JSON 1213) = product roadmap 결정 | low-end phone connected-device 성능 proof (memory/thermal/battery/playback/Recognition), JSON 1230 현재 false |
| E. RNNoise license/App Review 승인 (item 11) | model artifact license 채택 + App Review/privacy 문구 승인 후 통합 여부 | model tarball에 별도 license 파일 부재(`license:null`, JSON 1469·1526), 법무/App Review 승인 = owner/legal | 채택된 model license 증거 + App Review/privacy 승인 + connected/low-end device proof |
| F. LumaFusion/VLLO 호환 (item 8 일부) | undocumented native project format 지원 추진 여부 | vendor 스키마/permission 필요, private bundle 합성 금지(JSON 1171·1187) = 외부 협의/owner | documented schema, vendor permission, 또는 accepted user-owned export samples |

가장 깨끗한 분리 대상은 **A(app-store-closeout)** 와 **B(high-tier STT2)** — 둘 다 구현이 아니라 순수 owner/account 결정으로 blocked.

### 4) false-confidence risks — local test/build/install에도 불구하고 live queue에서 빼면 안 되는 것

- **전역**: TestFlight `VALID`/build 120 + iPad install/launch(`01.00.59 116`)는 **배포·실행 증거일 뿐 behavior proof 아님** (AGENTS.md 82; JSON status `blocked_external_gates`). 11개 전부 `accepted:0`.
- **Item 1**: simulator screenshot parity `diff_pixel_count=0`(JSON 63–74)와 retained-spine focused test 통과는 **retained-surface 성능 완료가 아님**. `AISS_NLE_RENDER_SPINE` 기본 off, dark spine (test_result 64–68). slice-1 device 120Hz/CPU go/no-go 전까지 blocked 유지.
- **Item 2**: replay proof `failures:[]`(JSON 190–204)는 **물리 UITouch 아님** — 명시적 internal replay(`physical_counts.model_commit:0`). C164–C170 simulator frame-budget는 measurement scaffolding, iPad touch/feel closure 아님.
- **Item 3**: keyboard cleanup focused test + install/launch는 **owner-session stuck 로그를 대체하지 못함**. XCUITest runner가 body 실행 전 `Timed out while enabling automation mode`로 실패(ACTION_ITEMS 574, 624) → non-repro, proof 아님.
- **Item 4**: source/tests + **과거 copied iPad 로그**는 fresh VAD popup/overlay visual proof 아님 (JSON 279–282). 현재 iCloud fresh log 부재, direct collect `CoreDeviceError 1011`(ACTION_ITEMS 738).
- **Item 6**: relaunch proof는 Small/Large만 복원, **Medium 여전히 missing**(ACTION_ITEMS 900–907). `isRuntimeDownloadSupported`만 flip 금지(JSON 348).
- **Item 8**: local FCPXML/Taption package round-trip `passed`(JSON 1122–1160)는 **실제 Final Cut Pro import나 device multiclip touch 아님**(JSON 1201–1205). LumaFusion/VLLO는 blocked 유지.
- **Item 10**: connected-device mitigation proof `passed`(JSON 1355)라도 **public 노출은 owner 결정 필요** — device proof 통과 ≠ ship 승인.
- **Item 11**: source repo license BSD-3-Clause를 **model-artifact license 채택으로 오인 금지** — tarball에 별도 license 파일 없음(`status: license_file_absent_blocked`, JSON 1528).

### 5) proof boundary (요약)

- Local source/test/build/simulator/screenshot-diff/analyzer = **local gate proof only**.
- TestFlight/archive/export/install/launch = **delivery/execution proof only**.
- Connected-iPad **behavior/touch/visual/relaunch** proof = 별개, 11개 전부 여기서 blocked.
- account/owner/license 결정(item 7·10·11, 6·8·9 일부) = **KPD·잼민이·덱스 임의 진행 불가**, 대표님/legal 승인 필요.

---

## defer (KPD 범위 밖 — 하지 않음)

- 실제 파일 편집(ACTION_ITEMS/complete 이관, section 추가) — 덱스 wrapper·owner만.
- release/commit/push/account/App Store/pricing/license 결정 (A·E 등).
- Medium/RNNoise/STT2 모델 채택·활성화.
- device proof 실행(물리 UITouch, VAD popup visual, Medium download 등).

## 덱스 확인 포인트 (minimal patch plan, Dex-only)

1. **item 통째 이관 금지**: 11개 전부 blocked → complete로 옮기는 항목 없음. `remaining live action item count: 11` 유지.
2. **완료 sub-bullet만 trim/이관**: complete_action_item.md 2026-07-06 아래 새 하위 섹션 만들고 위 §2 목록(item1 blocker-0 완료나열, item2 C162/C164–C170·C168·C169, item3 evidence3–9, item4 progress1–11, item5 evidence4–5) 이동 후 ACTION_ITEMS에는 한 줄 포인터만 남김. **§2 경고표시(still-open bullet)는 이동 금지.**
3. **owner-decision 섹션 신설**: ACTION_ITEMS에 "## 대표님 확인 필요 (Owner Decision Queue)" 추가, §3의 A–F를 각각 {결정 내용 / 왜 owner / 진행 전 증거}로 등재. item 7·10은 사실상 이 섹션으로 성격 재분류(구현 아님).
4. **blocker 요약 갱신**: line 62–105 "Current blockers by item"에서 7·10, 그리고 6·8·9·11의 결정 부분을 "owner/account/license decision"으로 라벨링해 implementation-gated와 구분.
5. **proof boundary 라인·device-open evidence 보존**: false-confidence 방지 문구(§4) 삭제 금지.
6. 편집 후 `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted`로 `item_count`/order 재검증, `git diff --check`. (덱스 검증 몫)

주의: dirty worktree는 현재 clean(git status 기준). 이관 편집 외 무관 변경 없어야 함. 사용자에게 보이는 앱 문구는 English 유지(이 handoff 문서는 내부용).
