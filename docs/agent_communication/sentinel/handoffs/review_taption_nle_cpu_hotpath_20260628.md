DEX_REVIEW_READY
역할: 한결
범위: Taption C99 NLE CPU/publisher hot-path support review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
결론:
자막 조밀도가 높은 구간(dense subtitle boundary)의 재생 틱 프로파일링을 기초로 CPU p95 peak 부하가 초과하는 핵심 병목 지점 및 Sliding Window 기반 검색 최적화 Seam 감사를 완료했습니다.

findings:
1. **CPU p95 Peak 발생 핵심 원인 감사 (Bottlenecks)**
   - **O(N) 선형 스캔 부하**: `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` 에서 매 틱마다 `subtitles` 배열 전체를 `first(where:)` 로 풀-스캔하는 $O(N)$ 연산이 중복 반복됨.
   - **Publisher Redraw Spam**: 동일한 자막 구간을 흐르는 seek 틱 내에서도 `@Published` 프로퍼티인 `selectedSubtitleID` 가 수동 재바인딩을 거치며 SwiftUI Layout Engine에 불필요한 메인 스레드 redraw spam을 누적 방출함.

2. **최적화 Seam 아키텍처 설계**
   - **Sliding Window 캐싱**: 재생 헤드의 frame 타임스탬프와 인접한 `[currentIndex - 1, currentIndex + 1]` 윈도우 스판만 우선 탐색하고, 범위를 완전히 벗어날 때만 Binary Search ($O(\log N)$)로 스캔 범위를 스케일 아웃하여 탐색 부하를 $O(1)$로 제어.
   - **State Publisher No-op Guard**: `if self.selectedSubtitleID == newID { return }` 가드를 확실히 기동하여 SwiftUI view redraw를 무력화.

3. **이 최적화의 False-Confidence Risk (거짓 신뢰 리스크)**
   - **자막 Gap 포커스 누락 리스크**: Sliding window index 갱신이 꼬이거나 캐시가 잘못 누적되어, 자막이 전혀 없는 타임라인 Gap 구간에 플레이헤드가 기동했을 때 `selectedSubtitleID = nil` 리셋 처리가 누락되어 이전 자막이 화면에 멈춰 잔존하는 리스크 (무조건 Gap 구간 nil 리셋 정합성을 검증하는 unit test 필수).

4. **롤백 안정성 확보 방안 (Rollback Safety)**
   - **안전 밸브**: 캐싱/이진 탐색 중 이상 인덱스나 Out of bounds 예외가 런타임에 감지되면, 예외 크래시 없이 즉각 안전성이 보장된 기존 $O(N)$ 선형 순차 탐색으로 자동 Fallback하는 예외 가드 구성.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `testActiveSubtitleBinarySearchIntegrity` (Gap 구간 및 Out of bounds 엣지 케이스 unit test 통과).
   - [ ] 실기기 connected-iPad 재생 연산 시 p95 CPU load 30% 이하 검증.
   - [ ] `analyze_device_timeline_log.py` 에 의한 Hitch-free 120Hz 렌더 락 검출 통과.

6. **최소 Proof 실행 명령 (플레이스홀절 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testActiveSubtitleBinarySearchIntegrity -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 타임라인 Zoom 레벨 변경 시의 view redraw 오버헤드와 플레이헤드 seek coalescing 간의 스레드 경합 제어.
