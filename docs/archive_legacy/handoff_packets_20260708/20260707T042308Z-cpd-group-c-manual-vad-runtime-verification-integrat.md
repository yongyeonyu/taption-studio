DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T042308Z-cpd
TIMESTAMP=2026-07-07T04:26:59Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T042308Z-cpd.json

역할: 크피디
범위: Group C manual-vad runtime verification integration false-confidence review (read-only). 파일 미수정, dirty worktree 보존(시작 시 worktree clean, main `0a73d4775`), release/commit/push 판단 없음, app-facing string 변경 없음. Jammini/Antigravity 미사용.

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift` (manual-VAD 트리거 100–127, `startManualVADCutBoundaryDetectionIfPossible` 129–242, merge/log 203–239)
- `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift` (`mergingDetected` 107–117, `exactCount`/`detectedCount` 92–98, `deduplicated`/`priority` 225–256)
- `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift` (`mediaOpenCutBoundaryPrescanMergesWithoutReplacingExactCandidates` 123–135)
- `ios/TaptionTests/UX/SubtitleBoundarySnappingTests.swift` (store 단위 테스트 1–70)
- `ios/TaptionTests/UI/ContentViewModelTests+VoiceInput.swift` (manual-VAD 런타임 테스트 120–239)
- 참고: 선행 리뷰 `handoffs/20260707T030943Z-cpd`(prescan no-overwrite 결함), `20260707T034601Z-cpd`(STT edge-snap false-confidence)

결론:
manual-VAD 컷경계 런타임 통합은 **동작 자체는 exact 보존을 지키지만, 그것을 "증명"한다고 읽히는 verification 계층이 실제로는 아무것도 증명하지 않는다.** 통합 검증이 (a) 항상 참인 tautology 로그 필드와 (b) 소스 문자열 contains 테스트에만 얹혀 있고, manual-VAD → detect → merge → store-update 런타임 사슬을 실제로 구동하는 테스트는 0건이다. off-device로는 "no-overwrite 통합 검증됨"이 false confidence다. 가장 위험한 오판은 device/runtime proof 리뷰어가 `preserved_existing_exact_candidates: true` 로그를 exact 보존 증거로 인용하는 것.

findings:

1. **[HIGH — false confidence] `preserved_existing_exact_candidates` 로그는 tautology다.**
   `Waveform.swift:235`(그리고 동일 구조의 MediaOpen prescan)이 `.bool(store.exactCount >= previousExactCount)`를 기록한다. 그러나 `mergingDetected`(`SubtitleBoundarySnapping.swift:111-117`)는 `.detected` kind만 append하고, dedup은 frame 충돌 시 priority(exact=2 > detected=1)로 항상 exact를 남긴다(`deduplicated` 237-245). 따라서 `store.exactCount`는 이 경로에서 **구조적으로 감소 불가** → 필드는 실제 동작과 무관하게 항상 `true`. 회귀(예: exact를 다른 exact로 덮어씀, clamp로 exact frame이 0/totalFrames로 뭉개져 dedup 소실)를 이 필드는 감지하지 못하는데, 문구는 "기존 exact 후보 보존"을 검증한 것처럼 읽힌다.

2. **[HIGH — false confidence / test-coverage] 유일한 no-overwrite 통합 가드가 소스 문자열 검사다.**
   `NLEClipStripTimelineLayoutTests.swift:123-135`의 `mediaOpenCutBoundaryPrescanMergesWithoutReplacingExactCandidates`는 `body.contains("...mergingDetected(")`, `body.contains(#""preserved_existing_exact_candidates": .bool(store.exactCount >= previousExactCount)"#)`, `!body.contains("...detected(")`로 **소스 텍스트 존재만** 단언한다. 런타임 merge가 exact를 보존하는지는 전혀 검증하지 않는다 — 리터럴만 유지되면 런타임이 깨져도 pass. 게다가 단언 대상 리터럴 자체가 finding 1의 tautology라 이중 false confidence.

3. **[MED — integration coverage gap] 컷경계 런타임 사슬을 구동하는 테스트가 없다.**
   VoiceInput의 `manualVADStartsWaveformSpeechRegionsWithoutWaitingForWaveform` / `...async speech regions`(120-239)는 주입된 `speechRegionLoader` stub의 **speech-region** 경로만 구동한다. 컷경계 경로는 real `VideoCutBoundaryBackgroundDetector.detect(in: asset)`를 쓰는데, 테스트는 `/tmp/*.mp4` 가짜 URL이라 `videoState.totalFrames`==0 → guard(`totalFrames > 1`)에서 `manual_vad_skipped`(Waveform.swift:139-152)로 빠진다. 즉 `mergingDetected`/`cut_boundary_candidate_store_updated`/session-match·stale 재검(184-185) branch는 한 번도 진입하지 않는다. `SubtitleBoundarySnappingTests`는 store를 고립 검증할 뿐 ContentViewModel wiring(pre-populated exact store 위 merge, requestID 세션 가드, 로그 방출)은 미검증. "integration verified"가 store-unit + 소스-문자열 위에만 서 있다.

4. **[MED — asymmetry] 정작 사용자 트리거 경로(Waveform manual-VAD)에는 가드 테스트가 전무하다.**
   finding 2의 `!body.contains("...detected(")` no-replace 가드는 **MediaOpen prescan에만** 걸려 있다. 사용자가 실제로 누르는 manual-VAD 경로(`Waveform.swift:203-238`)는 동일한 tautology 로그를 갖되 소스 가드도 런타임 테스트도 없다. 선행 리뷰(20260707T030943Z finding #1)가 경고한 "`.detected(...)` 통짜 replace로의 회귀"가 이 경로에서 재발하면 잡히는 것이 0건.

5. **[LOW-confirm] 세션/stale/empty 처리와 merge 알고리즘 자체는 정확하다.**
   `waveformSpeechRegionSession.matches(requestID)` + `videoState.totalFrames == totalFrames` 재검(184-185)으로 stale 결과를 버리고, `manual_vad_empty_no_detected_cuts`를 ok와 구분(211,222)한다. exact 보존도 merge 알고리즘상 실제로 성립한다. 문제는 오직 "그걸 증명한다고 주장하는 로그/테스트가 증명하지 않는다"는 것 — 동작 결함이 아니라 verification 결함.

defer:
- Detector 정확도(~48 sample coarse scan, ±½ step drift)는 선행 리뷰 20260707T030943Z finding #2에서 이미 다룸 — 재개 안 함.
- 실제 통합 검증은 connected-iPad 시각 proof(candidate/preserve/merge 로그행)뿐이며 owner/device-gated로 열려 있음 — 이번 read-only 범위 밖.
- fps round-trip 커버리지(ACTION_ITEMS item #9 gate #2, 59.94fps)는 STT snap 슬라이스 이슈로 별도 추적.

덱스 확인 포인트:
1. `preserved_existing_exact_candidates`를 (a) 진짜 invariant 체크로 승격(merge 전 exact frame 집합이 identity로 전부 잔존하는지 — count가 아니라 frame-set 대조) 하거나, (b) 상수임이 드러나는 이름으로 바꿔 device-proof 리뷰어가 보존 증거로 인용하지 않게 할지 판정. 현행은 proof로 인용 금지 표식 필요.
2. off-device 통합 커버리지를 원하면, exact 후보가 사전 주입된 store + 충돌/신규 detected frame을 반환하는 detector(stub 또는 fixture asset)로 ContentViewModel-레벨 테스트를 추가해 merge 후 exactCount **identity**와 방출 로그를 단언 — 소스-문자열 가드(finding 2)를 이것으로 대체.
3. Waveform manual-VAD 경로에도 MediaOpen과 동등한 no-replace 가드(문자열보다 behavioral 권장)를 부여할지 확정(finding 4).
4. 동시 Dex 세션이 같은 워크트리를 편집 중일 수 있음 — `Waveform.swift`/`MediaOpen.swift`/`SubtitleBoundarySnapping.swift`를 fresh read 후 HEAD 대비 검증하고 랜딩([[taption-concurrent-dex-session-worktree]]). only-testing 셀렉터는 괄호 포함 + xcresult 실행수 확인([[taption-swift-testing-only-testing-parens]]).

## Dex disposition

- 판정: 수정 채택.
- 반영: CPD가 지적한 count-only `preserved_existing_exact_candidates` false-confidence risk는 `preserved_existing_exact_candidate_frames` frame-set subset check를 `MediaOpen` prescan and manual `VAD` runtime logs에 추가해 보강했다.
- 반영: CPD가 read-only로 본 시점에는 runtime patch가 없었으므로, Dex가 별도로 `VideoCutBoundaryBackgroundDetector.detect(...)`에 exact-frame follower verification samples/results를 추가하고 manual `VAD` completion이 confirmed -> `cut_exact`, refine-pending -> `cut_detected`, rejected -> log/drop으로 merge하도록 구현했다.
- 유지 boundary: source/focused-test proof only. Real connected-iPad manual `VAD` candidate/confirmed/rejected/no-overwrite proof and future ruler-handle proof remain live.
