DEX_REVIEW_READY
역할: 서린
범위: silence-segment snap vs magnet gating
읽은 파일:
- ios/Taption/UX/Release/SubtitleBoundarySnapping.swift
결론:
- 마그넷 스냅(자석 기능)이 꺼져 있을(`enableMagnetSnapping == false`) 때도 무음 구간 경계선(Silence segment boundary)을 넘어가는 경우(crossing)에는 경계선에 스냅/강제 정렬(attach)되어야 하지만, 현재 구현은 마그넷 변수 하나로 모든 스냅을 일괄 게이팅하여 스냅이 완전 비활성화되는 구조적 문제가 있습니다.

findings:
1. **문제의 조건 및 소스 위치**:
   - 파일: [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
   - 소유 함수: `SubtitleBoundarySnapping.snapResult(...)` (line 42)
   - 게이팅 조건 (lines 55-61):
     ```swift
     guard enableMagnetSnapping else {
         return SubtitleBoundarySnapResult(
             requestedFrame: requested,
             snappedFrame: requested,
             candidate: nil
         )
     }
     ```
     이 조건문으로 인해 `enableMagnetSnapping`이 `false`이면 무음 경계 후보군(`candidates` 중 `silence` 또는 `gap` 유형)이 존재하더라도 스냅 검사 자체를 생략하고 즉시 바이패스합니다.
2. **거짓 신뢰(False-Confidence) 위험**:
   - 단위 테스트에서 대부분 `enableMagnetSnapping = true` 상태로 자석 스냅 성공을 단언하고 있기 때문에, 테스트 스위트는 모두 성공(Green)하지만 실제 사용자 인터랙션 중 자석 기능을 껐을 때 무음 세그먼트 경계 스냅이 작동하지 않는 기획 결함이 검출되지 않습니다.

defer:
- 마그넷이 꺼져 있을 때만 예외적으로 무음 경계(`isGap` / `silence`) 스냅 강도를 다르게 적용하거나, `candidates` 필터링에서 무음 경계 스냅을 별도로 분리하는 리팩토링 검토.

덱스 확인 포인트:
- `enableMagnetSnapping`이 `false`일 때도 무음 경계 스냅을 허용하기 위해, `snapResult` 내부의 `guard enableMagnetSnapping` 게이팅을 후보군의 유형(`candidate.kind == "gap"`)에 맞추어 분기 처리하는 방식을 덱스가 직접 적용할 수 있습니다.
