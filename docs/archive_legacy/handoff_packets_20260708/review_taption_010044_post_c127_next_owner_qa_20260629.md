DEX_REVIEW_READY
역할: 한결 (Systems Architect) & 서린 (QA Specialist) 통합 분석
범위: C128 playback boundary snapshot next owner QA & scripts validation matrix
읽은 파일:
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/FrameClockSync.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/test_analyze_device_timeline_log.py`

## 결론
- **최적 후보군 선정**: Milestone 01.00.44의 재생 틱 성능 개선(Hitch 제거)을 위해 **Candidate 1 (Stable Timeline Projection / Precomputed Playback Boundary Snapshot)** 도입 및 **Candidate 2 (Snapping Candidate Refresh Deferral)**의 병합 적용을 최적의 패스로 선정합니다. 코드 수정은 없습니다.
- **01.00.15 정렬 계약 준수**: 사전 계산된 자막 경계 스냅샷을 사용함으로써 메인 스레드 렌더링 틱에서의 UI 레이아웃 리플로우 및 불필요한 바인딩 연산을 우회하여 `grip desync = 0.0px`, `time widget >= 108.0pt`, `preview widget >= 240.0pt` 조건을 완벽히 충족합니다.
- **오픈 리스크 방어**: 점프(Seek), 루프 백(Loop back), 자막 데이터 편집 시 스냅샷 캐시를 안정적으로 무효화(Invalidate) 및 재배치(Reset)하는 동기화 메커니즘을 정의하였습니다.

---

## 1. 아키텍처 및 구현 설계 (한결 관점)
- **현상 및 병목**: 매 프레임 틱마다 `syncPlaybackActiveSubtitleIfNeeded`에서 수행하는 `O(log N)` 이진 검색과 선형 스캔이 60Hz/120Hz 주사율에서 메인 스레드 CPU 점유율을 가중시켜 미세한 프레임 드랍(Hitch)을 유발함.
- **해결 방안 (Playback Boundary Snapshot)**:
  - 재생 시작 시, 현재 자막 리스트의 모든 프레임 경계 범위를 단일 연속 인터벌 리스트(`[PlaybackBoundaryInterval]`)로 구성한 `PlaybackBoundarySnapshot`을 생성.
  - 현재 프레임이 `lastPlaybackActiveSubtitleProjection` 범위(`lowerBound <= frame < upperBound`)에 머물러 있는 동안에는 조회를 완전 바이패스하여 `O(1)`로 고속 재사용.
  - 범위를 벗어날 경우에 한해, 단방향 포인터(Interval Index)를 점진적으로 증가시켜 다음 경계 인터벌을 매칭함.
- **오픈 리스크 & 무효화 포인트**:
  - **Seek/Looping**: 사용자가 타임라인 스크러빙 또는 탭 등으로 타임라인을 점프하는 경우, 포인터의 순차 전제조건이 깨지므로 이진 검색을 수행하여 Snapshot 포인터를 강제 리셋해야 함.
  - **Dynamic Edits**: 재생 상태에서 자막 수정이 허용되는 조작 시 `invalidateSubtitleCaches()`를 통해 스냅샷을 폐기 및 재생 재시작 시점에 Rebuild하도록 설계.

---

## 2. QA 및 스크립트 검증 게이트 설계 (서린 관점)
- **필수 텔레메트리 필드 정의**:
  - `is_c128_playback_boundary_snapshot_active`: `true`
  - `c128_playback_boundary_snapshot_total_count`: 전체 자막 동기화 시도 횟수
  - `c128_playback_boundary_snapshot_hit_count`: 스냅샷 캐시로 즉시 조회 성공한 횟수
  - `c128_playback_boundary_snapshot_miss_count`: 스냅샷 영역을 벗어나 이진 검색/재정렬을 수행한 횟수
  - `c128_playback_boundary_snapshot_hit_ratio`: 캐시 히트율 (`hit_count / (hit_count + miss_count)`, 목표 `>= 0.95`)
- **필드 연결 누락 및 오작동 위험성 (Field Wiring Risks)**:
  - **Zero Division**: 자막이 전혀 없는 빈 프로젝트이거나 재생 시작 직후 즉시 정지할 경우 분모가 0이 되어 파이썬 분석기에서 예외가 발생할 위험. 분석기 단에서 `total == 0` 일 때 hit ratio를 `1.0` 혹은 `N/A`로 간주하도록 예외 처리 필수.
  - **Seek Miss Spike**: 드래그/스크러빙 중에는 대량의 캐시 미스가 발생하여 전체 히트율이 95% 미만으로 떨어지는 False Fail 위험. 재생 상태(`isPlaying && !isScrubbing`)인 틱만 수집하도록 제한하거나 스크러빙 발생 윈도우의 레코드를 분석 필터링해야 함.
- **분석기 및 스크립트 수정 설계**:
  - `ios/Scripts/analyze_device_timeline_log.py`에 `--require-c128-playback-boundary-snapshot-evidence` 플래그 및 `--min-c128-playback-boundary-snapshot-hit-ratio 0.95` 검증 로직 추가.
  - `test_analyze_device_timeline_log.py`에 PBS 통과/거부 테스트 케이스(`test_c128_playback_boundary_snapshot_gate_passes`, `test_c128_playback_boundary_snapshot_gate_rejects_low_hit_ratio`) 설계.

---

## 3. Defer & 덱스 확인 포인트
- **Defer (제외)**: `shouldLocalizePlaybackBoundaryVisualTransaction` 등을 통해 자막 렌더 노드 그리기 최적화가 이미 구축되어 있으므로, 굳이 추가적인 레이아웃 무효화 격리 작업은 진행하지 않고 본 검증 최적화 항목에서 제외(Defer)합니다.
- **덱스 확인 포인트**:
  1. `ContentViewModel.swift` 내의 `invalidateSubtitleCaches()` 호출 시 `PlaybackBoundarySnapshot` 인스턴스가 즉시 `nil`로 할당 및 해제되는지 확인.
  2. `PlaybackSubtitleSync.swift` 내에서 `O(1)` 고속 매칭을 위한 단방향 포인터가 프레임 역행(Seek Back) 시나리오에서 이진 검색을 수행하여 정확한 구간 인덱스로 복귀하는지 유닛 테스트 케이스 실행.
  3. 파이썬 `test_analyze_device_timeline_log.py`를 실행하여 텔레메트리 미달 시 검증 스크립트가 리턴 코드 `5`와 함께 기대 에러 문구를 정상 출력하는지 검사.
