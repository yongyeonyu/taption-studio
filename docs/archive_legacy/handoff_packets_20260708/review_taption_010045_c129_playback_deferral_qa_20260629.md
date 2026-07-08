DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: 01.00.45 C129 playback deferral implementation QA

## 1. 좁은 작업 범위
- **목표**: 현재 dirty worktree에 적용된 C129 Playback Deferral (재생 중 비필수 작업 유예) 코드 및 검증 스크립트 최종 리뷰.
- **분석 파일**:
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/run_changed_feature_device_validation.py`
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/run_changed_feature_device_validation.py`

## 3. Findings (구현 결함 및 거짓 신뢰 위험 분석)

### 3.1 [Critical Bug] timelineCache 무조건 무효화 결함 (Implementation Bypass)
- **현상**: `ContentViewModel.swift` 내의 `invalidateTimelineCache(defersPlaybackSnapshotDuringActivePlayback:)` 함수 구현을 보면 다음과 같습니다:
  ```swift
  private func invalidateTimelineCache(defersPlaybackSnapshotDuringActivePlayback: Bool = false) {
      timelineCache = nil
      if defersPlaybackSnapshotDuringActivePlayback,
         shouldDeferPlaybackTimelineCacheInvalidation {
          playbackHasDeferredTimelineCacheInvalidation = true
          playbackDeferredTimelineCacheInvalidationCount += 1
          return
      }
      invalidatePlaybackTimelineSyncState()
  }
  ```
- **문제점**: `timelineCache = nil`이 조건문 판단 이전에 **무조건적으로 실행**됩니다.
- **오작동 시나리오**: `timelineCache`가 `nil`이 됨에 따라 다음 프레임 틱에서 `timelineDerivedState()`를 조회하는 즉시 `rebuildTimelineCache()`가 동기식으로 호출되어 무거운 리빌드 연산이 그대로 메인 스레드 상에서 실행됩니다.
- **결과**: `playbackDeferredTimelineCacheInvalidationCount` 카운터만 증가할 뿐, 실제로 캐시 재구축 연산은 유예되지 않는 **심각한 구현 상의 거짓 신뢰(구현 유실) 결함**입니다.

### 3.2 텔레메트리 검증 우회 위험
- 파이썬 분석기는 `c129_playback_cache_invalidation_deferred_count > 0` 여부만을 검사하므로, 카운터가 올랐다는 사실만으로 "캐시 무효화 유예가 성공적으로 작동했다"고 판단하여 패스시킵니다.
- 이는 실제 런타임에 성능 향상(Hitch 방어)을 주지 못함에도 불구하고 테스트가 패스하게 되는 전형적인 거짓 신뢰 게이트 요인입니다.

## 4. Validation or Proof Status (검증 제안)
- **코드 수정 방향 (덱스 검토 제안)**:
  - `timelineCache = nil` 호출을 `if` 조건문 아래의 `else` 블록 혹은 `invalidatePlaybackTimelineSyncState()` 내부로 이동시켜 실질적인 캐시 재구축 유예가 작동하도록 강제해야 합니다:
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
- **테스트 현황**:
  - `ios/Scripts/` 유닛 테스트는 253개 모두 정상 작동합니다. (테스트 메커니즘 정합성은 유지됨)

## 5. Open Risk (오픈 리스크)
- 현재 C129 구현은 겉보기(Telemetry Counter)로는 검증을 통과하지만 실제 메인 스레드 프레임 히치 방어에는 기여하지 못하고 있습니다. 덱스(Codex)는 커밋 승인 전 반드시 위 코드의 실행 순서 정정 및 유효성 검증을 마쳐야 합니다.
