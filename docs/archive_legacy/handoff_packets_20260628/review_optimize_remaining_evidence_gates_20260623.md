# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Remaining Phase 7/8 & Regression Checklist Evidence Gates
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift)
- [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift)
- [ContentViewModelTests+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Import.swift)
- [PlaybackSubtitleSyncTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift)
- [TimelineTextEditingPlaybackSyncPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineTextEditingPlaybackSyncPolicyTests.swift)
- [SubtitleFrameTrackGestureManagerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift)

결론:
`optimize.md`에서 아직 체크되지 않은(`[ ]`) Phase 7/8 및 Regression Checklist의 세부 검증 요건들은 기존 `TaptionTests` 제품군(UX/UI 계층 유닛 테스트)을 통해 약 **70~80% 수준까지 코드 레벨에서 선제 증명**이 가능합니다.
그러나 120Hz ProMotion 실기기 스레드 성능, Magic Keyboard 탈부착 상태의 포커스 전이, Apple Pencil의 고주파 Coalesced/Predicted Input, 그리고 실제 StoreKit/AdMob 연동 정책은 **시뮬레이터 가상 환경에서 입증할 수 없으므로 여전히 실기기(iPad) 증거를 필수로 요구**합니다.

---

## Findings (분석 결과)

### 1. 요건별 기존 검증 테스트 매핑 (Existing Tests Map)

1. **자막 드래그 워크플로우 (Normal/Edit Drag Workflows)**
   - **검증 대상**: 드래그 프리뷰 단계에서 뷰모델 `subtitles`가 오염되지 않고 `dragPreviewSubtitles`로 격리 렌더링되다가 드래그 종료 시에만 최종 커밋되는지 여부.
   - **기존 테스트**:
     - [ContentViewModelSubtitleDragPreviewTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift): `renderOnlyBoundaryPreviewLeavesModelUntilFinish`, `renderOnlySegmentMovePreviewLeavesModelUntilFinish`, `renderOnlySelectionMovePreviewLeavesModelUntilFinish`
     - [SubtitleSegmentDragPreviewPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleSegmentDragPreviewPolicyTests.swift)
     - [SubtitleDragFrameSmoothingTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleDragFrameSmoothingTests.swift)
     - [SubtitleFrameTrackGestureManagerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift) (UI 제스처 라우팅)
2. **플레이헤드 및 선택 싱크 (Playhead/Selection Sync)**
   - **검증 대상**: 하이라이트된 자막 재생 중 모드 전환 시 플레이헤드가 튀는 현상 방지 및 자막 텍스트 편집 진입 시의 재생 상태 동기화.
   - **기존 테스트**:
     - [TimelineTextEditingPlaybackSyncPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineTextEditingPlaybackSyncPolicyTests.swift): `testEnteringEditModeOnHighlightedSubtitlePreservesCurrentPlayheadFrame`
     - [PlaybackSubtitleSyncTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift)
     - [PlayheadVisualStateTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/PlayheadVisualStateTests.swift)
3. **프로젝트 저장/로드 및 자동저장 (Project Save/Load/Autosave)**
   - **검증 대상**: 10초 주기 임시저장(Autosave) 발동 정책, 텍스트/타임라인 수정 시의 자동저장 및 삭제 시 프로젝트 어셋 삭제 정합성.
   - **기존 테스트**:
     - [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift): `dirtySubtitleChangesWriteAutosaveBackupAfterDebounce`, `timingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath`
     - [ContentViewModelTests+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Import.swift): `deleteManagedProjectRemovesProjectFileAssetsAndRecentEntry`, `autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT`
4. **광고 게이트 및 저장 팝업 (Ad/Save Popup Gating)**
   - **검증 대상**: SRT 내보내기 및 프로젝트 저장 시 20% 확률 기반 광고 노출, 풀스크린 광고 송출 여부와 실패 시 Fallback 로직.
   - **기존 테스트**:
     - [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift): `requestSRTExportShowsFreeAdGateBeforeExportSheet`, `requestSRTExportShowsAdGateWhenSaveAdOverrideForcesAd`, `requestSRTExportUses20PercentProbabilityHitWithoutOverride`, `continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter`, `unavailableSRTExportAdFallsBackToExporter`
5. **VAD 캐시 및 프로젝트 복원 (VAD Cache/Project Restore)**
   - **검증 대상**: VAD 추출 범위의 snapped/merged range 레이아웃 계산 결과의 메모이제이션 정합성.
   - **기존 테스트**:
     - [WaveformSpeechOverlayLayoutTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/WaveformSpeechOverlayLayoutTests.swift)
     - [ContentViewModelTests+VoiceInput.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+VoiceInput.swift)

