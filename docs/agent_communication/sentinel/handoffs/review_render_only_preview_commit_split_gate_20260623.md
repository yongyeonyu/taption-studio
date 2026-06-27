DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Fixture Truth)
범위: render-only preview commit split gate
읽은 파일:
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift)
- [ContentViewModel+ImportCorrection.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift)

결론:
`AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1` 최적화 하에서 임시 프리뷰(`subtitleDragPreviewSubtitles`)와 원본 모델(`subtitles`)을 완전히 분리할 때, **(1) Undo/Redo 시의 임시 프리뷰 stale 잔존 위험, (2) 임시 드래그 도중 자동 저장(Autosave) 시의 원본/프리뷰 데이터 정합성 괴리** 등의 거짓 확신(False Confidence) 위험 요소를 확인했습니다.
이를 해결하기 위해, Undo/Redo/Delete/Merge 등 모델 상태 변경 작업 직전에 동기식으로 `clearSubtitleDragRenderOnlyPreview()`를 강제 소거하는 Seam을 확보하고 이를 가드하는 Focused Test Suite를 구축해야 합니다.

findings:

### 1. 주요 거짓 확신 및 stale 캐시 잔존 위험 요인 분석

*   **Undo/Redo 시 Stale Visual Preview 위험 (심각)**:
    *   *분석*: `ContentViewModel+SubtitleEdit.swift` 내의 `undoSubtitleEdit()` 및 `redoSubtitleEdit()` 함수는 원본 `subtitles` 모델만 이전 히스토리 스냅샷으로 롤백시키고, 임시 오버라이드 캐시인 `subtitleDragPreviewSubtitles`를 소거(`nil` 처리)하지 않습니다.
    *   *위험*: 임시 드래그 중에 단축키 등으로 `undo`를 실행했을 때, 원본 모델은 정상 롤백되었음에도 화면에는 여전히 드래그 캐시(`subtitleDragPreviewSubtitles`)가 우선적으로 렌더링(`timelineSourceSubtitles`에 의해 우선 반환)되므로, 사용자의 화면에는 아무런 변화가 보이지 않는 치명적인 Visual Stale 버그가 발생합니다.
*   **Autosave 시의 원본 무결성 보존 상태 검토**:
    *   *분석*: `srtExportContent(for:)` 및 `performAutosaveBackup`은 `subtitles` 원본을 전처리해주는 `correctedSubtitlesForCurrentFPS()` 함수만 호출하므로, 임시 프리뷰 데이터가 디스크 백업 파일에 영구 오염(File contamination)되는 위험은 정상적으로 예방되어 있습니다.
    *   *위험*: 그러나 드래그 임시 상태에서 자동 저장 백업이 트리거되면, 화면상의 프리뷰(미니맵, 타임라인) 모습과 실제 디스크에 저장되는 백업본 간에 1프레임 미세 지오메트리 차이가 발생하여 복원 시 시각적 괴리가 생깁니다.

---

### 2. 제안하는 focused test 케이스 후보 (Unit Tests)

stale 캐시와 기능 회귀를 방지하기 위해 다음 3종의 focused unit test를 수립할 것을 제안합니다.

*   **`testUndoRedoClearsSubtitleDragPreviewSubtitles`**:
    *   *검증 포인트*: 임시 드래그 캐시(`subtitleDragPreviewSubtitles != nil`)가 설정된 상태에서 `undoSubtitleEdit()` 또는 `redoSubtitleEdit()`를 호출했을 때, 캐시가 즉시 `nil`로 소거되고 타임라인 캐시 무효화가 정상 동작하는지 Assert.
*   **`testAutosaveDuringDragPreservesModelIntegrity`**:
    *   *검증 포인트*: 드래그 프리뷰 활성화 상태에서 `performAutosaveBackup`을 직접 트리거하여 파일에 작성된 srt의 내용이 드래그 도중의 파손 상태가 아닌, 순수 원본 `subtitles`만을 무결하게 담고 있는지 단정.
*   **`testDeleteOrMergeResetsDragPreviewState`**:
    *   *검증 포인트*: 자막 병합(`merge`) 또는 삭제(`delete`) 시점에 `clearSubtitleDragRenderOnlyPreview()`가 먼저 선제 구동되어 stale 잔상이 화면에 남지 않음을 보증.

---

### 3. 덱스(DEX) 확인 포인트 및 소스 이음새 (Code Seam)

*   `ContentViewModel+SubtitleEdit.swift` 의 `undoSubtitleEdit()` 및 `redoSubtitleEdit()` 진입 시점에 아래 Seam을 삽입하여 강제 클리어를 수행해야 함을 권장합니다.
    ```swift
    // Seam: Clear temporary drag previews prior to applying undo/redo history rollback
    clearSubtitleDragRenderOnlyPreview()
    ```
