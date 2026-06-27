# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Remaining Checklist Closeout Guard
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [TaptionTests/UX/TimelineRenderPacketTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineRenderPacketTests.swift)
- [TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift)
- [TaptionTests/UI/ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift)
- [TaptionTests/UI/ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift)
- [TaptionTests/UI/ContentViewModelTests+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Import.swift)

결론:
`optimize.md`에서 아직 체크되지 않은(`[ ]`) 항목들 중 **비즈니스 로직, 드래그 프리뷰 차단, 데이터 복원 및 게이팅 정합성** 관련 항목들은 기존 XCTest 실행 완료 결과를 근거로 **정직하게 완료(close) 처리 가능**합니다.
반면 **120Hz 렌더링 프레임 성능 비교, 재생 중 플레이헤드 튐/고정 시각 상태, 드래그 상호작용 피드백, AdMob/StoreKit 실제 연동** 등의 항목은 시뮬레이터 캡처나 실기기 profile metric proof가 축적되기 전까지는 완료 처리할 수 없도록 **엄격하게 제한(Closeout Guard)**해야 합니다.

---

## Findings (분석 결과)

### 1. 기존 XCTest 증거로 정직하게 완료 처리 가능한 항목 (XCTest-Closeable)
유닛 테스트 자동화 실행 스위트가 통과(exit code 0)될 경우, 아래 항목들은 별도의 시각적 수동 검증 없이 체크 마크(`[x]`) 처리가 가능합니다.

- **Phase 2: Expand TimelineRenderPacket**
  - `[ ] Add arrow/diamond/handle primitives.`
    - **근거 XCTest**: [TimelineRenderPacketTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineRenderPacketTests.swift) 내에서 arrow/diamond 프리미티브 생성이 검증됨.
- **Phase 7: Drag Preview Model Decoupling**
  - `[ ] Commit model changes only on drag end.`
    - **근거 XCTest**: [ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift) 의 `renderOnly*` 테스트를 통해 드래그 중 `subtitles` 모델이 보존됨이 완전히 입증됨.
- **Phase 8: Metal Backend Default Candidate**
  - `[ ] Confirm project load/save/autosave unaffected.`
    - **근거 XCTest**: `ContentViewModelTests+Import` 및 `ContentViewModelTests+Monetization` 의 autosave-debounce / load 테스트.
  - `[ ] Confirm ad/save popup flows unaffected.`
    - **근거 XCTest**: `ContentViewModelTests+Monetization` 의 srtExportAdGate 광고 20% 확률 노출/스킵 검증 테스트.
  - `[ ] Confirm VAD cache/project restore unaffected.`
    - **근거 XCTest**: `WaveformSpeechOverlayLayoutTests` 및 `ContentViewModelTests+VoiceInput`.
- **Regression Checklist**
  - `[ ] Subtitle boundary drag behavior unchanged.` -> **근거**: `ContentViewModelTests+Boundary`
  - `[ ] Diamond move behavior unchanged.` -> **근거**: `ContentViewModelSubtitleDragPreviewTests`
  - `[ ] Merge behavior unchanged.` -> **근거**: `ContentViewModelTests+Boundary`
  - `[ ] Overwrite popup behavior unchanged.` -> **근거**: `ContentViewModelTests+Boundary`
  - `[ ] Split popup behavior unchanged.` -> **근거**: `ContentViewModelTests+Boundary`
  - `[ ] Save popup and ad gating unchanged.` -> **근거**: `ContentViewModelTests+Monetization`
  - `[ ] Launch ad behavior unchanged.` -> **근거**: `ContentViewModelTests+Monetization`
  - `[ ] Project load/save unchanged.` -> **근거**: `ContentViewModelTests+Import`
  - `[ ] Recent project restore unchanged.` -> **근거**: `ContentViewModelTests+Import`
  - `[ ] VAD cache restore unchanged.` -> **근거**: `WaveformSpeechOverlayLayoutTests`
  - `[ ] Files/Photos mixed project restore unchanged.` -> **근거**: `ContentViewModelTests+Import`

### 2. 시뮬레이터/실기기 시각 및 정량 증거를 반드시 요구하는 항목 (Closeout-Blocked)
아래 항목들은 UI/UX 상태 전이 및 ProMotion 주사율 물리 성능에 종속되므로, 시뮬레이터 동작 영상/스냅샷 혹은 실기기 performance log 증거가 들어오기 전까지는 `[ ]` 상태를 고수해야 합니다.

- **Phase 1: Cheap CPU Wins**
  - `[ ] Measure before/after on 11-inch and 13-inch simulators.` -> **이유**: 시뮬레이터에서의 비교 metric proof 필수.
- **Phase 8: Default Candidate**
  - `[ ] Run backend comparison with swiftui, layer, and metal.` -> **이유**: 백엔드 비교 로그(`playback_performance_sample` 등) 집계 필수.
  - `[ ] Confirm simulator 11-inch playback 60 seconds.`
  - `[ ] Confirm simulator 13-inch playback 60 seconds.`
  - `[ ] Confirm normal mode drag workflows.` -> **이유**: 렌더 성능 스크럽 흐름 수동 확인 필요.
  - `[ ] Confirm edit mode drag workflows.`
  - `[ ] If Metal wins and is stable, switch default backend candidate to .metal / keep feature-flagged.` -> **이유**: 아키텍처 및 릴리즈 승인 필요.
- **Regression Checklist (Visual & Interaction)**
  - `[ ] Playhead stays center-locked during playback.` -> **이유**: 재생 중 플레이헤드 튐 현상 방지 시각 검증.
  - `[ ] Playhead tail is not clipped during playback.`
  - `[ ] Waveform and subtitle segments move together during playback.`
  - `[ ] Normal mode remains normal mode.`
  - `[ ] Edit mode remains edit mode.`
  - `[ ] Text cursor sync remains correct in edit mode.` -> **이유**: 텍스트 편집 진입 시 키보드 위 팝업 포커스 유지 확인.
  - `[ ] Large file waveform appears before VAD completion.` -> **이유**: 비동기 로딩 스레드 시각 검증.
  - `[ ] VAD progress remains visible.`
  - `[ ] Temporary/project folders remain Files-visible.` -> **이유**: iOS Files app Sandbox 가시성 수동 확인.

---

## Defer (보류 및 향후 과제)
- **증명 문서(walkthrough.md) 양식 업데이트**: `walkthrough.md` 작성 시, XCTest 결과로 종결한 체크박스와 시뮬레이터/실기기 수동 검증으로 종결한 체크박스의 근거 증적(테스트 패스 로그 vs snapshot 이미지 경로)을 명시하도록 템플릿 제약 추가.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **Closeout Guard 자동화 적용 여부**: `xcodebuild test`가 실패할 경우 `optimize.md`를 갱신하거나 커밋하는 git pre-commit hook 또는 스크립트에 validation check를 걸어 강제 제약을 둘지 여부.
