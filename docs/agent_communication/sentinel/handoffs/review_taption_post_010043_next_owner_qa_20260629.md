DEX_REVIEW_READY
역할: 한결 (Architecture Specialist)
범위: 01.00.44 post-C127 boundary snapshot next owner QA

## 1. 좁은 작업 범위
- **목표**: ACTION_ITEMS 3/22 `subtitle-boundary-playback-hitch` 해결을 위한 01.00.43 (C127) 이후의 다음 가장 작은 owner slice인 **C128 Playback Boundary Snapshot (PBS)** 최적화 설계 및 검증 계획 수립.
- **핵심 변경 대상**:
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
- **제외 범위**: Snapping Candidates의 경우 런타임 제스처(드래그, 스크롤 릴리즈) 시점에만 작동하며 재생 프레임 틱에서는 동작하지 않음이 확인되었으므로, 이번 재생 성능(Hitch 방어) 최적화 범위에서 명시적으로 제외하고 Playback Boundary Snapshot 도입에 집중합니다.

## 2. 읽은 파일
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift`
- `ios/Taption/UX/Release/FrameClockSync.swift`
- `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
- `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`

## 3. Findings or Draft (상세 아키텍처 분석 및 설계)

### 3.1 현황 분석 및 병목 원인
- 현재 재생 프레임 틱마다 `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` 내에서 `PlaybackSubtitleSync.activeSubtitleProjection(in:currentFrame:)`를 호출하여 자막 프로젝션을 검색합니다.
- 이 과정은 `FrameClockSegmentIndex.activeEntry(currentFrame:)`의 이진 검색(Binary Search)과 역방향 선형 검색(Backward linear scan)을 매 틱(60fps/120fps)마다 호출하므로 메인 스레드에 지속적인 CPU 연산 부하를 줍니다.
- 재생 중에는 자막 데이터(자막 경계 및 텍스트)가 완전히 고정되어 있으므로, 굳이 이진 검색을 매 프레임 반복할 필요가 없습니다.

### 3.2 C128 Playback Boundary Snapshot (PBS) 도입 설계
- **개념**: 재생이 시작되거나 자막 인덱스가 변경될 때, 자막의 모든 시작/종료 프레임 경계와 매칭되는 프로젝션 정보를 미리 정렬된 Snapshot 배열로 구성합니다.
- **자료구조**:
  ```swift
  struct PlaybackBoundaryInterval: Equatable, Sendable {
      let startFrame: Int
      let endFrame: Int
      let projection: FrameClockSegmentProjection?
  }
  struct PlaybackBoundarySnapshot: Equatable, Sendable {
      let intervals: [PlaybackBoundaryInterval]
  }
  ```
- **조회 최적화 (\(O(1)\) Fast Path)**:
  - 현재 재생 프레임이 `lastPlaybackActiveSubtitleProjection` 범위(`lowerBound <= currentFrame < upperBound`) 내에 있는 동안에는 **이진 검색을 전면 생략(Bypass)**하고 기존 프로젝션을 즉시 재사용합니다.
  - 범위를 벗어난 경우에만 Snapshot 배열에서 다음 경계 인터벌을 가져옵니다. 재생은 순차적으로 진행되므로 순차 포인터(Interval Index)를 증가시켜 \(O(1)\) 단방향 탐색으로 다음 프로젝션을 즉시 갱신할 수 있습니다.

## 4. Validation or Proof Status (검증 계획)
- **텔레메트리 필드 정의**:
  - `is_c128_playback_boundary_snapshot_active`: `true` (PBS 기능 활성화 여부)
  - `c128_playback_boundary_snapshot_hit_count`: 기존 프로젝션을 재사용하여 이진 검색을 회피한 프레임 수
  - `c128_playback_boundary_snapshot_miss_count`: 경계를 넘어 Snapshot 인터벌을 갱신한 횟수
  - `c128_playback_boundary_snapshot_hit_ratio`: `hit_count / (hit_count + miss_count)` (목표치 >= 95%)
- **계약 보존**:
  - `playhead_grip_line_desync_px_max`: `0.0px` (재생/정지 중 타임라인 데드라인 정렬 유지)
  - `widget_width_violations`: `0` (TimeWidget 및 SubtitlePreview 규격 보존)
- **자동화 검증**:
  - `run_nle_validation_matrix.sh`를 구동하여 snap-on/off 상황에서 `nle_playback` 매트릭스의 frame drop 및 p95 CPU 부하 테스트(Target CPU p95 < 55.0)를 검증합니다.

## 5. Open Risk (오픈 리스크)
- **재생 중 스크러빙/점프**: 사용자가 타임라인을 터치하여 스크러빙하거나 재생 중 다른 구간으로 점프(seek)하는 경우, 순차 포인터의 범위 가정이 깨지므로 이진 검색을 통해 Snapshot 인터벌 포인터를 강제로 재배치(Reset)하는 예외 처리 분기가 완벽히 동기화되어야 합니다.
- **자막 내용 수정**: 재생 중 자막 텍스트나 경계를 수정할 경우 Snapshot이 즉시 무효화(Invalidate/Rebuild)되어야 합니다.
