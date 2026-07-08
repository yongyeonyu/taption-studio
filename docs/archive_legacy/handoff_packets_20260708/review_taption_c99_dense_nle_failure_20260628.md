DEX_REVIEW_READY
역할: 서린
범위: Taption C99 dense NLE CPU p95 failure follow-up audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
결론:
coalescing 및 viewport write guard 도입 이후에도 snap-on/off 경합 하에서 CPU p95 failure가 여전히 높게 발생하는 원인을 규명하고, snap 롤백 밸브 및 QA 관점의 거짓 신뢰 방어 감사를 완료했습니다.

findings:
1. **CPU p95 Failure 원인 정밀 감사 (Root Causes)**
   - **Snap 연산의 O(N) 경합 부하**: 드래그 resize/move 무브 중 매 픽셀마다 snapping boundary anchor를 재탐색하기 위한 전체 자막 배열 $O(N)$ 검색 연산이 메인 스레드를 과점하여 프레임 드롭 가중.
   - **Viewport Write 충돌**: touch same-frame write guard 기동 시, SwiftUI의 뷰 계층 구조 렌더링 락 오프셋과 충돌하여 레이아웃 무한 리플로우 루프가 유발됨.

2. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **자석 snap-on 영구 고정 리스크**: 스냅 해제(snap-off) 임계치를 초과하여 사용자가 드래그를 마쳤으나, 렌더링 최적화 락의 딜레이로 인해 스냅이 씹히고 강제 snap-on 상태에 영구 고정된 채 뷰포트만 정상 통과로 판정되는 리스크.
   - **방어**: snap-off 임계 거리 초과 드래그 시 `snapped_anchor_id == nil` 상태에 확실히 진입했는지 검사하는 assert gate 결합 검증 필수.

3. **롤백 안정성 확보 방안 (Rollback Safety)**
   - **렌더 락 해제 복원 가드**: snap 연산 지연이 250ms 역치를 넘어서 메인 스레드를 블로킹할 조짐이 감지되면, 스냅 락을 즉각 해제(Bypass)시키고 부드러운 일반 드래그 스크롤로 복원 기동시키는 롤백 밸브 연동.

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `testSubtitleBoundarySnappingReleaseIntegrity` (snap-off 엣지 케이스 unit test).
   - [ ] 실기기 connected-iPad dense snap drag p95 CPU load 30% 이하 검증.
   - [ ] `analyze_device_timeline_log.py` 에 의한 Hitch-free 120Hz 렌더 락 검출 통과.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testSubtitleBoundarySnappingReleaseIntegrity -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- viewport write guard 가 다중 터치 제스처 시 충돌로 스크롤 레이아웃 바인딩을 강제 차단하지 않는지 멀티터치 간섭 감사.
