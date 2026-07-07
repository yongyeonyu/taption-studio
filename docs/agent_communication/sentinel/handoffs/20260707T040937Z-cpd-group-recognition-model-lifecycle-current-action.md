DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T040937Z-cpd
TIMESTAMP=2026-07-07T04:12:26Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T040937Z-cpd.json

역할: 크피디
범위: `recognition-model-lifecycle-hardening` (ACTION_ITEMS item 10) 현재 source/test/proof 경계, read-only

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (item 10 §1261–1348, current context, group distribution)
- docs/planning_queue/complete_action_item.md (§4185–4363 model lifecycle, §5525–5661 VAD/accuracy-first compaction)
- ios/Scripts/audit_medium_model_enablement_gate.py + test_audit_medium_model_enablement_gate.py
- ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift (descriptor/gate)
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (publish patch fields)
- ios/Scripts/audit_whisper_vad_benchmark.py, ios/Scripts/analyze_whisper_progressive_proof.py (accuracy-first gate)
- docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json
- docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json
- docs/speech_stt/whisper_vad_benchmark_20260703.json

결론:
이 항목의 **소스·유닛테스트·정적 게이트는 잘 landed 되어 fail-closed로 정확히 잠겨 있습니다.** 남은 것은 전부 **connected-iPad device proof 3건**(Medium manifest-accepted download, 전체 S/M/L post-relaunch no-redownload, fresh accuracy-first live-publish)과 **VAD accuracy용 reference transcript 1건**입니다. false-completion 위험은 "소스/analyzer가 있으니 완료"로 착각하는 지점과 stale proof 로그를 신규 필드 증거로 오인하는 지점에 집중됩니다. 현재 상태에서 항목을 complete로 옮기면 안 됩니다 — 게이트 자체는 이를 올바르게 막고 있습니다.

findings:

1. **[Medium unavailable blocker — landed & correctly gated]** `WhisperRecognitionModelCatalogStore.swift:259` medium `isRuntimeDownloadSupported:false`, gate `.blockedUntilManifestProof`. `audit_medium_model_enablement_gate.py --require-blocked` = `safely_blocked`. 6개 유닛테스트가 flag-flip-only 우회를 차단(다운로드/relaunch proof 없이 flag만 true → returncode 5). 견고함.

2. **[Accepted replacement Medium allowance — policy only, no impl yet]** owner decision(2026-07-06) 기록됨: Dex가 대체 Medium 선택 가능하되 "그 정확한 모델"의 Taption-controlled manifest/checksum/download/relaunch proof 전까지 게이트 유지. **아직 대체 모델 미선정.** 구현 필요 없음이 정상이나, 대체 모델을 고르면 아래 3·5의 device proof가 새로 필요해집니다. false-confidence 아님(정책이 게이트로 강제됨).

3. **[manifest/checksum/download/relaunch proof — local OK, connected-iPad 2건 MISSING]** evidence JSON: local manifest proof 4필드(entry/checksum/byte-count/acceptance-code) 모두 true + `modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch` 코드증명. 그러나 `manifest.connected_ipad_manifest_accepted_download_proof_present=false`, `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`. 실기기 파일목록상 medium hits=0(설치 자체 없음), Small/Large만 no-redownload proof 있음. → **실제 open gap = Medium 실기 download proof + 전체 S/M/L relaunch proof.** 정확히 blocked 유지 중.

4. **[accuracy-first progressive publish — source+analyzer landed, DEVICE proof MISSING]** `ContentViewModel+WhisperProgressiveRecognition.swift`가 `live_accuracy_policy=stable_rows_only`, `published_recognizing_row_count`, `recognizing_rows_hidden_for_accuracy` 발행. `analyze_whisper_progressive_proof.py --require-accuracy-first-live-publish`가 unstable row 발행/hidden 누락 시 fail. **그러나 완료 ledger 명시: "Existing proof logs remain stale for this field set; acceptance still requires a fresh connected-iPad proof."** ACTION_ITEMS item 7 여전히 open.

5. **[VAD-assisted benchmark — 인프라+variant run landed, reference transcript MISSING]** `whisper_vad_benchmark_20260703.json` status `blocked_missing_reference_and_variant_proofs`, `reference.status=missing_reference_transcript`(path/sha 공백), `selected_default_variant=baseline_no_vad_windows`(정확히 accuracy-first). 3 variant가 hypothesis transcript+latency/memory는 있으나 **reference 없어 WER/CER/timestamp drift/coverage 산출 불가.** `audit_whisper_vad_benchmark.py`는 3 variant + QUALITY_METRICS(wer/cer/drift/coverage) 요구 → 현재 blocked 정상. default가 no-VAD로 남아 있어 v1 accuracy-first 원칙은 보존됨.

