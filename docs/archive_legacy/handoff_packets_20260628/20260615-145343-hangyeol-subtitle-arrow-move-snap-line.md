# DEX_REVIEW_READY

- **역할**: 한결 (architecture / rollback / state ownership)
- **범위**: subtitle arrow move snap line
- **읽은 파일**:
  - [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
  - [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
  - [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
  - [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)

---

## 결론 및 Findings
자막 이동 시 자석 세기 설정과 무관하게 다음 자막 경계에 달라붙는 강제 스냅 증상 및 가이드라인 정체에 대한 검토 결과입니다. (구현 없음)

1. **표시 선의 정체**: 자막 드래그/이동 시 자석 스냅 상태를 나타내는 다이아몬드 스냅 가이드라인(`DiamondGuideLineView` 및 `TimelineDiamondHandleView.swift` 3라인)입니다.
2. **강제 붙음 Seam**: `SubtitleBoundarySnapFeedback.swift` 274라인 `attachedCandidateKind` 내부의 1프레임 이하 극접 조건식(`abs(range.startFrame - frame) <= 1`)입니다. 이 조건이 충족되면 자석 세기 임계치(`snapThresholdFrames`) 필터를 완전히 우회하여 강제로 자석 스냅 피드백을 발생시킵니다.
3. **가장 작은 Test/Fix 포인트**: `SubtitleBoundarySnapFeedback.swift` 내 초밀접 접착 판단 기준거리(1프레임)에도 자석 감도 가중치(`magnetSnappingStrengthStep`)의 크기 제한 필터를 결합 적용하게 보정하고, `SubtitleBoundarySnappingTests.swift`에 감도가 최하인 조건에서 1프레임 이하 근접 시 스냅되지 않음을 단언(Assert) 검증하는 테스트 케이스를 추가합니다.
