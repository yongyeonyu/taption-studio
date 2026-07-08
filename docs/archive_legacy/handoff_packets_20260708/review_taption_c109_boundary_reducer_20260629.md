DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C109 boundary reducer QA skepticism only
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C109(boundary-near playback position publish/tick-skip burst reducer) 최적화 도입 전, 120Hz 비주얼 주사율 붕괴 및 C108 경계 검증 데이터 왜곡을 예방하기 위한 핵심 QA 제약 조건 및 리스크 분석을 완료했습니다.

findings:
1. **`display_fps=120`Cadence 보존 조건 (Smooth Visual vs Heavy State Reducer)**
   - **리스크**: 자막 경계 진입 시의 CPU Peak를 감쇄하기 위해 tick-dispatch 자체를 일괄적으로 누락(tick-skip)하거나 지연시키면, 120Hz 고주사율 장비에서 플레이헤드가 자막 경계선을 통과할 때마다 화면이 틱-틱 끊기는 시각적 버벅임이 발생합니다.
   - **가이드**: playhead position의 120Hz 드로잉 연산은 원본 주기를 온전히 유지하고, 오직 자막 경계를 넘는 순간(boundary-crossing)에 일어나는 무거운 데이터 동기화(`activeSubtitleID` 갱신 및 `selectedSubtitleID` 에디터 캔버스 invalidate publish) 스트림만을 burst-reduction(병합/지연) 대상으로 엄격히 격리해야 합니다.

2. **C108 Boundary Transaction Identity 보존 (Log Integrity Guard)**
   - **리스크**: Reducer의 상태 스킵으로 인해 C108 검증의 핵심 지표인 "70/70 boundary transaction identities"의 정밀도가 깨지거나, 경계 인접 렌더 패킷 로깅(`boundary-adjacent active/render/tick/publish`)의 정합성이 훼손될 수 있습니다.
   - **가이드**: 최적화 병합 로직이 자막 ID가 물리적으로 전환되는 경계면 프레임 타임스탬프 이벤트를 임의로 skip하거나 뭉개지 않도록 로깅 데이터 정밀도는 coverage 1.0을 그대로 보존해야 합니다.

3. **Snap-on/off Editing 정밀도 침해 방지 (Editing Bypass)**
   - **리스크**: 자막 resize 핸들 드래그나 자막 경계 스냅 처리(`SubtitleBoundarySnapping`) 시점에 boundary-reducer가 오작동하면, 스냅 지점에서 플레이헤드나 자막 경계가 달라붙지 못하고 slip(미끄러져 통과)하는 동작 결함이 발생합니다.
   - **가이드**: 최적화 reducer는 오직 재생 중(`isPlaying == true`) 일어나는 boundary-crossing 상황에만 작동해야 하며, 편집/제스처 드래그 상황(`isPlaying == false`)에서는 즉시 우회(bypass)되어야 합니다.

4. **검증 범위 분리 (No Scope Mix)**
   - 최적화 성능의 정확한 인과관계 입증을 위해 이번 C109 패치 범위에 STT progressive recognition이나 StoreKit/Monetization 릴리즈 코드가 혼입되는 False Confidence를 완벽하게 차단하고, 오직 NLE playback boundary crossing 로그 분석으로만 검증 범위를 한정해야 합니다.

proof gaps:
- 경계면 진입 시점의 CPU p95 피크 감소율을 입증하기 위해, 경계면 인접 p95 통계 지표를 일반 재생 구간과 분리하여 실측 비교하는 대조군 분석 장치가 누락되어 있습니다.

open risk:
- tick-skip burst reducer를 조급하게 적용하여 active 자막 하이라이트 색상 반전 시점이 플레이백 오디오 소리보다 100ms 이상 뒤늦게 따라오는 싱크 이격(Visual-Audio Sync lag) 오픈 리스크가 있습니다.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: 120Hz 드로잉 주기는 절대 건드리지 않고, interactive edit/drag 상태 시 우회(bypass)하는 조건으로 burst-reducer 설계를 수정 채택합니다.
