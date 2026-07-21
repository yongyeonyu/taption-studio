DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T223915Z-cpd
TIMESTAMP=2026-07-21T23:07:48Z
JSON_RESULT=/private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/runtime/cpd/20260721T223915Z-cpd.json

All blockers closed and verified. Handoff:

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 11: close rev10 false-ready device A/B gate

읽은 파일:
- AGENTS.md, docs/handoff/README.md, docs/agent_communication/README.md, docs/handoff/DEX_handoff.md
- ios/Scripts/{run_project_open_waveform_ab.sh, analyze_project_open_waveform_ab.py, run_beta_device_test.sh, test_*}
- ios/Taption/test/{BetaDeviceTestSupport.swift, BetaDeviceTestRunner.swift, BetaDeviceTestRunner+NLE/+NLEAssertions/+RunStore.swift}
- ios/Taption/Core/Release/Media/{WaveformAsyncLoader.swift, NLECompositionWaveformSynthesizer.swift, PlaybackResourceSampler}
- ios/Taption/UI/Release/{ContentViewModel+Waveform.swift, +NLEMulticlip.swift}
- ios/TaptionTests/Core/WaveformSourceReuseDedupTests.swift, TestConsole/TestConsoleModelTests.swift

결론: rev10의 6개 device-harness 블로커를 전부 실제로 구현·검증해 닫았습니다. **버전 01.03.91 (423) 유지, reuse 기본 OFF, USB 미실행, main 미머지.** HEAD `307fade980c52bab7c4c403c12b3f05c9f9794a2` / tree `6fdd0f126749dd250dae8fadcbb981230f21a89d` / origin/kpd/project-open-waveform-reuse 동일 / worktree clean. PR #19 body·manifest 갱신 완료.

findings:
1. **Live driver (블로커1)** — `run_project_open_waveform_ab.sh` 라이브 경로가 exit 3 안내문 대신 실제로 12런치를 `run_beta_device_test.sh`로 구동(빌드/설치 정확히 1회, warm은 짝 cold의 remote namespace 재사용, 지정 ON 런만 lifecycle 플래그 전달), 런치별 command/log/metadata+manifest 보존, 분석기 자동 호출. dry-run은 non-device 유지. `RUN_BETA_DEVICE_TEST_BIN` 시임으로 호스트 파이프라인 end-to-end 검증(12런치·1빌드·warm 재사용·analyzer PASS, 기기 없이).
2. **In-app plan (블로커2)** — `BetaDeviceTestRunner+ProjectOpenWaveformAB.swift` (enum+dispatch): staged canonical MP4+SRT 오픈, 실제 스트리밍 SHA-256/1000 cue/실측 duration(60000/1001 1프레임 내)/실측 nominal FPS 60000/1001 검증, ≥3 contiguous same-source clip(단일 소스 split, 내용 무변경), player-ready·waveform-visible를 각자 bounded timeout으로 독립 대기, run/session identity+covariate+production decode 증거 방출.
3. **Analyzer (블로커3)** — 실측 duration/FPS를 on-device 측정에서 도출(manifest echo 아님), player-ready/waveform-visible/heartbeat p50·p95·max/RSS/thermal/memory-pressure/clip·subtitle·cue/point·PPS/raw·source·effective 플래그/cache identity/decode counts/reuse outcome·cache source/source-wait·synthesis·end-to-end timing/terminal·lifecycle exact-once 중 하나라도 누락·모순이면 fail-closed. Null은 증거 아님.
4. **Lifecycle (블로커4)** — 지정 ON 런이 실제 close/project-switch/exit 실행, analyzer가 정확히 1/1/1 강제(누락·중복·비지정런 오염 모두 FAIL).
5. **Production diagnostic (블로커5)** — `nle_waveform_decode_counts`에 실경계 필드 추가(raw/source reuse 플래그, reuse_source_applicable, reuse outcome, cache source/hit, source-cache-key length, source-wait/synthesis/end-to-end timing; reuse 완료 경계에서 캡처·세션당 리셋).
6. **Negative tests (블로커6)** — 라이브 러너가 런치 전 조기종료 안 함·기기/미디어 요구; analyzer가 duration/FPS mismatch, covariate/milestone 누락, lifecycle 누락/중복/오염에 FAIL.

검증(USB 없음): validate_version `01.03.91`; diff --check clean; build-for-testing (iPad Pro 11-inch M5) 0 errors; focused Swift 29/29 + 55/55; Python 47/47 (runner 12·analyzer 16·nle-flags 19).

defer:
- USB build/install/readback + 실제 12런 30m/1000 OFF/ON cold/warm A/B 구동 후 `analyze_project_open_waveform_ab.py` — 요청대로 Dex가 USB 실행 소유(드라이버/플랜/분석기/테스트는 이번에 전부 구현, Dex로 되돌린 harness 선행조건 없음).
- exact-SHA USB 증거 전 production 기본값 승격 금지.

덱스 확인 포인트:
1. 라이브 구동: `DEVICE_ID=<id> RUN_STAMP=<stamp> CANONICAL_MEDIA_PATH=<canonical.mp4> CANONICAL_SUBTITLE_PATH=<canonical.srt> OUTPUT_DIR=<dir> bash ios/Scripts/run_project_open_waveform_ab.sh` → 12런치·1빌드·analysis.json `pass:true` 확인. (canonical 픽스처 실제 SHA는 스크립트 상단 핀과 in-app Swift 상수 양쪽에서 독립 재검증됨.)
2. 실기기 앱은 in-app 플랜이 실제 AVAsset duration/FPS·SHA·1000 cue·≥3 clip을 측정하므로, 틀린 미디어면 device-side에서 FAIL(호스트 override로 우회 불가).
3. `nle_waveform_decode_counts` 신규 필드가 device 로그에 나오는지, ON warm에서 composition_decode_completed=0·reuse_outcome=reused인지 확인.
