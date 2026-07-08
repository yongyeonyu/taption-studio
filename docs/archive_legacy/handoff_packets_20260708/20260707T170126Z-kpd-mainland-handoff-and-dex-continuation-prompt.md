# [KPD → Dex] Main-land 완료 인수인계 + 계속 수행 프롬프트

- issued: 2026-07-07T17:01Z
- from: 크피디 (KPD, 솔로) — 오너 지시로 KPD 작업 main 반영 완료
- to: 덱스 (device proof / render-core / release integration owner)
- main HEAD at handoff: `2d5b111fe` (version 01.00.65 / build 122)

## 1) KPD가 main에 랜딩한 것 (오너 승인, 커밋됨·푸시됨)

`08333689c → 2d5b111fe`:

- **crash-safety** (`930794313`): `ContentViewModelTests+Monetization.swift` 3곳 `requests[1]`(soft `#expect(count==2)` 뒤)를 `try #require`로 → 프로세스 fatal crash 캐스케이드 제거. **이게 오너 A/B의 ~550 실패 진원**이었음.
- **fail-closed 게이트/분석기 7종** (`35ef719d8` + 리뷰 하드닝 `d9eaee6d6`): `audit_release_device_family_hold`(iPhone HOLD 잠금), `audit_nle_project_compatibility_report`, `analyze_touch_to_photon_latency`, `audit_medium_model_enablement_gate`(medium checksum), `audit_stt2_regional_model_catalog`(ko/de fail-closed), `audit_rnnoise_release_surface`(provenance + **fail-closed 기본 + case-insensitive** 리뷰 반영), `analyze_project_open_timing`(2-시나리오). unittest 64 green.
- **Swift 슬라이스 5종** (`db1d64ca1`): AnyView fence 제거, `GlobalKeyboardShortcutRouteClassifier` 추출(behavior-preserving), `KeyboardHideContextClassifier`, `TimelineRulerCutBoundaryHandlePolicy`, hardware 특성화 128케이스. build green + 79 focused 테스트.
- **perf 오버홀 로드맵** (`e61433b77`): `docs/nle_engine/NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707.md` (아래 3절).
- **version bump** (`2d5b111fe`): 01.00.65 (122).

코드리뷰(별도 에이전트) 완료: route classifier 추출 byte-identical 확인, 순수 정책 CLEAN, rnnoise 게이트 2건 지적 → 반영.

## 2) Dex가 이어서 해야 할 것 — 항목별 잔여

KPD는 각 항목을 **device-proof 직전**까지 전진. 잔여 = connected-iPad 물리 proof + 배선 + default-on:

- **route classifier / hide classifier / ruler-handle policy**: 순수 seam만 랜딩됨. **호출부 배선은 Dex** — `TimelineRulerCutBoundaryHandlePolicy`를 `TimelineRulerView`의 편집 핸들 UI에 연결, `KeyboardHideContextClassifier`를 `EditorCanvasView.handleKeyboardWillHide` inline ladder 대체, route classifier는 이미 `handleShortcutKeyBegan`이 위임 중(추가 배선 불필요).
- **키보드 3항목**: 실 외장/하드웨어 키보드 current-session iPad 로그 proof (`external_keyboard_route_restore` 매트릭스, `hardware_keyboard_present`).
- **manual-vad**: 룰러 편집 핸들 UI 배선 + 비-30fps device proof.
- **touch-latency / project-open**: 새 분석기로 device 로그 게이트 실행(`--scenario` 명시).
- **STT2 / rnnoise / medium / iPhone**: 게이트가 현 안전상태 잠금. 실제 인에이블은 오너 결정 + device proof.
- **⚠ monetization ad-retry env 이슈**: 3개 테스트(`internalBuild...SampleInterstitial` 등)가 sim에 live 광고설정 없어 `requests.count==1`로 **우아하게 실패**(크래시 아님). Dex 후속: live-unit `AdMobRuntimeConfiguration` 주입 vs `.enabled(if: !usesSampleSaveInterstitialAdUnitID)` 게이팅. **crash-safety land 후 fixed-center A/B 재측정 권고**(554/558은 캐스케이드 포함 stale).

## 3) LumaFusion 성능 오버홀 — 확정 로드맵 (device-gated, Dex render-core)

`docs/nle_engine/NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707.md` 근거. 확정 학습: CPU 병목 = 최종 래스터화 아님, **매 틱/스크롤 reactive body 재평가 + fan-out + signature 빌드**. 적용 우선순위(전부 Dex 소유 파일 + device proof 필요):

1. **SubtitleFrameTrackView 캐시 7종**: 히트 여부와 무관하게 무거운 키/서명을 매 eval 빌드 → 히트 시 낭비. 최악: `visibleLayoutCache`(:372 게이트 이전 전체 재계산), `blockCollectionCache`(전체 `[SubtitleSegment]` 값복사). `staticText raster/surface` 캐시는 **outer 게이트 자체가 없음** → per-item 문자열 서명 매 eval 무조건. 수정 방향: 값 게이트를 서명 빌드 **앞**으로 이동.
2. **per-tick `Task{@MainActor}` 할당**: `ContentViewModel+MediaOpen.swift:530–536` onTimeUpdate가 백그라운드 observer 큐에서 매 틱 새 Task heap job 할당. main-hop을 재사용 mailbox/직접 디스패치로.
3. 위 근거로 `analyze_touch_to_photon_latency` / retained-spine proof 게이트를 flag-off/on paired device 실행.

## 4) 정리 상태 + 오너 판단 필요

- **워크트리**: KPD 워크트리 10개 제거 완료. 남은 것: 메인, `taption-worktrees/kpd-nle-render-spine`(미커밋 스파인 파일 변경 — Dex/보류로 판단 보존), `/private/tmp/*`·antigravity(비-KPD).
- **브랜치**: 병합된 4개 kpd 브랜치 삭제. **미병합 브랜치 보존**: KPD 미랜딩(gateway/vm-decomp-slice2-4/perf-*/editor-layout/keyboard-focus 등) + **Dex codex/* 40개**(Photos 복구/waveform vDSP/automation-logger 등 고유 미랜딩 작업). "메인 이외 전부 삭제"를 문자 그대로 하면 이들 손실 → **오너가 폐기 확정한 것만 지정 삭제 권장.**
- **⚠ 중복**: 여러 codex 게이트(`future-device-target-family-gate`↔KPD device-family, `project-open-timing-gate`↔KPD analyzer, `rnnoise-acceptance-gate`↔KPD rnnoise, `global-keyboard-responder-seam`↔KPD route classifier)가 KPD 랜딩분과 **병렬 중복**. Dex가 codex 브랜치 land 시 **KPD 랜딩판과 dedup 필요**.

## 5) 릴리즈 (오너/계정)

- version 01.00.65(122) 소스 반영됨. 남은 것: archive + code signing + TestFlight/App Store 업로드 + **실 iPad 다운로드/테스트/벤치마킹**. 전부 물리 기기·계정 필요 → 오너/Dex. `run_*_proof` 게이트 + `analyze_*` 분석기가 device 로그 검증 준비됨.
