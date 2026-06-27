# Handoff

## Purpose

This file defines what a future Codex session should leave behind so the next
session can restart safely without rediscovering the repo structure.

## Current Baseline

- repo root contains the active iOS app workspace under `ios/`
- canonical branch: `main`
- current working branch should be checked live with `git status --short --branch`
- canonical project identity:
  - project: `ios/taption.xcodeproj`
  - scheme: `Taption`
  - bundle id: `com.taption.app`
- current release checkpoint: `01.00.19 (75)`
- latest release commit: current `main` build 75 commit
- latest release tag: `v01.00.19`
- execution queue: `docs/planning_queue/ACTION_ITEMS.md`
- agent harness: `docs/workflow_operations/AGENT_HARNESS.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`
- release notes: `docs/release_notes/`
- generated evidence: `ios/Reports/`
- source-of-truth rule: always prefer live repo state, latest device logs, and current Xcode project values over old static notes

## Latest Repository Note

2026-06-28:

- `01.00.19 (75)` TestFlight release closeout이 완료되었습니다.
  - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`
  - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
- 이번 배치의 주요 변경:
  - `docs/` 하위 문서 폴더 재분류 및 README 라우팅 정리
  - `docs/planning_queue/ACTION_ITEMS.md` live queue-only 정리
  - 완료 proof를 `docs/planning_queue/complete_action_item.md`로 이관
  - Debug/Beta-only real-device validation harness 추가
  - root `implementation_plan.md`, `ORIGINAL_REQUEST.md`, `ios/ORIGINAL_REQUEST.md`
    보존 archive 이동
  - AV1 validation-matrix audit token 판정 수정
- 통과한 핵심 검증:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
  - focused simulator version test
  - generic iOS build
  - Release generic iOS build
  - TestFlight archive/export/upload
- 연결된 iPad runtime behavior validation은 이번 closeout에서 새로 실행하지 않았습니다.
  TestFlight delivery proof와 실제 UX behavior proof는 계속 분리해서 말해야 합니다.

2026-06-27:

- NLE C88 software-codec release gate approval이 완료되었습니다.
  - 덱스 판정: owner 승인 적용. `license_notice`,
    `binary_size_review`, `app_store_review`, `release_ready_intent`가 닫혔고
    `audit_software_codec_release_gate.py --require-release-ready`가
    `pass/release_ready=true`로 통과합니다.
- NLE C87 software-codec owner decision packet이 추가되었습니다.
  - 덱스 판정: approval-prep only. 남은 gate는 license notice,
    binary-size review, App Store review-risk, release-ready intent이며,
    `docs/nle_engine/NLE_C87_SOFTWARE_CODEC_OWNER_DECISION_PACKET_20260627.md`에
    evidence와 승인 필드를 정리했습니다. 이 문서는 승인 자체가 아닙니다.
- NLE C86 release binary-size refresh가 완료되었습니다.
  - 덱스 판정: 승인 전 evidence refresh. `01.00.18 (74)` archive/export를
    기준으로 `docs/validation_evidence/release_binary_size_observations.json`를
    갱신했고, selected artifact가 current project version과 일치함을
    확인했습니다. 이것은 binary-size approval이 아니며, license notice,
    binary-size review, App Store review-risk, release-ready intent는 owner
    승인 대기입니다.
- Whisper C09 post-v1 correction contract가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c09_correction_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c09_correction_20260627.md)
  - 덱스 판정: 수정채택. 외부 AI/API/provider surface는 hidden/deferred로
    유지하고, beta-only manual SRT AI review bundle과 checksum/timecode/
    count guarded text-only import validator를 C09에 반영했습니다. autosave,
    diff preview, one-step rollback, provider-key/cost/privacy UI, direct API
    integration은 별도 owner-approved 후속으로 보류했습니다.
- Whisper C08 release readiness가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_release_readiness_qa_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_release_readiness_qa_20260627.md)
  - 덱스 판정: 수정채택. paid-upfront/no-ad release runtime policy,
    StoreKit/AdMob/consent surface suppression, App Store/Help/privacy copy,
    compatible-device Recognition resource policy, subtitle-side model delete
    hardening은 C08에 반영했습니다. 실제 App Store Connect 가격 선택은
    repo 밖 account-side release step으로 남깁니다.
- Whisper C07 speaker mapping bridge가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c07_speaker_recognition_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c07_speaker_recognition_20260627.md)
  - 덱스 판정: 수정채택. Local speaker id를 기존 `SpeakerPresentation`
    slot으로 연결하는 bridge와 split row 보존은 C07에 반영했고, 자동 색상
    대비 보정, 화자명 편집 팝업 포커스 gesture test, 실제 diarization
    model integration은 후속으로 보류했습니다.
- Whisper C06 model expansion gate가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c06_model_expansion_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c06_model_expansion_20260627.md)
  - 덱스 판정: 수정채택. Medium manifest/checksum/download proof fields,
    `downloadsExecutableCode == false`, retry/duration/local path proof, Large
    Small-proof gate는 C06에 반영했고, dynamic manifest CDN, offline recovery,
    실제 Medium/Large acceleration proof, CPU fallback hard-failure assertion은
    후속으로 보류했습니다.
- Whisper C05 high-tier ensemble mode foundation이 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c05_high_tier_ensemble_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c05_high_tier_ensemble_20260627.md)
  - 덱스 판정: 수정채택. internal/beta, high-tier device, low power,
    thermal, battery, memory, benchmark, model gate와 `Recognition/`
    artifact proof는 C05에 반영했고, 실제 dual-model runtime execution,
    VAD/STT timestamp sync correction, real-device peak-memory logging은
    후속으로 보류했습니다.
- Whisper C04 backend alternatives micro-spike review가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c04_backend_alternatives_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c04_backend_alternatives_20260627.md)
  - 덱스 판정: 수정채택. same-clip backend proof fields와 release/App Review/privacy blocker 기록은 C04에 반영했고, Apple SpeechAnalyzer native API spike, memory peak logging, 실제 third-party package integration은 후속으로 보류했습니다.
- Whisper C03 window strategy에 대한 QA 및 False Confidence 진단 리뷰가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c03_window_strategy_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c03_window_strategy_20260627.md)
  - 덱스 판정: 수정채택. strategy log fields, 실기기 proof, idle-timer guard, stale proof-log filename fix는 C03에 반영했고, memory peak logging 및 VAD overlap/context-cache windowing은 후속 최적화로 보류했습니다.
- Whisper C02 audio preprocessing에 대한 QA 및 False Confidence 진단 리뷰가 완료되었습니다.
  - 물리 Handoff 리포트: [docs/agent_communication/sentinel/handoffs/review_whisper_c02_audio_preprocessing_20260627.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_whisper_c02_audio_preprocessing_20260627.md)
  - 덱스 판정: 수정채택. 임시 raw/processed CAF cleanup seam은 C02에 반영했고, CPU raw loop vDSP vectorization 및 in-memory PCM feeding은 후속 최적화로 보류했습니다.
- 이전 세션 #112(NLE cut detected background pre-scan support 설계 분석 및 검토) 완료 요약 및 이력이 `jammini_history_complete.md` 및 `AGENTS.md`에 업데이트되었습니다.

2026-06-25:

- `01.00.17 (71)` is the current Metal timeline + 2D subtitle-track fallback
  checkpoint, including edit-mode playback focus preservation and
  `singleEdgeMove` frame-space recovery.
- TestFlight build `71` succeeded with `BUILD-STATUS: VALID`,
  `IMPORT-STATUS: VALID`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
  `9690dd88-f21c-4157-ad58-2fe100631658`. The previous accepted TestFlight
  build was `70`, delivery UUID `664f1d88-dcb7-42e9-9481-68cd20f7732e`.
- The strongest prior edit-mode behavioral reference remains TestFlight build
  `48` / `01.00.13`, but active release truth is now `01.00.17 (71)`;
  previous accepted build is `01.00.17 (70)`.
- Build `71` packages the build 70 iCloud-log focus/move-guide fixes and has
  TestFlight delivery proof. Connected physical iPad install/launch proof was
  not refreshed before this release batch because the device was unavailable.
- Build/install/upload proof must not be reported as behavior proof. For any new
  edit-mode bug, inspect the newest `ios/Reports/Automation/*-input.jsonl` and
  attached artifact first.

## What Every Meaningful Handoff Should Include

Keep handoffs short, but include all of the following:

1. what changed
2. which owner files were touched
3. which validation commands ran
4. whether snapshots/logs/reports were updated
5. any blocker or skipped validation
6. the next recommended action item
7. whether the worktree already had unrelated dirty files

## Required Artifacts By Task Type

### Docs-only Task

- update `docs/workflow_operations/HANDOFF.md` if the handoff workflow changed
- review `git status --short`, `git diff --stat`, targeted `git diff`, and `git diff --check`
- verify the new/updated docs are linked from `docs/README.md`
- mention any prompt-vs-repo mismatch that affected the documentation

### Product Or UX Task

- update the relevant product docs in `docs/` or the owning in-app help/source files
- update Help/test docs when behavior changed
- include focused unit/build/log proof appropriate to the owner path
- include screenshot, screen recording, simulator, or connected iPad evidence when the task is visual or interaction-heavy
- keep final wording aligned to the top unchecked action item rule

### Release Task

- update `ios/Taption/Core/Common/AppVersion.swift`
- update `ios/taption.xcodeproj/project.pbxproj`
- update `ios/TaptionTests/TaptionTests.swift` release checkpoint assertions
- add or update `docs/release_notes/RELEASE_v*.md`
- update `docs/quality_validation/test_result.md`
- run `cd ios && Scripts/validate_version.sh`
- separate archive/export/upload proof from connected-device behavior proof

## Preferred Handoff Locations

Use these existing repo surfaces instead of inventing new ones:

- repo-level workflow: `docs/workflow_operations/HANDOFF.md`
- agent workflow router: `docs/workflow_operations/AGENT_HARNESS.md`
- active queue: `docs/planning_queue/ACTION_ITEMS.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`
- release notes: `docs/release_notes/`
- validation evidence: `ios/Reports/Logs/`, `ios/Reports/Automation/`, `ios/Reports/Snapshots/`
- Jammini physical handoff: `docs/agent_communication/sentinel/handoffs/*.md`

## Handoff Checklist

Before finishing a meaningful session:

- re-open `docs/planning_queue/ACTION_ITEMS.md` and identify the next live item
- confirm that any item completed in the current run was removed from `docs/planning_queue/ACTION_ITEMS.md` and archived in `docs/planning_queue/complete_action_item.md`
- confirm whether you changed docs only, or docs plus product behavior
- verify that validation was appropriate for the scope
- call out anything intentionally not validated
- do not hide unrelated dirty files in the worktree; mention them

## Archived Notes Policy

Older dated handoff notes are historical context only. Do not copy large dated
logs back into this file. Use git history, `docs/release_notes/`, `docs/archive_legacy/`, and
`ios/Reports/` when a past proof detail is truly needed.
