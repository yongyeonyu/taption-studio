DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T174400Z-cpd
TIMESTAMP=2026-07-21T18:09:50Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T174400Z-cpd.json

All verified. PR #19 is OPEN at new head `51fae31dd`, base `main`, not merged; `main` HEAD unchanged at `ea61e1194`; the dirty main worktree (14 entries) is fully preserved and untouched.

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex FAIL revision 3: production-order source ownership, decoder-parity resampling, lifecycle integration proof

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- 근거 handoff: 20260721T171552Z-cpd-pr19-...-exact-map.md, 20260721T170549Z-cpd-423-...candidate-pr.md
- 대상 5소스(NLECompositionWaveformSynthesizer / WaveformAsyncLoader / AudioWaveformExtractor / ContentViewModel+{Waveform,NLERuntimeMedia,ProjectPhotoLibraryRestore} / ContentViewModel) + AudioVideoAbsoluteFrameMapper + WaveformPeaks + FrameClockSync + AISSProjectMappedClip + DeviceResourceManager + 3 테스트 파일

결론: **exact head `6e3682c58`의 Dex static FAIL 6개(필수1~6)를 같은 branch `kpd/project-open-waveform-reuse`에서 수정해 새 head `51fae31dd`을 PR #19에 push했습니다. main 미머지·미변경(`ea61e1194` 그대로), 버전 01.03.91 (423) 유지(범프 없음), 기존 dirty main worktree 14건 비접촉. build-for-testing SUCCEEDED(0 error), focused 33/33 + version 1/1 PASS. 기기·installed-app A/B는 미검증(Dex).**

findings (필수 항목별):
1. **필수1 production-order 소유권** — reuse가 bare Task → **owned generation-scoped `nleSourceReuseTask`+`nleSourceReuseGeneration`**. 프로젝트 전환(`beginMediaLoadSession`)·composition supersede(`cancelInFlightNLEMultisourceComposition`)에서 `cancelInFlightNLESourceReuse()`로 즉시 cancel/release, 종료 시 terminal 정확히 1회(reused/fallback/**superseded**). join이 자체 waiter를 잡아 placeholder cancel에도 source 추출 생존 → 추출 1·composition decode 0. 순수 seam `nleSourceReusePublishIsStale`로 join-중-A→B 전환 계약 증명.
2. **필수2 decoder-parity resampling** — hardcoded 100pps/96000cap 제거 → **출력 밀도 = source 실측 density(=device peak policy)**. 각 bucket을 half-open mapped source interval의 **MAX 집계**(speed transient 보존), 최종 `WaveformPeaks.normalize`(trim global-max 제외 재정규화). gap=0, overlap=decode fallback. **독립 interval reference oracle** + impulse/trim/30↔60/30000·1001↔60000·1001/reverse-ratio/endpoint/**canonical 30m→172800@96pps** 케이스.
3. **필수3 off-main** — validation/filter/Set/sort/synthesis 전부 `Task.detached`. 정직 복잡도: `sortedClipCount`(O(clips log clips))·`sourceSampleReads`(mapped source samples)·`complexitySteps`; **callback-actor probe(Thread.isMainThread)+wall-clock probe**로 self-referential 아님 증명.
4. **필수4 terminal-once** — `nleMultisourceBuildTerminalGenerations`+`recordNLEMultisourceBuildTerminal`로 supersede 후 catch(CancellationError)의 `rebuild_failed`·stale의 `rebuild_stale` 중복 terminal 차단. KVO 브리지는 **injectable async seam `awaitTerminalItemStatus`** 경유(ready/failed/45s-timeout/**item-replacement**/cancel-cleanup 테스트). ready 로그는 observed terminal snapshot과 live status를 분리해 timeout↔live-ready 혼재 방지.
5. **필수5 flag resolver** — `FeatureFlagResolution`이 absent-default/explicit-0/explicit-1/invalid-raw 구분, log에 raw/source/effective/invalid. 기본 OFF, 421 parallel decode+serial fallback 비접촉.
6. **필수6 검증** — git diff --check PASS, validate_version PASS, build-for-testing SUCCEEDED, exact selector xcresult 실행수 확인. 이전 25건이 아닌 신규 production-order lifecycle/parity/integration 포함.

검증:
- `git diff --check` PASS, `Scripts/validate_version.sh` PASS(`01.03.91`)
- simulator **build-for-testing (iPad Pro 11" M5) SUCCEEDED (0 errors)** — `ios/Reports/Logs/pr19-rev3-build-030524.log`
- focused **33 executed / 33 PASS**(xcresult 실행수): `NLECompositionWaveformSynthesizerTests` **14** · `NLEPlayerReadinessTruthTests` **12** · `WaveformSourceReuseDedupTests` **7** — `ios/Reports/TestResults/pr19-rev3-focused-030704.xcresult`
- version checkpoint **1/1 PASS** — `pr19-rev3-versioncheck-*.xcresult`
- full `TaptionTests`/XCUI/device 미실행(범위 밖·Dex 소유)

defer / 미검증(명시):
- 기기 open-delay 수치·installed-app A/B: 미검증. reuse는 기본 OFF(`AISS_NLE_WAVEFORM_SOURCE_REUSE`) 뒤에 inert.
- getenv는 릴리즈 설치본에서 항상 OFF → 순수 installed-app 토글은 scheme env(시뮬/XCUITest) 필요.
- parity는 coverage/interval-max/normalization/count 정합만 순수 테스트로 증명(float byte-identical 아님); 실기기 시각 parity는 Dex.

덱스 확인 포인트:
1. `kpd/project-open-waveform-reuse@51fae31dd`에서 build/install → readback `com.taption.app 01.03.91 (423)`(범프 없음, 새 코드 담긴 동일 423).
2. 위 4 selector(괄호 포함) 재실행 → 33/33+1, xcresult 실행수 확인.
3. A(기본 ON 계열) 기기 로그: `nle_multisource_composition_superseded`(전환 시 1회)·`rebuild_failed`/`rebuild_stale`가 supersede 뒤 **추가로 안 뜨는지**, `nle_multisource_player_ready`의 `observation=status_kvo`·`ready_elapsed_ms`(21초+ terminal)·`live_item_status` 분리, 빠른 전환 시 stale publish 0.
4. B(`AISS_NLE_WAVEFORM_SOURCE_REUSE=1`): `nle_multisource_waveform_source_reuse_flag`의 raw/source/effective/invalid, `nle_multisource_waveform_source_reused`(`output_points_per_second`·`source_sample_reads`·`source_awaited_in_flight`, composition decode skip), 다른 source 시 `..._source_reuse_fallback`, 전환 시 `..._source_reuse_superseded`. OFF vs ON `waveform_loaded elapsed_ms`·ready 도달 시각 비교.
5. main 랜딩 여부는 오너/Dex 판단(현재 OPEN·미머지).
