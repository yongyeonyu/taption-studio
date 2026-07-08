DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.45 C129 playback deferral implementation QA & Skepticism
읽은 파일:
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/run_changed_feature_device_validation.py`
  - `ios/Scripts/run_nle_validation_matrix.sh`

## 결론
01.00.45 C129 playback deferral 최적화 구현은 텔레메트리 지표 카운트가 정상 측정되지만, 실제로는 `timelineCache` 무효화 시점이 앞당겨져 캐시 리빌드가 유예 없이 동기식으로 즉시 발생하는 치명적인 우회 버그가 존재합니다. Scrub, Touch-down, Playback Stop 시점의 flush 동작과 playhead widget의 min width 제약은 정상적으로 설계되어 작동하지만, 최적화가 유효하려면 반드시 캐시 무효화 선행 순서를 교정해야 합니다. 디바이스 검증 게이트(analyzer gate)는 exit 5를 통해 엄격한 연결/잠금 검증을 강제하고 있습니다. 코드 수정은 없습니다.

---

## 1. Key Findings & Blocker 요인 (거짓 신뢰 위험 분석)

### 1.1 [Critical Bug] invalidateTimelineCache 캐시 선무효화 결함
- **현상**: `ContentViewModel.swift`의 `invalidateTimelineCache(defersPlaybackSnapshotDuringActivePlayback:)` 내부에서 `timelineCache = nil`이 조건문 분기보다 먼저 선행 호출되어, 최적화 유예 판단과 무관하게 즉각적으로 캐시가 동기 리빌드됩니다. (False Confidence의 원인)
- **오작동 시나리오**: `timelineCache`가 `nil`이 됨에 따라 다음 프레임 틱에서 `timelineDerivedState()`를 조회하는 즉시 `rebuildTimelineCache()`가 동기식으로 호출되어 무거운 리빌드 연산이 그대로 메인 스레드 상에서 실행됩니다.
- **결과**: `playbackDeferredTimelineCacheInvalidationCount` 카운터만 증가할 뿐, 실제로 캐시 재구축 연산은 유예되지 않는 심각한 구현 상의 거짓 신뢰(구현 유실) 결함입니다.

### 1.2 Scrub/Touch/Stop Flush 정합성
- timeline drag session 및 scrub frame 활성화 시 `shouldDeferPlaybackTimelineCacheInvalidation`이 false로 즉각 전환되며, playback 중지 시 `flushDeferredPlaybackTimelineCacheInvalidationIfNeeded`가 trigger되어 flush 안정성이 확보되었습니다.

### 1.3 Playhead/Widget 너비 규격 제약 검증
- `TimelinePlayheadView.swift` 및 `SubtitleSegmentRenderWindow.swift`에서 `minimumTimeWidgetWidth` (108) 및 `minimumSubtitleWidgetWidth` (240)가 `sanitizedWidth`와 `widthFloor`를 통해 안전하게 강제되어 오버플로우가 없는 한 우회되지 않습니다.

---

## 2. Defer & 덱스 확인 포인트
- **Defer (제외)**: (없음)
- **덱스 확인 포인트**:
  - `ContentViewModel.swift` 내부 `invalidateTimelineCache` 구현 내에서 `timelineCache = nil` 처리를 유예 조건 검사(`if defersPlaybackSnapshotDuringActivePlayback...`) 아래의 `else` 블록 혹은 `invalidatePlaybackTimelineSyncState()` 하위로 이관하여 최적화가 실제로 작동하도록 패치를 적용할 것을 제안합니다.
    ```swift
    private func invalidateTimelineCache(defersPlaybackSnapshotDuringActivePlayback: Bool = false) {
        if defersPlaybackSnapshotDuringActivePlayback,
           shouldDeferPlaybackTimelineCacheInvalidation {
            playbackHasDeferredTimelineCacheInvalidation = true
            playbackDeferredTimelineCacheInvalidationCount += 1
            return
        }
        timelineCache = nil
        invalidatePlaybackTimelineSyncState()
    }
    ```
