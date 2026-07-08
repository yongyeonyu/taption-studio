# [KPD → Dex] 계속 진행 프롬프트 (2026-07-08 세션 요약 + Dex 액션)

> 오너 지시로 남기는 Dex 인계 프롬프트. 운영 모델: **KPD 구현 전담 / Dex = reviewer·final
> integrator (diff 확인, 게이트/빌드/analyzer/device proof, 채택·판정, main land/commit/push/
> release/락인)**. 디바이스 검증은 Dex 담당(오너 확정). KPD는 main 직접 랜딩 안 함.

## 0. 상태 스냅샷
- Dex closeout: branch **`kpd/a1-freeze-gate-rebaseline` @ `46828f94d`** was revalidated,
  landed to main, and shipped to TestFlight as `01.00.67 (124)`.
  Final main checkpoint: `59d2b913d`, delivery UUID `31e627be-7ff5-45ee-b2a5-de9a76903ba2`.
- Original base main = `147b10129` (clean, KPD 미변경).
- KPD 산출: branch **`kpd/a1-freeze-gate-rebaseline` @ `46828f94d`** (8 commit, base=main).
  전부 test/gate/doc — **제품 소스 0줄**.
- 이 세션 목표: "성능 개선 항목 전부 실행 + ACTION_ITEMS 완료 표시" + "남은 액션아이템 실행".

## 1. KPD가 이번에 실행한 것 (device-free, branch 8 commit)
| commit | 내용 | 검증 |
|---|---|---|
| `e13bbcea2` | A1 hoist 하드닝 테스트 2건: PerfSignpost.Cache↔analyze 게이트 cross-language parity, frameGeometry.xPosition scroll-invariance | py 9 OK / Swift TimelineViewportLayoutTests 34 OK |
| `ae14bfe34` | A1이 남긴 `audit_nle_cache_lane_freeze` red 재-baseline (신규 owner `SubtitleFrameTrackCacheGeneration` + test 등록, 88→89/8→9) | gate exit 0, unittest 8 OK |
| `275e98393` | A1 device-free closeout ledger (ACTION_ITEMS item1 + complete_action_item 2026-07-08) | — |
| `0a8c4520d` | 성능 항목 1·2·3 device-free 완료 표기 (Group A 요약 + 항목별 dual-status) | parse gate 불변 |
| `04fafb585` | `audit_av1_current_path` red 수정 — ACTION_ITEMS에 AV1 current-path 가드 라인 복원 (regroup 때 drop됨) | gate 2 OK |
| `e94b63667` | reactive-body-reeval 3-slice를 item 1에 반영 | doc gate |
| `9ac93c23c` | reactive-body device-proof flag-labeling blocker 구현 | nle flag tests 7 OK |
| `46828f94d` | 2026-07-08 perf closeout ledger를 final branch 상태로 정정 | diff check |

전체 `test_*.py` discover: 이 branch로 **freeze + av1 = 2개 red 해소**. reactive-body/perceived-delay analyzer green.

## 2. Dex 액션 (우선순위 순)
1. **branch 8 commit 리뷰 → main land.** 제품 소스 0줄, 전부 gate/test/doc. diff 확인만 하면 됨.
2. **성능 항목 1~3 device proof (device 레인, Dex 담당).** 런북은 §4. iPad `4CEC6BE9`는
   devicectl live 명령이 error 1011로 실패 중 → 물리 연결/잠금해제 + 대상 영상 stage 후 실행.
3. **§3 flag-labeling 선결 확인** (device proof 유효성의 전제).
4. **비-KPD 잔여 red 처리** (§5): rnnoise 문구(법무/App Review) + app-store account. KPD 영역 아님.

