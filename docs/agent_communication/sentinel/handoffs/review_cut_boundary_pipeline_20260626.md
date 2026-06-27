# DEX_REVIEW_READY

## 역할
한결 (Architecture / Rollback / State ownership)

## 범위
optimize.md cut-boundary candidate pipeline owner audit

## 읽은 파일
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
- [SubtitleBoundaryAdjustment+Common.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift)
- [ContentViewModel+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Import.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)

## 결론
`cut-boundary candidate` 마이그레이션(Remaining Migration item 3)을 안정적으로 도입하기 위한 좁은 Taption 소스 상의 틈새(Seams)를 식별했습니다. 드래그 중인 120Hz 핫 렌더 루프(`updateBoundaryDrag`)에서 실시간 디코딩/분석이 전혀 돌지 않고 O(1)~O(log N) 탐색 성능을 보장할 수 있도록, 불변의 컷 저장소(Immutable candidate store)와 백그라운드 사전 스캔(Background pre-scan) 및 우선순위 스냅 시스템의 구조적 안착 방안을 정리했습니다.

---

## Findings

### 1. Immutable Cut Candidate Store를 위한 가장 좁은 Owner Seams
* **저장 위치**:
  * `ContentViewModel` 내에 `@Published var cutCandidates: [SubtitleBoundarySnapCandidate] = []` 프로퍼티를 추가합니다.
  * 이 컬렉션은 자막 드래그(Boundary resize / Segment move) 핫 패스 상에서 변경되지 않고 오직 조회만 수행되는 불변 스토어 역할을 담당하게 합니다.
* **임포트/적재 시점 (Seam)**:
  * **exact boundary (`cut_exact`)**: `ContentViewModel+Import.swift` 내 `replaceImportedSubtitles` 또는 companion roughcut metadata 로딩 시에 stitched cut metadata 배열을 로드하여 `cut_exact` 후보들로 초기 파싱해 채워넣습니다.
  * **detected boundary (`cut_detected`)**: 미디어(비디오) 로드 성공 시(`loadVideo` / `ContentViewModel+MediaOpen.swift`) background low-resolution pre-scan 비동기 태스크를 구동하고, 연산 결과 도출 시점에 `cutCandidates`에 스냅 후보를 한 번에 기록(commit)합니다.

### 2. cut_exact / cut_detected Snap Priority 설정
* **적용 범위**: `SubtitleBoundarySnapping.swift` 및 `SubtitleBoundarySnapFeedback.swift` 내의 `candidatePriority(_ kind: String)` 함수.
* **우선순위 맵 수정(제안)**:
  * `cut_exact`: **12** (playhead(11)보다 우선적으로 걸려야 하므로 최상위 지정)
  * `playhead`: **11**
  * `subtitle`: **10**
  * `gap`: **8**
  * `cut_detected`: **7** (gap(8)보다는 보수적이지만, vad(6)보다는 명확한 컷 스냅이 적용되어야 하므로 그 사이에 위치)
  * `vad`: **6**
  * `timeline`: **5**
```swift
private static func candidatePriority(_ kind: String) -> Int {
    switch kind {
    case "cut_exact": return 12
    case "playhead": return 11
    case "subtitle": return 10
    case "gap": return 8
    case "cut_detected": return 7
    case "vad": return 6
    case "timeline": return 5
    default: return 0
    }
}
```

### 3. Background Pre-scan Placeholder 및 Proof Logs
* **Pre-scan 구동 Seam**:
  * `ContentViewModel+MediaOpen.swift` 내의 비디오 로딩 완료 이후, Waveform Peak 빌드 스케줄링 시점에 백그라운드 우선순위 태스크로 스캔을 트리거합니다.
  * `CutBoundaryDetectionService.preScan(videoURL: URL) async -> [SubtitleBoundarySnapCandidate]` 플레이스홀더를 작성하고, 백그라운드 QOS로 HSV/luma histogram delta와 abrupt brightness delta 등의 경량 스캔 연산만 부분적으로 수행합니다. (Optical flow와 같은 무거운 알고리즘은 iOS에서 제외)
* **Proof Logs 계약**:
  * 스캔의 개시와 완료를 로깅하여, 자동화 분석 툴이 pre-scan 무결성을 수집할 수 있게 지원합니다.
  * `AutomationLogger.shared.log("cut_boundary_prescan_started", fields: ["video_url": ...])`
  * `AutomationLogger.shared.log("cut_boundary_prescan_completed", fields: ["candidate_count": ..., "duration_ms": ...])`

### 4. Drag-time Decode/Analysis = 0 Proof 보장
* **메커니즘**:
  * 드래그 도중 호출되는 `updateBoundaryDrag` 패스에서 `SubtitleBoundarySnapFeedback.resolve`를 통해 `SubtitleBoundarySnapping.candidates` 및 `snapResult`가 구동될 때, 새로운 candidate 스캔 분석이나 AVAssetImageGenerator를 이용한 동적 프레임 디코딩 코드가 절대로 개입하지 못하게 설계합니다.
  * `snapResult` 내의 `firstCandidateIndex` 함수(이진 탐색, O(log N))로만 불변의 `cutCandidates`를 단시간에 검색하도록 국한합니다.
* **Proof Logging**:
  * 드래그 틱 루프에서 비디오 프레임 디코딩이나 디스크/메모리 상의 프레임 버퍼 dynamic scan 분석 API가 구동될 경우, `Assertion` 또는 경고 로그(`"drag_time_analysis_violation"`)를 발동하여 드래그 중 연산 횟수가 `0` 임을 로그로 증명합니다.

---

## Defer & Adopt/Hold Risks

* **Adopt Risks (채택 리스크)**:
  * **오스냅(Over-snapping) 위험**: 액션이 역동적인(fast cuts) 영상에서는 `cut_detected` 포인트가 과도하게 촘촘히 잡혀, 자막을 1~2프레임 미세 조정하고 싶을 때 자꾸 컷 경계에 마그네틱 스냅이 고정되는 조작감 퇴보가 발생할 수 있습니다.
  * **백그라운드 스레드 경합**: 미디어 오픈 직후 파형Peaks 구성 태스크와 컷스캔 태스크가 동시 병렬 구동될 때, 구형 기기(non-M1)에서 CPU 부하가 폭증해 순간적인 UI 프리징(Hitch)이 유발될 수 있습니다.
* **Hold Risks (보류 리스크)**:
  * **드래그 중 CPU p95 폭증 및 프레임 드랍**: 스캔을 백그라운드로 보류하지 않고 드래그 핫 패스에서 온디맨드 형태로 실시간 디코딩/분석을 실행할 경우, 120Hz Promotioncadence의 visual 프레임 드랍이 무조건 수반됩니다.

---

## 덱스 확인 포인트 & Focused Tests

* **focused tests 설계**:
  * `SubtitleBoundarySnappingTests`: 정렬된 불변 컷 경계 리스트(`cut_exact`, `cut_detected`)가 포함되었을 때 이진 탐색이 안정적으로 O(log N) 동작하는지 검증합니다.
  * `SubtitleBoundarySnapFeedbackTests`: 마그네틱 스냅 우선순위 피드백이 `cut_exact > playhead > subtitle > cut_detected` 스케일대로 올바르게 매핑되는지 검증합니다.
  * `CutBoundaryDetectionServiceTests`: 백그라운드 pre-scan 중 유저가 새 미디어를 다시 임포트하여 세션이 취소(Cancellation)될 때 OOM 및 스레드 누수 없이 즉각 해제되는지 라이프사이클을 테스트합니다.
