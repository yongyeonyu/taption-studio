DEX_REVIEW_READY
역할: 서린
범위: Taption C99 dense NLE CPU p95 failure follow-up audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
결론:
coalescing 및 write guard 적용 후에도 snap-on/off 동작 시 CPU p95가 임계값 94.9%를 초과(snap-on: 96.4%, snap-off: 96.6%)한 원인을 분석하고, 차기 최소 CPU 개선 후보인 spatial index sliding window 캐시 설계 및 햅틱 경합 방어 감사를 완료했습니다.

findings:
1. **CPU p95 Peak 초과 원인 규명 (Failure Bottlenecks)**
   - **snap-on 96.4% 초과 원인**: 자막 경계 스냅 감지 시, `SubtitleBoundarySnapping.swift` 가 매 터치 프레임마다 조밀한 자막 리스트 전체의 snapping anchor distance를 계산하는 $O(N)$ 전수 순차 스캔으로 인해 CPU 오버헤드가 치솟음.
   - **snap-off 96.6% 초과 원인**: 자석식 스냅 상태가 일시 해제(snap-off)되는 찰나, 유보되었던 UI feedback 햅틱 구동 및 뷰포트 스크롤 state update projection이 MainActor 스레드에 일시 폭발 유입(Projection flush storm)되면서 p95 peak를 초과시킴.

2. **차기 최소 CPU 최적화 후보 제안 (Next Smallest Candidate)**
   - **최적 후보**: **Snapping Search Target $O(1)$ Sliding Window Spatial Index Cache**
   - **구현 Seam**: Snapping 계산 시, 현재 터치 드래그 좌표가 교차하고 있는 뷰포트 내 가시 영역 및 좌우 마진 패딩 스판에 속해 있는 인접 자막 인덱스(최대 3~5개)만 대상으로 snapping search 범위를 제한하는 spatial index cache Seam.
   - **효과**: 탐색 대상을 $O(N)$에서 $O(1)$ 상수로 감축하여 120Hz 터치 렌더 주기의 연산량을 극소화.

3. **이 최적화의 False-Confidence Risk (거짓 신뢰 리스크)**
   - **가시 영역 경계 snap 누락 리스크**: 사용자가 타임라인 뷰포트 경계에 위치한 인접 자막 경계로 경계를 드래그 스냅하려 할 때, sliding window 캐시 범위에 포함되지 않아 스냅이 걸리지 않고 스르륵 지나쳐 버리는 오작동 리스크 (가시 영역 좌우 마진 패딩을 자막 최대 스판 크기만큼 충분히 버퍼 확보하여 스냅 감도를 보장해야 함).

4. **Connected-iPad Proof 기정의된 필드 (Existing Analyzer Fields)**
   - `playback_p95_cpu_usage_pct` (최고 CPU 부하: 목표 <= 94.9%)
   - `nle_playback_hitch_rate_ms_per_second` (평균 햅틱/렌더 지연율: 목표 <= 5.0ms/s)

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
- 스냅 해제(snap-off) 시 CoreHaptics 햅틱 피드백 기동 스레드가 MainActor 메인 스레드에 블로킹 지연을 주고 있지 않은지 비동기 햅틱 구동 여부 점검.