## 3. ✅ device proof 선결 blocker — 해소됨 (commit `9ac93c23c`, Dex request 응답)
이전 blocker: reactive-body 벤치 코드-경로 flag=`AISS_NLE_RENDER_SPINE`인데 로그 `flag_state`
라벨은 `AISS_NLE_REACTIVE_BODY_FLAG_STATE`/`AISS_NLE_PERF_OVERHAUL`에서 나와 두 축이 어긋날 수 있었고,
계측이 `AISS_NLE_REACTIVE_BODY_TRACE` 없으면 아예 미발행이었음.
- 구현: `run_beta_device_test.sh`가 이제 app env JSON에 `AISS_NLE_REACTIVE_BODY_FLAG_STATE`
  (explicit 존중, 없으면 render spine 1→on/0→off) + `AISS_NLE_PERF_OVERHAUL`(=render spine) +
  `AISS_NLE_REACTIVE_BODY_TRACE`를 render spine과 정합 전달. label/trace fail-closed 검증 추가.
- 테스트: `test_run_beta_device_test_nle_flags.py` 7 green (spine↔label↔overhaul 정합, explicit override,
  trace 전달, invalid fail-closed). device-free seam `PRINT_RESOLVED_NLE_FLAGS=1`로 검증.
- **capture 확인 결과**: reactive-body 행은 `AutomationLogger`로 나가 `$REPORT_DIR/automation-latest.jsonl`
  에 적힘(→ gate input). `beta-device-test.jsonl`이 아님. §4 런북 정정 반영.

## 4. device-proof 런북 (item 1 벤치) — 정정판
- off run: `AISS_NLE_RENDER_SPINE=0 AISS_NLE_REACTIVE_BODY_TRACE=1 TEST_PLAN=nle_playback ios/Scripts/run_beta_device_test.sh`
- on run:  `AISS_NLE_RENDER_SPINE=1 AISS_NLE_REACTIVE_BODY_TRACE=1 TEST_PLAN=nle_playback ios/Scripts/run_beta_device_test.sh`
  (label은 render spine에서 자동 파생; explicit override 필요 시 `AISS_NLE_REACTIVE_BODY_FLAG_STATE=on|off` 추가)
- gate input = 각 run의 **`$REPORT_DIR/automation-latest.jsonl`** (AutomationLogger 복사본), NOT beta-device-test.jsonl.
- gate: `python3 ios/Scripts/analyze_reactive_body_reeval_cost.py --baseline <off>/automation-latest.jsonl --candidate <on>/automation-latest.jsonl` (exit 0 = flag-on reeval/CPU ≤ flag-off, mainhop alloc/tick 예산 준수)
- 항목 2(touch physical UITouch)·3(project_open_trace_id) 런북은 각 item Acceptance 참조.

## 5. 비-KPD 잔여 red (device/account/legal — KPD가 안 건드림)
- `live_action_item_gates` 14 fail: device-report/automation preflight 부재로 fail-closed. **device 레인**(Dex, 실기기 필요).
- `audit_rnnoise_source_model_acceptance` (item 12): 리뷰 doc `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`는 존재하고 대부분 문구 있음. **누락 1개** = update-policy 문구 `"It must not fetch arbitrary RNNoise model files at app runtime."` + `test_complete_fixture_is_accepted`가 `--repo-root REPO_ROOT` 미전달(하니스 이슈 의심). **App Review/Privacy 법무 문구 + 테스트 설계 = 오너/Dex 영역**이라 KPD 미수정.
- `app_store_connect_account_probe` / `write_app_store_text_submission_packet`: **account 데이터/결정** 필요. 오너/Dex.

## 6. TimelineIntervalIndex 배선 재평가 (참고)
adoption 0. 자막 트랙 후보 3곳(`visibleBlockIndexRange`/`segmentIDForFrame`/`overlappingSegmentIDs`) 전부
이미 log-n + 계약/의미론 불일치 → 배선 redundant/risky. 실제 용처는 NLE multiclip(item 9, device-gated).
**오너/Dex: 인덱스 보존(NLE 배선까지) vs 제거 결정.** (KPD advisory §5A "선형 스캔" 전제는 오류였음, 정정 완료.)

## 7. 정직성 경계
성능 항목은 **device-free/source ✅ 완료**로만 표기(complete_action_item 완전 이관 안 함) — runtime
acceptance(device proof) 미검증이라 거짓 완료 안 함. 관련 handoff:
`20260708T-kpd-perf-item-a1-device-free-closeout.md`.
