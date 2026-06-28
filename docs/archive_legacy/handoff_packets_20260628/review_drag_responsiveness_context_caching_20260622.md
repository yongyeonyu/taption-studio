DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: subtitle drag responsiveness performance & SubtitleFrameTrackGestureManager move/selection drag performance
읽은 파일:
- [SubtitleFrameTrackGestureManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [SubtitleBoundaryDragging.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryDragging.swift)

결론:
자막 드래그 반응성을 개선하기 위해 `onChanged` 주기 내의 O(N) 전체 순회 연산을 `SubtitleBoundaryDragContext` 캐싱을 통해 O(1) 수준으로 최적화하는 계획은 매우 타당합니다. 다만, 드래그 세션 중단(.cancelled), Undo/Redo 개입, 혹은 Autosave 복원으로 인해 원본 subtitles 배열이 변경되었을 때 캐시가 즉시 해제되지 않으면 데이터 오염(P0 - State Corruption)을 유발할 수 있습니다. 무거운 디버그 로깅 필드 직렬화 연산의 조건부 지연 및 캐시 소멸 계약을 보장하는 설계로 Accept 판정을 내립니다.

findings:
### 파트 1: onChanged 제스처 주기 내 병목 요인 분석
- **전체 Subtitles Mutation 및 중복 연산:**
  - `updateBoundaryDrag` 실행 시, 매 드래그 틱마다 `SubtitleSegmentMergeProposal.resolveForDrag`, `SubtitleBoundarySnapFeedback.resolve`, `adjustedFrameRanges` 등이 전체 자막 리스트를 순회하며 O(N)으로 작동해 프레임 드랍을 유발합니다.
- **실시간 디버그 로깅 필드 포맷팅 병목:**
  - `signature != lastBoundaryDragDiagnosticSignature` 분기로 실제 파일 로그 쓰기는 가드하고 있으나, 분기 외부에서 `baseBoundaryDragFields` 및 JSON 딕셔너리를 구성하는 무거운 텍스트 직렬화 및 필드 병합 연산이 매 프레임 동기적으로 수행되고 있습니다.
  - *개선 제안:* 필드 구성 코드를 signature 불일치가 감지된 분기 내부(`if signature != ...`)로 전부 이동시켜 평소 드래그 틱 부하를 최소화해야 합니다.
- **Autosave 및 History 중복 트리거:**
  - 드래그 `.changed` 상태 도중에는 임시 뷰포트 드로잉 영역이므로, 실제 로컬 저장용 sidecar sync나 autosave 덤프 연산이 비동기적으로도 트리거되지 않도록 철저히 차단하고 `.ended` 커밋 시점에만 1회 호출되어야 합니다.

---

### 파트 2: SubtitleBoundaryDragContext 캐싱 도입 리스크
- **Stale Context Reset 누락 리스크 (P0):**
  - 드래그 시작 시점의 adjacent segment 인덱스 및 시간 경계를 캐싱해 `update/finish`에서 재사용할 때, 제스처가 취소되는 경우(`UIGestureRecognizer.State.cancelled` 예: 전화 수신, 모달 출현)에 `cachedDragContext = nil` 처리가 누락되면 다음 드래그 시 잔상이 튀게 됩니다.
  - *수정 가이드라인:* `clearBoundaryDragPreview()` 및 `cancelBoundaryDrag()` 내부에 `cachedDragContext = nil` 구문이 반드시 명시적으로 연동되어야 합니다.
- **동적 자막 개수 변화 개입 차단:**
  - 드래그 세션이 유지되는 짧은 시간(수 초) 동안에는 외부 노티피케이션이나 메인 데이터 세션 싱크에 의한 자막 변경이 개입하지 못하도록 제스처 트랙 잠금 상태를 유지해야 합니다.

### 파트 3: Hold/Accept 판단
- **판정:** **ACCEPT (with clean-up context reset guarantee)**
- 캐싱 로직 자체의 계산적 무결성과, 제스처 해제/취소 시의 캐시 강제 무효화 계약만 지켜진다면 드래그 응답 드랍률을 획기적으로 낮출 수 있어 적극 권장합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `clearBoundaryDragPreview` 내부에 새롭게 도입할 `cachedDragContext = nil` 무효화 가드가 제대로 매핑되었는지 덱스 머지 전 교차 검증.
2. 로깅 필드 생성(`baseBoundaryDragFields`) 로직을 진단 시그니처 체크 가드 내부로 캡슐화 격리할 것인지 여부.