6. **[model metadata surface — 부분, 설계상 미완]** version + installed size는 cached install-info로 노출(landed). checksum/source·install date·local path category는 전용 expanded model-info surface 전까지 proof/detail-only. update 버튼은 verified newer manifest version일 때만 노출. 우선순위 낮음, 부분 완료가 의도됨.

**false confidence risks (핵심):**
- (R1) `model_lifecycle_manifest_checksum_storage` evidence JSON의 local manifest 4 boolean은 hand-authored true입니다. device 2필드가 false라 매트릭스가 여전히 red이지만, 누군가 device boolean만 true로 바꾸면 audit는 `runtime_supported` 확인만 남습니다(descriptor false면 여전히 blocked이라 안전하나, JSON 수기 편집이 유일 증거인 필드는 실제 report 첨부로 재검증 필요).
- (R2) STT_RELEASE_QUALITY_MATRIX의 accuracy case proof_log는 20260702 JSONL로 **신규 accuracy-first 필드(live_accuracy_policy 등) 이전** 로그입니다. 이를 item 7 accuracy-first proof로 오인하면 false-completion.
- (R3) VAD variant run이 `status:ok`·68 subtitles로 "완료처럼" 보이나 reference transcript 없이는 정확도 비교가 0. "3 variant 돌았으니 benchmark 완료"는 false(manifest notes가 방어 중).
- (R4) Medium은 실기기에 아예 없음 → download proof/relaunch proof는 실제 대체 모델 선정+실다운로드 없이는 원천적으로 생성 불가. "manifest/checksum 로컬 증명됨"을 download/relaunch 증명으로 승격하면 안 됨.

defer:
- Medium 대체 모델 실제 선정·연결, 실기 download/relaunch proof 생성: Dex device 작업(read-only 범위 밖).
- App Store closeout(item 11)·account-side pricing: owner/account decision.
- expanded model-info surface(checksum/install date/path category): 별도 UI slice.

smallest next Dex slice (권장):
**모델 선정 의존성이 없는 가장 싼 device 게이트 = fresh connected-iPad accuracy-first live-publish proof 1건**(item 7). 소스·analyzer(`--require-accuracy-first-live-publish`)가 이미 landed 되어 있으므로, 현재 열린 iPad 영상으로 progressive proof를 1회 재캡처해 신규 필드(live_accuracy_policy/published_recognizing_row_count/hidden)를 담으면 stale-log 리스크(R2) 해소. Medium download/relaunch는 대체 모델 선정이 선행돼야 하므로 그다음 slice로 분리.

덱스 확인 포인트:
- item 10을 complete로 이동 금지: connected-iPad 3 proof + VAD reference 미충족.
- `audit_medium_model_enablement_gate.py`는 `--require-blocked` 유지가 현재 정답. 대체 Medium 확정+실기 download/relaunch proof 첨부 후에만 `--require-accepted`로 전환.
- accuracy case 매트릭스 proof_log(20260702)를 accuracy-first 신규 필드 증거로 재사용하지 말 것(R2).
- VAD default는 no-VAD 유지가 정상; reference transcript 첨부 전까지 VAD-default 승격 금지.
- (참고) evidence JSON 수기 boolean(R1)은 실제 report 경로 첨부로 교차검증 권장.

(크피디는 read-only 검토만 수행했고 파일 수정/브랜치/push는 없습니다. dirty worktree 없음.)

## Dex disposition

- 판정: 채택.
- 반영: `recognition-model-lifecycle-hardening`은 source/test/static gate readiness가 landed된 상태지만 complete로 이동 금지한다. Remaining blocker는 connected-iPad Medium manifest-accepted download proof, S/M/L post-relaunch no-redownload proof, fresh accuracy-first live-publish proof, and VAD reference transcript proof다.
- 다음 Dex 우선순위: 모델 선정이 필요 없는 fresh connected-iPad accuracy-first live-publish proof를 가장 싼 device gate로 본다. Medium proof는 accepted replacement model 선택 뒤 별도 device slice로 분리한다.
