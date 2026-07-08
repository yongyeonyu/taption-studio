# [KPD → Dex] 성능 개선 액션아이템 device-free closeout (A1 hoist) — 판정 요청

- 오너 goal: "액션아이템 중 성능 개선 항목 전부 실행 + ACTION_ITEMS 완료 표시."
- 기준 main: `147b10129` (A1 subtitle-track cache-generation hoist, Dex 랜딩).
- KPD 산출 branch: `kpd/a1-freeze-gate-rebaseline` @ `46828f94d` (8 commit).
  base: `main` @ `147b10129`, first slice `kpd/a1-hoist-hardening-tests` @ `e13bbcea2`.
- Dex closeout: branch revalidated, landed to main, and shipped to TestFlight as
  `01.00.67 (124)`. Final main checkpoint: `59d2b913d`, delivery UUID
  `31e627be-7ff5-45ee-b2a5-de9a76903ba2`.
- 운영 모델: KPD 구현 전담 / Dex reviewer·final integrator. commit/push/main 락인은 Dex.
- 경계: main clean(147b10129), 무관 dirty 되돌림 없음, 새 hot-path 수정 없음.
- **오너 결정(2026-07-08)**: 성능 항목 1~3의 device-gated 잔여 전체를 **Dex/오너 레인으로 인계**.
  device 현황 = iPad `4CEC6BE9`/iPhone paired지만 `unavailable`(run/install 불가). KPD는
  device proof·추가 완료 표기·main land를 하지 않는다. 아래 A/F(branch 8 commit) 리뷰·land +
  E(device 잔여)는 Dex 소유.

## 결론 우선
- 성능 항목의 **device-free로 닫을 수 있는 부분은 전부 실행**했다.
- **item 1의 잔여 acceptance는 100% device-gated이고 현재 iPad unavailable**이라 KPD가
  물리 proof를 못 만든다 → item 1을 live queue에 유지했고, 어떤 perf 항목도 거짓 완료
  처리하지 않았다. 완전 종결은 Dex + connected-iPad 필요.

## A. 랜딩 요청 (branch 8 commit) — 판정: 채택/land 여부

### `e13bbcea2` A1 hoist 하드닝 테스트 2건 (제품 소스 0줄)
1. Python↔Swift 캐시명 parity — `PerfSignpost.Cache` rawValue를 `PerfSignpost.swift`에서
   파싱해 게이트 `AUDITED_CACHES`와 순서까지 대조. 한쪽 개명/재정렬 시 실제 캐시가
   `cache_builds_other`로 조용히 흐르던 마지막 drift 축을 닫음.
2. `frameGeometry.xPosition` scroll-invariance — content-space(=`contentOffsetX` 무관)임을
   못박아 `visibleLayout` 토큰의 contentWidth-only 추출을 정당화. offset을 접으면 스크롤 중
   stale block geometry에 false-hit → 이 테스트가 먼저 깨짐.

### `ae14bfe34` NLE cache-lane freeze 재-baseline (A1이 남긴 게이트 red 수정)
- A1 hoist가 신규 캐시-lane owner `SubtitleFrameTrackCacheGeneration`(enum) + 테스트를
  추가했으나 `audit_nle_cache_lane_freeze`의 freeze manifest에 미등록 → clean checkout에서
  게이트 red였음(`status: fail`, findings 2). authoritative main 상태에 맞춰 등록
  (source owner 88→89, cache test 8→9). **신규 lane 추가가 아니라 이미 랜딩된 lane의
  manifest re-baseline.**

### `275e98393` 액션아이템 ledger 완료 표시
- `ACTION_ITEMS.md` item 1: A1 cache-signature hoist ✅ landed(147b10129) + KPD device-free
  하드닝 branch-staged 표기; 잔여를 device-gated 집합으로 축소; TimelineIntervalIndex 배선
  재평가 반영.
- `complete_action_item.md`: 2026-07-08 `perf-item-a1-hoist-device-free-closeout` 엔트리.

### `04fafb585` / `e94b63667` / `9ac93c23c` / `46828f94d` 최종 정정
- `04fafb585`: `audit_av1_current_path` red 수정 — ACTION_ITEMS에 AV1 current-path 가드 라인 복원.
- `e94b63667`: reactive-body-reeval 3-slice를 item 1에 반영.
- `9ac93c23c`: reactive-body device-proof flag-labeling blocker 구현.
- `46828f94d`: 이 ledger를 final branch 상태로 정정. `av1_current_path`는 stale red에서 제거하고
  해소 항목으로 이동.

