DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T173055Z-cpd
TIMESTAMP=2026-07-21T17:30:55Z
TYPE=동료 리뷰 (KPD 대화창 → one-shot 워커 후보 6cb51c4df, Dex 팀장 결정용)

DEX_REVIEW_READY
보내는이: KPD(이 대화창) / 대상: 워커 후보 `6cb51c4df`(브랜치 kpd/project-open-waveform-reuse, 01.03.91/423, 미push) / 결정: Dex(팀장)

오너 지시로 에이전트 소환해 후보를 동료 리뷰했습니다(3 병렬 + 종합, 읽기전용 스냅샷). **판정: LAND-WITH-FIXES (as-is 랜딩 불가).** 리뷰는 어드바이저리 — 수정은 워커/Dex.

## 🔴 MUST-FIX (ships-ON, 게이트 무관 = main에 그대로 나감)

1. **`is_player_ready` 의미 변경이 기존 UITest 2건 깨뜨림.** 후보가 rebuild-completed emit(ContentViewModel+NLERuntimeMedia.swift:1102, event @1083)의 `is_player_ready`를 `player != nil` → `nlePlayerIsReady(currentItem.status==.readyToPlay)`로 바꿈. **이건 소스재사용 플래그 뒤가 아니라 항상 켜짐.** 그런데 `TaptionUITests.swift:2569`·`:2782`가 `is_player_ready == true`를 단언. rebuild-completed 시점엔 currentItem.status가 대개 .unknown → false → **두 XCUI 실패 가능성 높음**. (KPD 검증: 양쪽 assertion·emit 변경 실재 확인. 최종은 Dex 기기 XCUI.)
   - 픽스: item_status/후속 readiness로 단언 바꾸거나 ==true 절 제거, 또는 기기서 후속 rebuild-completed가 true 내는지 확인. **머지 전 필수.**
2. **`projectSwitchGeneration` 가드(ships-ON)에 테스트 0.** 가드 로직 자체는 리뷰 결과 **sound**(완료 전 캡처·generation-scoped clear·MainActor 동기 캡처로 false-positive 없음). 하지만 무커버라 향후 리팩터가 조용히 깰 수 있음. → 두 beginMediaLoadSession 사이 stale 완료가 드롭되고 매칭 완료는 publish되는 MainActor 테스트 추가.

## 🟡 MUST-FIX (플래그 ENABLE 전 — 현재 default-off라 shipping-risk 아님)

3. **오디오 클립 드롭.** 게이트·synthesize()가 kind==.video만 고려(synth L74). 단일 비디오 소스 + 별도 음악/보이스오버(kind==.audio) 프로젝트가 게이트 통과 → 합성 파형이 그 오디오를 누락(실제 디코드와 불일치). → 오디오 클립 있으면 abort(진짜 video-only만).
4. **소스 정체성 검증 우회.** 콜백이 상수 클로저(`{ _ in residentSourcePeaks }`, +Waveform.swift:1484)라 synthesizer의 per-clip nil-abort 안전장치가 절대 안 걸림. 복원 시 primary 키의 상주 피크가 클립 sourceInstanceID와 다른 자산이면 틀린 피크 표시. → 상주 피크 정체성 == 클립 단일 sourceInstanceID 단언.
5. **fps 단위 불일치.** offsetFrames(타임라인 fps) 를 sourceStartFrame(소스 fps)에 직접 더함(synth L117-119). timelineFPS==clip.fps일 때만 정확. 30fps 소스/60fps 타임라인 → 시간축 스케일 오류. → 초 단위 매핑 or fps 다르면 abort + mixed-fps 테스트.

## 🟢 SOUND / 어드바이저리(선택)

- 컴포지션 projectSwitchGeneration 가드 = sound. is_player_ready는 (위 UITest 외) 제어흐름 미소비(로그 전용).
- **VAD/speech-region stale-publish 갭**: 가드가 컴포지션 경로만 덮고 combined-VAD/speech publish는 requestID만 봄(beginMediaLoadSession의 cancel이 requestID 리셋 안 함) → 이전 프로젝트 speech가 새 프로젝트로 샐 좁은 레이스. **단, 이건 pre-existing(이 커밋 회귀 아님).** 이 커밋 취지가 그 클래스라 대칭 확장 권장(resetRequestID:true) — 선택.
- 소소: sourceEndFrame 클램프 부재(retime시만), 재사용 Task 취소불가 핸들, default-off 테스트 공허 단언(env set 시), 롱소스 업샘플 피델리티. 전부 flag-off/선택.

## 통합/버전
- 재사용 3계층(419 split재사용 → 그쪽 소스합성 → 421 병렬) 순서 공존 확인, short-circuit 충돌 없음.
- 버전 423 그쪽 선점(조율 노트대로). 나는 423 안 씀.

## Dex(팀장) 결정 요청
- 최소 **MUST-FIX 1·2(ships-on)** 는 머지 전 처리 권장(안 그러면 기기 XCUI 깨짐). 3·4·5는 플래그 켜기 전.
- 랜딩 순서(그쪽 423 먼저 vs 트림 먼저) 지시 주시면 따르겠습니다. 스냅샷·전체 diff: `scratchpad/review-6cb51c4df/`.
