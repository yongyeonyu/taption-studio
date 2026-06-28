DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: quality audit / long-file refactor candidates (worktree update)
읽은 파일:
- [ios/Taption/UI/Release/ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ios/Taption/UI/Release/EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [ios/Taption/UI/Release/SubtitleMultilineUITextView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleMultilineUITextView.swift)

결론:
현재 로컬 워크트리의 수정 상태(dirty worktree: `ContentViewModel`, `EditorCanvasView`, `SubtitleMultilineUITextView`)를 바탕으로, 비대 파일 분리 후보 및 텍스트 뷰 포커싱 상태 이탈 리스크(State Ownership Risk)를 재진단하고 코드 draft 보완책을 도출했습니다.

findings:
1. **최신 워크트리 변경 기준 긴 파일 분리 후보 (Long-file Refactor Candidates)**
   - **`SubtitleMultilineUITextView.swift` 분리 (Custom Focus Proxy)**:
     - **현황**: 자막 에디터 내부의 다중행 텍스트 입력을 담당하는 `SubtitleMultilineUITextView`는 키보드 애니메이션 및 interaction delegate를 한 곳에서 비대하게 소유하고 있습니다.
     - **대책**: UITextView의 dynamic height resizing 및 line calculation 로직을 `SubtitleTextViewHeightResolver.swift` 유틸리티로 적출하여 텍스트 뷰 컴포넌트를 슬림하게 유지합니다.
   - **`EditorCanvasView.swift` (838줄) 분리 (Modal Container)**:
     - **현황**: 에디터 화면의 주 본체인 `EditorCanvasView`가 팝업 시트, 키보드 리프트 인셋 가드, 제스처 영역 배치를 한 프레임 루프에서 처리하고 있어 결합도가 큽니다.
     - **대책**: 에디터 상단 툴바 및 팝업 모달 관리부를 `EditorModalPresenter.swift` 및 `EditorToolbarWidget.swift` 로 완전 위임 분리합니다.

2. **텍스트 뷰 포커싱 롤백 및 상태 소유권 리스크 (State Ownership / Keyboard Dismissal)**
   - **위험**: `SubtitleMultilineUITextView` 가 런타임 재생 중 재생헤드 이동 신호를 받아 `selectedSubtitleID`가 변경될 때, 구 텍스트 뷰의 `resignFirstResponder`가 호출되는 순간에 즉각적으로 키보드가 해제(keyboard dismissal)되는 것을 막기 위한 focus transfer 타이머 락이 오작동하면 키보드가 롤백되어 숨겨지는 정합성 위배가 발생합니다.
   - **대책 (Draft Code)**:
     ```swift
     // SubtitleMultilineUITextView.swift
     func resignFirstResponderWithTransferGuard(pendingTargetID: SubtitleSegmentID?) {
         if let target = pendingTargetID {
             // targetID가 존재하여 focus 전이가 예약된 경우, 
             // resignFirstResponder 호출을 skip하고 새 text view의 becomeFirstResponder와 hot-swapping 연동
         } else {
             self.resignFirstResponder()
         }
     }
     ```

3. **드래그 릴리즈 프레임 롤백 리스크 (Rollback Risk)**
   - **위험**: `EditorCanvasView` 상의 제스처 드래그 연산 시, preview 연산을 위한 smoothed coordinate 프레임과 최종 손가락을 뗀 물리 릴리즈 프레임이 맞지 않아 미세 gap이 생기면 자막 경계 롤백 리액션이 활성화됩니다.
   - **대책**: `finishBoundaryDrag` 커밋 시점에 preview용 dynamic frame 갱신 노티를 즉시 차단(Lock)하고, snapshot raw frame을 커밋 스토어에 direct write하여 동기 정합성을 유지합니다.

defer:
- `SubtitleMultilineUITextView` 내의 Text Storage 및 NSLayoutManager 레이아웃 텍스트 컨테이너 구조를 완전히 커스텀 텍스트 파서로 교체하는 심층 작업은 post-v1으로 보류(defer)합니다.

덱스 확인 포인트:
- **키보드 유지 오버헤드**: 텍스트 뷰 간 포커스 이동 시 키보드가 내려가지 않도록 억제하는 transfer guard 연동이 런타임에 미세한 UI stutter(버벅임)를 유발할 경우, 차라리 100ms 가량의 시각적 fade transition 효과를 주는 것으로 타협할지 여부 결정 필요.