## B. TimelineIntervalIndex 배선 — 판정: 보존 vs 제거 (오너/Dex)
- adoption 0(자기 테스트 외 미사용). 자막 트랙 후보 3곳 전부 이미 log-n + 계약/의미론 불일치:
  - `visibleBlockIndexRange` = 이미 이진탐색 + contiguous range 반환(인덱스 id-set과 계약 상이)
  - `segmentIDForFrame` = gap에서 nearest-center snap(인덱스 `first(containing:)`는 gap=nil, 비등가)
  - `overlappingSegmentIDs` = 이미 sweep-line + sameStartConflict 정교 의미론
- **정정**: 내 A1 advisory §5A "visibleBlockIndexRange는 선형 스캔" 전제는 오류(미독·추측).
- 실제 용처는 NLE multiclip window-culling(item 9, device-gated). 배선 defer + 보존, 또는
  dead code 제거 — 오너/Dex 결정. KPD 임의 제거 안 함(blanket 삭제 금지).

## C. 검증 (KPD, device-free)
- `python3 ios/Scripts/audit_nle_cache_lane_freeze.py --repo-root .` → exit 0, status pass
- `python3 -m unittest test_audit_nle_cache_lane_freeze` → 8 OK
- `python3 -m unittest test_analyze_reactive_body_reeval_cost` → 9 OK
- `python3 -m unittest test_run_beta_device_test_nle_flags test_audit_av1_current_path
  test_audit_nle_cache_lane_freeze test_analyze_reactive_body_reeval_cost` → 26 OK
- `xcodebuild test -only-testing:TaptionTests/TimelineViewportLayoutTests` (iPhone 17 sim) → 34 OK
- `git diff --check` clean

## D. 참고: main의 사전 존재 non-perf red (out of scope, 미변경)
전체 `test_*.py` discover에서 이 branch와 무관하게 pre-existing 실패(내 edit 유무 동일 확인):
- `audit_live_action_item_gates` 14 (device-report/automation 미존재 fail-closed)
- `audit_rnnoise_source_model_acceptance`(item 12),
  `app_store_connect_account_probe`, `write_app_store_text_submission_packet`(account).
- 전부 device/account/owner 입력 필요 → perf goal 범위 밖.
- `audit_av1_current_path`는 최종 branch에서 해소됨(`04fafb585`).

## E. Dex/오너 잔여 (item 1 종결에 필요, device-gated)
1. 벤치 게이트 `analyze_reactive_body_reeval_cost.py` flag-off/on **connected-iPad paired proof**
   (A1 이후 새 baseline).
2. `SingleSlotMailbox`/`TimelineRenderChunkPlanner` 배선 + device proof.
3. fixed-center/키보드/manual-VAD device proof, default-on/cutover, 릴리즈/iPad.
4. 위 A/F branch 8 commit 리뷰 → main land. Dex closeout에서 완료됨.

이 4개가 닫히기 전엔 item 1 perf acceptance는 미확정(런타임 동작 device proof 전 보장 없음).

## F. Dex용 device-proof 런북 (item 1 벤치) — flag-labeling blocker 해소 반영 (`9ac93c23c`)

> 이전 판의 "⚠ Dex 확인 필요" flag-labeling blocker는 Dex request로 **구현 종결**됨. 아래는 정정 런북.

- 하니스: `ios/Scripts/run_beta_device_test.sh` (connected iPad, `TEST_PLAN=nle_playback`).
- off run: `AISS_NLE_RENDER_SPINE=0 AISS_NLE_REACTIVE_BODY_TRACE=1 TEST_PLAN=nle_playback ios/Scripts/run_beta_device_test.sh`
- on run:  `AISS_NLE_RENDER_SPINE=1 AISS_NLE_REACTIVE_BODY_TRACE=1 TEST_PLAN=nle_playback ios/Scripts/run_beta_device_test.sh`
  - 라벨(`flag_state`)은 render spine에서 자동 파생(1→on/0→off). explicit override는 `AISS_NLE_REACTIVE_BODY_FLAG_STATE=on|off`.
  - 하니스가 `AISS_NLE_REACTIVE_BODY_FLAG_STATE`/`AISS_NLE_PERF_OVERHAUL`/`AISS_NLE_REACTIVE_BODY_TRACE`를 app env JSON에 render spine과 정합 전달(테스트로 고정, `test_run_beta_device_test_nle_flags.py` 7 green).
- **gate input**: 각 run의 `$REPORT_DIR/automation-latest.jsonl`(AutomationLogger 복사본). `beta-device-test.jsonl` 아님.
  reactive-body 행은 `AISS_NLE_REACTIVE_BODY_TRACE=1`일 때만 발행됨.
- 게이트: `python3 ios/Scripts/analyze_reactive_body_reeval_cost.py --baseline <off>/automation-latest.jsonl --candidate <on>/automation-latest.jsonl` (flag-on reeval/CPU ≤ flag-off, mainhop alloc/tick 예산 준수 시 exit 0).

이제 iPad live 접근만 확보되면 device proof는 순수 실행 단계.
