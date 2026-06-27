DEX_REVIEW_READY
역할: 서린 (QA & False Confidence Audit)
범위: global-canvas scrub while timeline inline edit stays active review
읽은 파일:
- [SubtitleMultilineTextInputView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
- 글로벌 캔버스 스크러빙(`global-canvas scrub`) 시 시뮬레이터 로그에 `focus_retry_exhausted`가 기록되며 키보드가 사라지는 현상은, **"스크러빙에 의해 텍스트뷰 렌더가 파괴(dismantle)되었음에도 불구하고 뷰 모델의 editorMode가 여전히 편집 중 상태로 유지되어, 소멸된 UITextView가 becomeFirstResponder() 재시도를 반복하다가 실패하기 때문"**이다.
- 가장 좁고 안전한 해결책은 스크러빙이 발생하는 즉시 편집 세션을 명시적으로 날리는 **"선제적 Cancel Point"**를 심는 것이다.

findings:
1. **focus_retry_exhausted 발생 메커니즘**:
   - `SubtitleMultilineTextInputView.swift` 에는 `parent.isFocused`가 `true` 이고 윈도우에서 내려가지 않은 동안, 포커스 획득에 실패할 경우 `scheduleFocusRetry`를 통해 최대 5회 재시도하는 복구 쿼리가 내장되어 있음.
   - 사용자가 스크러빙을 시작해 뷰포트가 index 67 등으로 급격하게 이동하면, 기존 세그먼트의 `textView`가 윈도우에서 빠지거나(`textView.window == nil`) dismantle 됨.
   - 하지만 에디터 모드가 정리되지 않아 `parent.isFocused`가 계속 `true`로 공급되므로, 소멸해가는 `textView` 가 `becomeFirstResponder()`를 획득하기 위해 재시도를 반복하다가 결국 5회를 소진하고 `focus_retry_exhausted` 로그를 남긴 후 강제 붕괴됨.
2. **Narrowest Preserve-or-Cancel Point 제안**:
   - *위치*: `EditorCanvasView+Actions.swift` 의 `handleTimelineUserNavigationStarted()` 또는 `scrubGlobalCanvasTimelineNavigation()`
   - *설계*: 스크러빙/드래그 탐색이 시작되는 시점에 `textInputNavigationController.cancelPendingSubtitleEditorTransfer()`와 `dismissActiveSubtitleEditor()`를 동시 기동하여, 뷰포트 워프 전에 에디터 세션을 깔끔하게 정상 종료(`.normal` 모드로 강등)함.
   - 이로 인해 `parent.isFocused`가 즉시 `false`가 되어 뷰 소멸 도중 불필요한 포커스 재시도 루프가 차단됨.

defer:
- 스크러빙 시 텍스트 편집 모드를 유지해야 한다는 요구사항(Keeps Keyboard during scrub)이 기획상 존재하지 않는 한, 스크러빙 드래그 개시와 동시에 편집을 닫는 Cancel 설계가 아키텍처적으로 가장 깨끗하고 안전하므로 이를 추천하며, 별도 복합 유지 정책 구현은 디퍼할 것을 권장.

DEX 확인 포인트:
- **`dismissActiveSubtitleEditor` 안정성**: 스크러빙에 의해 dismiss 가 불릴 때, 기존 텍스트 수정 사항이 `ContentViewModel` 에 유실 없이 온전히 커밋(Autosave 포함)되는지 저장 흐름의 정적 정밀 조사가 필요함.
