DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: quality audit / long-file refactor candidates
읽은 파일:
- [docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md)
- [ios/Taption/UI/Release/ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)

결론:
긴 파일들에 내포된 **Facade 상태 집중 결함**을 해소하기 위한 3대 리팩토링 분리 후보를 선정하고, 런타임 재생 중 키보드 유실 등 **상태 소유권 리스크(State Ownership Risk)**와 프레임 롤백에 따른 **자막 경계 1프레임 틈(gap) 유출 오정합(Rollback Risk)**에 대한 아키텍처적 방어 체계를 진단했습니다.

findings:
1. **긴 파일 분리 리팩토링 후보 (Long-file Refactor Candidates)**
   - **후보 1: `ContentViewModel.swift` (1,091줄)**
     - **문제**: 프로젝트 브라우저, 히스토리, 파일 선택, 팝업 바인딩까지 Facade 역할을 비대하게 겸임하고 있습니다.
     - **분리 방안**: `ContentViewModel+ProjectState.swift` 로 확장 분리하여 물리 파일 입출력 및 최근 열람 프로젝트(`RecentProjectStore`) 캐싱 로직만 뷰 모델에서 떼어냅니다.
   - **후보 2: `SubtitleVideoExportRenderer.swift` (1,355줄)**
     - **문제**: AVAssetWriter 비동기 믹싱 파이프라인과 CoreGraphics 텍스트 비트맵 렌더러가 뒤섞여 코드 라인을 증폭시킵니다.
     - **분리 방안**: `SubtitleVideoExportRenderer+PixelGenerator.swift` 로 드로잉 루틴을 분리하여 뷰포트 기하 연산만 단독 소유하게 격리합니다.

2. **상태 소유권 리스크 (State Ownership Risk)**
   - **문제 (키보드 이탈 레이스)**: 재생헤드가 타임라인을 가로지르며 `selectedSubtitleID`가 변경될 때, 구 텍스트 뷰의 비동기 `blur` 해제 타이머와 새 텍스트 뷰의 `becomeFirstResponder` 사이에서 pending transfer 락이 충돌하여 소프트웨어 키보드가 불시에 완전히 내려가는(Resign) 현상이 발생할 수 있습니다.
   - **대책 (Draft Code)**:
     ```swift
     // ContentViewModel.swift L573 부근
     func prepareTextEditingTransfer(to nextID: SubtitleSegmentID) {
         self.pendingSubtitleEditorTransferTargetID = nextID
         // 키보드 해제 감시 타이머의 triggerDismiss를 transfer 완료 시점까지 hold
     }
     ```

3. **롤백 리스크 (Rollback Risk)**
   - **문제 (경계 드래그 롤백)**: 화살표 드래그 종료 시점(`finishBoundaryDrag`)에 preview를 위해 보정해 두었던 smoothed frame과 유저가 실제 손가락을 뗀 시점의 raw frame 사이에 불일치가 생겨, 릴리즈 시에 1프레임 틈(gap)이 발생하거나 직전 정상 위치로 롤백(Rollback)되어 튕기는 오작동이 유발됩니다.
   - **대책 (Draft Code)**:
     ```swift
     // SubtitleBoundarySnapping.swift
     func commitBoundaryDragSession(rawReleaseFrame: FrameIndex) {
         let snapshotLockedFrame = resolveMagnetSnap(for: rawReleaseFrame)
         // preview state 갱신 스레드를 잠금(Lock)하고 snapshotLockedFrame으로 강제 동기화 커밋
     }
     ```

defer:
- 뷰 모델의 UI 상태(Published state)를 전량 Redux-style Reducer 구조로 개편하여 Immutable State Machine을 만드는 아키텍처 전환은, 릴리즈 안정성 훼손 방지를 위해 post-v1으로 보류(defer)합니다.

덱스 확인 포인트:
- **리팩토링 실행 타이밍**: v1 공개 릴리즈 이전 빌드가 Valid 상태인 현 시점에 1,000줄 이상 파일 분리(Refactoring) 작업을 물리적으로 단행할 것인지, 혹은 v1 출시 후 roadmap 개발 단계에서 안전하게 이관할 것인지의 일정 정책 결정 필요.
