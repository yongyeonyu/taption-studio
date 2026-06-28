DEX_REVIEW_READY
역할: 서린
범위: Timeline stale chrome 잔상 및 keyboard hide 재등장 분석
읽은 파일: [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift), [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift), [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift), [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift), [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift), [SegmentTimelineBlock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlock.swift), [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
결론: ADOPT

findings:
- **Timeline stale chrome (빨간/점선 preview chrome 잔상) 원인 분석**:
  - 드래그 릴리즈 시 `finishBoundaryDrag` -> `clearBoundaryDragPreview()`에 의해 `boundaryDragPreviewFrameRanges`를 포함한 preview 관련 상태들은 즉시 `nil`로 클리어됩니다.
  - 그러나 `SubtitleFrameTrackView`는 `@State`로 `blockCache: SubtitleFrameTrackBlockCache`를 관리하는데, 이 캐시의 Key에는 `frameRanges`가 포함되어 있지 않고 최적화를 위해 cached base collection에 `frameRanges`를 실시간 적용하여 뷰를 갱신합니다.
  - 드래그가 종료될 때 `boundaryDragPreviewFrameRanges`는 `nil`이 되지만, 비동기적인 Model/DB 업데이트 완료 및 `renderFingerprint` 갱신이 일어나기 전 과도기(1차 render tick)에 `blockCache.collection(...)`이 호출되면, `renderFingerprint`가 이전과 같으므로 `key`가 동일하여 `cachedBaseCollection`(드래그 전의 segment 상태를 들고 있는 캐시)을 반환합니다.
  - 이 cached base collection은 `frameRanges`가 `nil`이므로 드래그 시작 전 위치를 담고 있으며, 결과적으로 1차 render tick에서 렌더링 primitives는 드래그 전 위치의 segment를 기준으로 그려지게 되며, 뷰 갱신/무효화가 정상 전파되지 않으면 Metal Canvas는 드래그 종료 직전의 마지막 렌더 상태를 유지하게 되어 빨간 점선 테두리 프리미티브가 stale chrome(잔상)으로 그대로 남는 현상이 유발될 수 있습니다.
- **키보드 hide 재등장 (stale focus loop) 원인 분석**:
  - `EditorCanvasView`에서 `finalizeKeyboardDismissIfNeeded()` 호출 시 `KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(...)` 정책에 의해 `shouldFinalize`를 판정합니다.
  - explicit hide를 수행할 때 `shouldFinalize`가 `false`가 되어 `did_hide_preserved` 상태로 유지될 경우, `EditorCanvasView+Keyboard.swift` 내의 `preserveRecentTimelineFocusGraceKeyboardCollapse(...)`가 작동하게 됩니다.
  - 이때 `preservedPendingTimelineFocusSegmentID`가 존재하고 시스템 업타임 기준 1.5초 이내라면 `shouldRestorePendingTimelineFocusAfterPreservedKeyboardHide`가 `true`를 반환합니다.
  - 이로 인해 `shouldRearmFocus = !textInputNavigationController.isBoundaryDragKeyboardPreservationActive` 조건(드래그가 이미 끝났으므로 active가 아님)에 따라 `prepareFastNavigationFocusAcquisition` 및 `scheduleDeferredSubtitleEditTextFocus`가 호출되어, explicit hide 도중 혹은 완료 시점에 포커스를 부적절하게 다시 획득하게 되고, 결과적으로 키보드가 다시 올라오는 stale focus loop 현상이 발생합니다.

defer:
- 없음 (리뷰 및 원인 분석 테스크이므로 보완 구현이나 작업 연기 불필요)

덱스 확인 포인트:
- **stale chrome 방지**:
  - `blockCache` (SubtitleFrameTrackBlockCache)의 Key에 `frameRanges == nil` 인지 여부나 preview 상태의 만료 토큰을 추가하여, 드래그 종료 시 1차 렌더 틱에서 stale base collection이 재사용되는 것을 방지해야 합니다.
  - 또는 드래그가 완료되었을 때 비동기 업데이트 완료 전까지 `boundaryDragPreviewFrameRanges`를 임시 상태로 유지하거나, `clearBoundaryDragPreview`를 최종 모델 갱신 콜백 이후 시점으로 동기화하는 결합이 필요할 수 있습니다.
- **stale focus loop 방지**:
  - `EditorCanvasView`의 `finalizeKeyboardDismissIfNeeded`에서 explicit hide 인텐트가 진행 중일 때는 `preservedPendingTimelineFocusSegmentID`를 즉시 `nil`로 클리어하거나, `preserveRecentTimelineFocusGraceKeyboardCollapse` 진입을 원천 차단하여 포커스 재획득 타이머가 돌지 않도록 보완이 필요합니다.
