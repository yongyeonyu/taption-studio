DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T004547Z-cpd
TIMESTAMP=2026-07-06T00:47:51Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T004547Z-cpd.json

역할: 크피디 (KPD / Claude Code CLI, bounded read-only support delegate)
범위: device-inside log proof gate review — 다음 성능/NLE slice의 app-container proof 필드 선정 + 설치 불가 시 경계 문구 제안 (읽기 전용, 파일 미수정, iCloud 로그 미사용, Jammini 미경유)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (Current Context, live queue 1 `touch-latency…`, item 3/4 VAD, Remaining actions 7·8·9)
- `docs/quality_validation/test_result.md` (lines 1–653: waveform/VAD persistent-cache validation, device-inside baseline rows)
- `ios/Scripts/collect_device_automation_log.sh` (전체)
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift` (`waveform_loaded` / `waveform_speech_region_loaded` / `nle_multisource_waveform_vad_combined_load_completed` 로깅부)
- 보조 확인: `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift` (`cacheSource` 값 vocabulary)

결론:
- 다음 slice의 proof gate는 "cache_hit이 true냐"가 아니라 **(1) 현재 세션이 current-HEAD source 빌드냐 + (2) cache_source가 cross-launch persistence 값(`disk` / `combined_disk`)이냐 + (3) same-key 재실행/재오픈에서 나왔냐** 세 조건을 AND로 걸어야 한다. 현재 build `116` 로그에는 cache 필드 자체가 없으므로 `cache_hit=true` 단독 grep은 이미 build 116을 배제하지만, 진짜 위험은 build 116이 아니라 **within-session `memory` / `combined_memory` 재사용을 disk 지속성 종료로 오독**하는 것이다.
- 설치 불가(iPad staging storage) 상태에서 수집한 로그는 전부 installed build `116` 상태 증거일 뿐이므로, 어떤 필드가 보이든 "current-HEAD source runtime proof"로 승격하면 안 되고, 그 경계를 문구로 고정해야 한다. iCloud 로그는 이 slice의 근거로 쓰지 않는다(app-container `latest.jsonl`/`input.jsonl`만 사용).

findings:

1. (proof gate — 필수 closure 필드) 다음 세 이벤트를 current-session에서 모두 요구:
   - `waveform_loaded`: `cache_hit=true`, `cache_source=disk`
   - `waveform_speech_region_loaded`: `cache_hit=true`, `cache_source=disk`
   - `nle_multisource_waveform_vad_combined_load_completed`: `cache_source=combined_disk`, `waveform_cache_source=combined_disk`, `speech_region_cache_source=combined_disk`
   근거: `ContentViewModel+Waveform.swift:347-348, 545-546, 583-588`. 이 세 지점이 실제 provenance를 방출하는 유일한 필드다.

2. (가장 큰 오독 위험 — memory vs disk) `WaveformSpeechRegionAsyncLoader.swift:630/636`에서 `source`는 `memory`(in-memory memoizer hit) 또는 `disk`(caches-dir hit)로 갈린다. combined reader는 `combined_memory` / `combined_disk`로 갈린다. **`memory`/`combined_memory`는 "동일 실행 내 재사용"만 증명하고 재설치·재실행 지속성을 증명하지 못한다.** 따라서 persistence closure gate는 `disk`/`combined_disk`만 통과시키고, `memory`/`combined_memory`는 within-session reuse 증거로만 별도 표기해야 한다. (`extracted`=cold miss, `cancelled`=취소는 당연히 non-proof.)

3. (session-identity 게이트 — build 116 false-positive 차단) cache_hit 행이 **어느 launch에서 나왔는지**를 반드시 바인딩할 것. 권장 pairing:
   - `collect_device_automation_log.sh:36-40`이 저장하는 `<prefix>-app.json`(installed version/build)과 `latest.jsonl`의 `app_launched` version/build가 **current-HEAD source 빌드 번호와 일치**해야 한다. 현재 delivery 빌드 `01.00.59 (116)`와 같은 번호면 그 로그는 dirty source proof가 아니다.
   - cache_hit 행의 session UUID = 해당 reload를 유발한 current launch의 session UUID 여야 하며, touch 게이트가 stale row를 배제하듯 이전 세션 행은 제외한다(test_result.md의 build116 baseline: `waveform_load_started/loaded 32/32`, `waveform_partial_loaded 2192`, `cache_hit/cache_source 0 rows` — 이게 전형적 non-proof 패턴).

4. (same-key 재실행 조건) `disk` hit은 반드시 **같은 media/photo/NLE logical cache key로 두 번째 로드(재실행 또는 close→reopen)**에서 나와야 유효하다. 첫 cold 추출 세션의 `extracted`와 두 번째 세션의 `disk`가 같은 key에 대해 연속으로 관측돼야 한다(ACTION_ITEMS Remaining action 9와 정합).

5. (negative gate — source-space/timeline-space 불변식) ACTION_ITEMS Remaining action 8을 로그 게이트로 물려둘 것: clip trim/move/delete 같은 timeline 편집 **후에는 source-space `cache_source=disk` 쓰기가 편집된 range로 발생하면 안 된다.** 즉 timeline 편집 이벤트 직후 waveform/speech disk cache write가 edited range를 기록하지 않는지(음성적으로) 확인하는 행을 proof에 포함. 이건 VAD overlay sync 시각 증거와 별개의 데이터-무결성 게이트다.

6. (수집 스크립트 위생) 지속성 검증 실행 시 `STABLE_LOG_COPY=1`(+필요시 `REQUIRE_STABLE_LOG_COPY=1`)로 mid-write partial `latest.jsonl` 캡처를 피할 것(`collect_device_automation_log.sh:85-122`). 스크립트 자체는 device-inside 수집에 안전하고 install/delete를 하지 않으므로 읽기 게이트로 그대로 사용 가능하나, **version/build 일치 검사는 스크립트가 하지 않으므로** finding 3의 pairing을 수동으로 걸어야 한다.

defer (이번 read-only 범위 밖 / 별도 게이트):
- 실제 current-HEAD 설치·재실행 캡처: iPad staging storage(`No space left on device`)로 blocked. 공간 확보 후에만 위 게이트 실집행 가능 — KPD가 install/실행하지 않음.
- 물리 same-direction two-finger UITouch slice proof: 별도 TimelineInteractionOwner 게이트, 이 cache slice와 병합 금지.
- VAD popup / media-open no-auto-VAD / multiclip overlay 시각 proof: connected-iPad visual 게이트로 별도.
- 정밀 desktop-style cut-boundary 검출·ruler handle: 별도 slice.
- Jammini/서린 QA 관점 교차검토: 라우팅 미경유(요청상 금지).

덱스 확인 포인트:
1. persistence closure 판정 문구를 "cache_hit=true"가 아니라 "current-HEAD build 바인딩 + `disk`/`combined_disk` + same-key 2nd load"로 채택할지 (finding 1–4).
2. `memory`/`combined_memory`를 within-session reuse로만 기록하고 closure에서 제외하는 표기 규칙 채택 여부 (finding 2).
3. source-space 불변식 negative gate(finding 5)를 이번 slice proof row에 포함할지, 아니면 별도 data-integrity 게이트로 분리할지.
4. 설치 불가 시 아래 English 경계 문구(문서용, user-visible app string 아님)를 handoff/test_result에 그대로 넣을지 — 덱스가 물리 파일 저장:

   "These app-container logs were collected from the installed TestFlight build `01.00.59 (116)`, which predates the dirty waveform/VAD disk-cache source. They contain no `cache_hit` / `cache_source` provenance rows and are device-inside state evidence only, not current-HEAD source runtime proof. Persistent-cache closure remains open until iPad staging storage is freed, the current source build is installed, and a same-key second load (relaunch or reopen) emits `waveform_speech_region_loaded cache_hit=true cache_source=disk` and, for the combined reader, `nle_multisource_waveform_vad_combined_load_completed` with `cache_source=combined_disk` / `speech_region_cache_source=combined_disk`. iCloud logs are not used as evidence for this gate."

5. 판정 필요: `채택 / 수정채택 / 보류 / 폐기` — 본 산출물은 advisory이며, dirty worktree(sentinel handoff 2건 + handoff.md 수정)는 손대지 않았음.
