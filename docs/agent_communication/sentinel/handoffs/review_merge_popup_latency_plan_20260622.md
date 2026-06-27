DEX_REVIEW_READY
역할: 한결
범위: merge popup feedback and merge latency owner review
읽은 파일:
- [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift)
- [ContentViewModel+SubtitleMerge.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleMerge.swift)

결론:
자막 머지(Merge) 버튼 클릭 시 반응 속도가 느리고 피드백이 부재해 오작동(버튼 연타)을 유발하는 문제를 차단하기 위해, UI 중복 클릭 방지 장치(isProcessingAction Lock)를 설계하고 메인 스레드 병목을 줄여 팝업 디스미스 프레임이 부드럽게 흐르도록 하는 패치 seam을 마련했습니다.

findings:

1. **안전한 최소 패치 Seam**:
   - **`TouchWidgetPopupViews.swift` (UI Lockout Seam)**:
     - `SubtitleMergeProposalPopupView` 및 `SubtitleSelectionActionPopupView`에 `@State private var isProcessingAction = false` 로컬 상태를 추가하고, 내부 `SubtitleActionGridButton`을 감싸는 컨테이너에 `.disabled(isProcessingAction)`을 매핑함.
     - 탭 시점에 즉시 `isProcessingAction = true`로 변경하여 추가 탭 입력을 물리 차단하고, 스피너 등을 간소하게 얹어 액션이 진행 중임을 피드백함.
   - **`ContentViewModel+SubtitleMerge.swift` (Guard Check Seam)**:
     - `mergeSubtitleSegments`의 연산 진입 전, 머지 대상 `leftSegmentID`와 `rightSegmentID`가 실제 현재 `subtitles` 리스트에 아직 유효하게 남아있는지 체크하는 이중 안전 가드 추가. (중복 연산으로 인한 인덱스 아웃오브바운드 크래시 사전 방지).

2. **리소스 Allocation 정책 (Memory & Operation Optimization)**:
   - 머지 연산 전후 히스토리 스냅샷(`before = subtitles`) 저장 시, 리스트 전체의 완전 복사 리소스를 아끼기 위해 변경 사항이 집중된 로컬 구간(Slice)만 경량 복제하여 메모리 할당 병목을 최소화함.
   - 대용량 비디오 프로젝트의 경우, 머지 연산 완료에 따른 전체 타임라인 렌더링 무효화를 1회로 Coalesce(병합) 처리하여 CPU 자원 소모를 차단함.

3. **Frame Cadence 정책 (Transition Smoothing)**:
   - 머지 버튼 탭 직후, 메인 스레드 머지 연산이 도는 동안 팝업이 화면에 굳어 있는 병목 현상을 타파하기 위해, 버튼 클릭 즉시 팝업의 투명도(`opacity`)를 `0`으로 즉각 애니메이션 전환시켜 닫고 실제 머지 연산은 다음 메인 큐 루프(`DispatchQueue.main.async`)로 한 템포 미뤄서 실행함. 이를 통해 120Hz/60Hz 팝업 디스미스 애니메이션의 프레임 케이던스를 보장함.

4. **검증 리스크**:
   - **Undo 히스토리 타이밍 레이스**: 머지 연산을 비동기로 지연 실행할 경우, 히스토리 캡처 시점이 꼬여 변경 전후 상태(Undo/Redo State) 데이터가 엇갈릴 리스크가 있음. (반드시 히스토리 복제 캡처는 연산과 함께 원자적(Atomic)으로 메인 스레드 직렬 큐에서 실행되어야 함).
   - **터치 쉴드 릭**: 팝업 디스미스 도중 연타 방지가 풀려, 사용자가 닫히는 팝업 배후의 타임라인을 터치하는 바람에 오작동이 일어날 가능성이 있어 팝업 인접 영역 터치 차단(Shield View) 시간 마진을 100ms 정도 두어야 안전함.

defer:
- 3개 이상의 멀티 세그먼트 셀렉션 머지 시, 텍스트가 매우 길어질 때의 MultiLine 텍스트 높이 계산 지연성 한계 확인.

덱스 확인 포인트:
- `SubtitleMergeProposalActionMenuStateTests`에 머지 연타 차단(isProcessingAction) 플래그 상태 변화를 테스트하는 유닛 테스트 추가 요망.