---

### 2. 여전히 실기기(iPad) 검증 증거를 필수 요구하는 항목 (Real iPad Required)

아래 항목들은 시뮬레이터 테스트 결과 패스(Green) 여부와 상관없이, 실제 디바이스 배포를 통한 물리적 증거 획득이 반드시 수반되어야 `optimize.md`를 완료 마킹할 수 있습니다.

1. **`release monetization proof` (Paid/Free 광고 제거 및 구매 복원)**
   - **이유**: `StoreKit` 결제 검증 API 및 Google AdMob SDK는 시뮬레이터 상에서 실제 광고가 아닌 가상의 테스트 배너 및 테스트 결제 모달만 송출합니다. ProMotion 주사율 하에서 실제 광고 뷰가 마운트될 때 발생하는 렌더 레이턴시 및 닫기 버튼 오버레이 터치 반응성은 실기기 테스트만이 유일한 Proof입니다.
2. **`timeline_playback_render_frame_drop` 백엔드 성능 정량 대조 (Phase 8)**
   - **이유**: macOS 시뮬레이터는 디바이스 자체의 주사율 제한이 없거나 호스트 PC의 GPU 자원 오버레이로 인해 SwiftUI조차 프레임 드랍이 거의 나타나지 않는 경향이 있습니다. 실기기 M4 iPad (120Hz ProMotion)의 ProMotion 스레딩 한계 조건에서 세 가지 백엔드(`swiftui`, `layer`, `metal`)의 `frame_drop_ms` p95 수치를 60초간 로깅하여 비교해야 렌더러 전환의 유의미성이 검증됩니다.
3. **Apple Pencil 고주파 터치 예측 및 감도 (Phase 6 UIKit Input Overlay)**
   - **이유**: Apple Pencil의 240Hz 주파수 터치 신호 및 coalesced/predicted touch sample은 Mac 마우스/트랙패드 드래그 시뮬레이션으로 절대 온전한 주파수 그대로 재현되지 않습니다. 두 손가락 슬라이스, 빨간 자르기 핸들 미끄러짐 감도 등은 실제 iPad 상에서 Pencil 팁 접촉 시의 반응도(첫 contact hitch 가시성)를 눈으로 확인해야 합니다.
4. **iOS 시스템 키보드 포커스 소실 예외 (Magic Keyboard Exception)**
   - **이유**: 하드웨어 키보드(iPad Magic Keyboard / Smart Folio) 장착 시, iOS는 shortcut bar 노출 여부에 따라 키보드 `didHide` 및 `didShow` 노티피케이션 발생 라이프사이클을 인위적으로 변화시킵니다. 소프트웨어 키보드만 띄우는 시뮬레이터는 이로 인해 자막 편집 모드 탈출 시 포커스가 먹통이 되는 윈도우 고립 문제를 잡아내지 못합니다.
5. **Files 앱 Documents/project Sandbox 마이그레이션**
   - **이유**: 시뮬레이터 샌드박스는 macOS Finder를 통해 강제로 접근할 수 있어 Sandbox 경계 오류를 무시하기 쉽습니다. 실제 iOS 파일(Files) 앱 내에 Taption 디렉토리가 생성되는지, 임시 폴더에서 Docs로의 SRT 마이그레이션이 실기기 iOS Sandbox 토큰 만료 없이 수행되는지 기기 런타임 검증이 필요합니다.

---

## Defer (보류 및 향후 과제)
- **통합 검증 스크립트 작성**: 시뮬레이터 focused unit tests (150여 개) 실행 결과를 parsing하여 evidence gate 문서로 자동 변환하는 `validate_unit_tests.sh` 보완.
- **실기기 QA 시나리오 북**: 기기 Monetization, Apple Pencil Interaction, Hardware Keyboard Focus 3대 실기기 특수 요건에 특화된 기기 전용 수동 QA 시나리오 갱신 및 `docs/quality_validation/VALIDATION.md` 반영.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **실기기 Validation 문서화 규정**: `docs/quality_validation/test_result.md`에 시뮬레이터 테스트 그린 판정과 별개로, '기기 검증 완료(Device Verified)' 태그 및 target 기기 UUID(`4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`) 로그를 필수 매핑할지 여부.
2. **Apple Pencil 입력 예측 렌더링 유지 여부**: Phase 6 UIKit Input Overlay의 predicted touch visual preview를 Metal rendering에서 default로 노출할지, 아니면 diagnostic 플래그가 켜진 내부 빌드에서만 렌더 패킷에 실을지 확정 필요.
