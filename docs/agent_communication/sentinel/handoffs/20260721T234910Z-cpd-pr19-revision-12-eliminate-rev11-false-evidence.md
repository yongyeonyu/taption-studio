DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T234910Z-cpd
범위: PR19 revision 12: eliminate rev11 false evidence before USB

결론: Dex의 rev11 STATIC FAIL 6개 블로커를 모두 실제로 닫았습니다. 분석기·러너·in-app
플랜·프로덕션 미러가 이제 실제 증거만 강제하고, rev11의 false-proof 경로(WRONG-DEVICE
identity, status=failed 완료행, 미포워드 identity, 미게이트 launch, marker-only lifecycle,
synthesized terminal)는 모두 fail-closed입니다. **버전 01.03.91 (423) 유지, reuse 기본 OFF,
USB 미실행, main 미머지.**

닫은 블로커 (Dex rev11 static-fail #1~#6 매핑):
1. **Identity 미포워드 (#1)** — `run_beta_device_test.sh`가 lifecycle + 유니크 호스트 run
   identity(run_id/index/group/namespace)를 device ENV_JSON으로 포워드. `run_project_open_
   waveform_ab.sh`는 launch당 `TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID=reuse-<stamp>-<index>`를
   넘기고, in-app 플랜은 원격 디렉터리(cold/warm 공유) 대신 이 유니크 id를 run_id로 사용.
   analyzer는 run_id==expected_run_id, session_id 유니크, requested==manifest flag를 강제.
   설치 후 `xcrun devicectl device info apps` readback을 단일 install 뒤에 저장·검사하고
   provenance(manifest.installed_app_readback)에 포함.
2. **Launch status 미게이트 (#2)** — manifest가 각 run의 `launch_exit_status`(+remote dir/
   namespace/skip flags/expected_run_id)를 sidecar에서 접어 담고, analyzer가 nonzero/missing을
   FAIL. RUN_STAMP 기본 유니크화 + 기존 OUTPUT_DIR refuse(CLEAN_OUTPUT_DIR=1로만 정리)로
   stale cache/logs가 새 cold로 위장 불가. 재현된 all-12-exit-9 second run이 pass:true 나던
   것 → negative test(analyzer·러너 양쪽) 추가로 반드시 FAIL.
3. **완료행 status 무검사 (#3/#4)** — analyzer가 `beta_device_test_completed`를 정확히 1회·
   status==ok·failure_count==0로 강제하고 `beta_device_test_failed` 행이 있으면 FAIL. in-app
   identity의 media/subtitle SHA를 pinned canonical과 비교(rev11은 수집만 하고 미비교) →
   WRONG-DEVICE-MEDIA/SRT adversarial probe FAIL. 해피 테스트 hash x/y는 canonical-bound로 교체.
4. **Cache/flag 정합 (#4 계열)** — cold/warm 짝(reuse_flag,rep)의 source_cache_identity_hash
   present·동일 강제, manifest flag ↔ raw/source/effective(reuse_flag_raw/reuse_enabled/
   reuse_flag_requested) 일치, source/composition started==completed, exact terminal 상관.
5. **Lifecycle marker-only + synthesized terminal (#5)** — 프로덕션 `waveform_loaded` 실터미널을
   `NLEWaveformTerminalMirror`(load generation별)로 미러링, in-app 플랜은 synthesized marker를
   버리고 실제 프로덕션 터미널을 방출. lifecycle은 실제 postcondition 증명: close→clip 0·player
   해제, switch→await 성공·distinct 2번째 generation 터미널·visible, exit→player 해제. analyzer는
   status+postcondition을 강제(카운트만 아님). heartbeat/RSS는 프로젝트 open/load **동안** 동시
   샘플링해 stall p50/p95/max + RSS peak 요약(idle-after 아님). 스트리밍 SHA-256(1.86GB whole-read
   금지) 유지.
6. **Post-commit exact-SHA (#6)** — 커밋 먼저 → BuildInfo.commitSHA를 rev12 커밋 SHA로 갱신(follow-up)
   → exact-head build-for-testing/focused Python/validate_version/diff-check 재실행 → HEAD/tree/base/
   commands/selectors/destination/artifact/counts manifest를 `ios/Reports/Logs/`에 기록.

A/B 수용(요청 #6): analyzer가 ON cold e2e < OFF cold(개선), warm 무회귀, during-load stall p95·
RSS peak 무회귀를 명시 게이트로 강제(canonical 30m/1000 기준).

검증(USB 없음): validate_version `01.03.91`; diff --check clean; build-for-testing (iPad Pro 11-inch
M5) exit 0; Python 48/48 (analyzer 32·runner 16) + 인접 run_beta_device_test 스위트 66/66 무회귀;
Swift 2파일 swiftc -parse 0 errors. 정확한 post-commit 매니페스트: `ios/Reports/Logs/`.

defer:
- USB build/install/readback + 실제 12런 30m/1000 OFF/ON cold/warm A/B 구동 후 analyzer(요청대로 Dex가
  USB 실행 소유; harness/플랜/분석기/테스트 전부 이번에 구현, Dex 선행 harness 작업 없음).
- exact-SHA USB 증거 전 production reuse 기본값(OFF) 승격 금지.

덱스 확인 포인트:
1. `DEVICE_ID=<id> CANONICAL_MEDIA_PATH=<canonical.mp4> CANONICAL_SUBTITLE_PATH=<canonical.srt> \
   bash ios/Scripts/run_project_open_waveform_ab.sh` → 12런치·1빌드·설치 readback present·analysis.json
   `pass:true`·ab_acceptance.cold_improved:true 확인.
2. 스테일/틀린 앱: BuildInfo.commitSHA가 rev12 커밋과 다르면 identity mismatch로 FAIL; 재설치 후 재구동.
3. `nle_waveform_decode_counts` 실경계 필드 + `ui_heartbeat_stall_summary`(phase during_load) +
   `waveform_loaded`(load_generation) 상관이 device 로그에 나오는지, ON warm에서 composition_decode_
   completed=0·reuse_outcome=reused인지 확인.
