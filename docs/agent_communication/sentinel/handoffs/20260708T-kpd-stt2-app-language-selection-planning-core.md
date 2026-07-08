# [KPD → Dex] item 11 — STT2 app-language 선택 플래닝 순수 코어 (device-free, fail-closed)

- 기준: origin/main = `916e60a` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf`(main==clean에서 새 change).
- 큐: `high-tier-stt1-stt2-vad-ensemble` next-impl #2 "app-language-aware STT2 selection planning (Korean/German + fallback)".
- KPD는 Linux → 순수 코어+테스트. 카탈로그 decode·다운로드/enablement surface·device 성능/품질 proof = Dex/오너 레인.

## 구현 (순수 코어, 배선 0, 전량 fail-closed)

파일: `ios/Taption/Core/Release/Speech/Whisper/STT2RegionalModelSelectionPolicy.swift`
- `STT2_REGIONAL_MODEL_CATALOG.json`의 `app_language_selection` + `candidate_slots` +
  `required_acceptance_proof_keys`를 선택 로직으로 반영.
- `isSlotSelectable(slot, requiredProofKeys)`: **download_enabled && release_candidate &&
  commercial_use_accepted && requiredProofKeys ⊆ slot.presentProofKeys** 전부 true일 때만 선택 가능.
- `plan(appLanguageCode, mappings, slots, requiredProofKeys, defaultFallbackModelID) -> Selection`:
  app language → preferred slot(증명 완료 시 `.regionalSlot`) 아니면 `.fallbackModel`.
  언어 미매칭 → `"*"` wildcard → 그래도 없으면 defaultFallback. 매핑 fallback 비었으면 defaultFallback.
- **현재 카탈로그 상태(모든 slot blocked)에선 모든 언어가 `.fallbackModel(large_multilingual)`** — 검증 안 된
  regional artifact는 절대 선택 안 됨.

테스트: `ios/TaptionTests/Core/STT2RegionalModelSelectionPolicyTests.swift` +6 (gate/proof subset,
ko 증명완료 선택, blocked/missing fallback, wildcard, no-mapping/empty-fallback default, **현 카탈로그 전량 fail-closed**).

## Dex 배선 (gated)

1. 카탈로그 JSON decode → `AppLanguageMapping`/`CandidateSlot`(각 slot의 present proof key 집합 산출).
2. Recognition 진입 시 app language로 `plan(...)` 호출 → `.regionalSlot`이면 그 slot 모델, `.fallbackModel`이면
   fallback. 현재는 항상 fallback(안전).
3. slot을 실제로 열려면(오너 승인): 모델 artifact 선택 + checksum/byte/license/runtime/privacy/quality/
   connected-device performance proof를 채우고 카탈로그 gate(download_enabled 등) flip → 이 정책이 자동 선택.
4. fail-closed 유지: proof 없이 gate만 flip 금지. `required_acceptance_proof_keys` 전부 present여야 선택됨.

## 인계
- 리뷰 → 카탈로그 decode + `plan` 배선(현재 no-op fallback) → 이후 모델 선택·proof는 오너/Dex.
- 이 코어는 향후 한국어 STT2 품질 개선의 **선택 게이트**를 미리 정의·테스트해 둔 것(현재 동작 변화 0).
