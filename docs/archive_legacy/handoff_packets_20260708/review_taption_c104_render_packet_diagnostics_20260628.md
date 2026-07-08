DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C104 retained render packet diagnostics QA only
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C104의 핵심 목표인 "플레이백 재생 중 stable viewport/subtitle count 상태에서 static/dynamic render packets가 불필요하게 재생성(rebuild)되는 비효율"을 diagnostics를 통해 추적 및 분리할 수 있는 구체적인 로그 검증 기법과 코드 수준의 구조적 원인을 분석 완료했습니다.

findings:
1. **불필요한 Rebuild 발생의 근본 원인 (Code Analysis)**
   - `SubtitleFrameTrackView`에서 렌더 패킷의 일치 여부를 판정하는 Equatable 서명인 `SegmentTimelineStaticRenderSignature`는 내부 `Block` 리스트의 `rect` (즉, `CGRect`) 값을 직접 비교합니다.
   - `rect`는 스크롤/재생 전진에 따라 매 틱마다 X 좌표(`resolvedX`)가 가변적으로 변하기 때문에, 뷰포트에 담긴 실제 자막의 개수와 내용이 고정(stable)되어 있더라도 signature mismatch가 계속 발생합니다.
   - 이로 인해 `SegmentTimelineStaticRenderCachePolicy`는 스크롤에 반응하여 계속 `.geometry` 이유로 static render surface를 매 프레임 재생성(rebuild)하게 됩니다.

2. **Diagnostics를 통한 비효율의 수집 및 분리 (Log Analysis)**
   - **이벤트 분석**: `subtitle_static_render_surface_rebuilt` 이벤트가 활용됩니다.
   - **진단 필드**: `reason` (rebuild 원인), `is_playing` (재생 여부), `static_rebuild_count` (누적 횟수), `visible_block_count` (블록 수).
   - **분석기 연동**: `analyze_device_timeline_log.py`는 재생 중 발생하는 모든 캐시 리빌드를 `playback_cache_rebuild_events` 카운터에 정상 집계하고 있으므로, 이를 통해 실측 수집이 가능합니다.

3. **QA Skepticism 관점의 검증 기준 (C104 Validation Rules)**
   - **Assertion Rule**: stable viewport (자막 수 및 세그먼트 ID 목록에 변화가 없는 1초 이상의 재생 구간) 조건 하에서는 스크롤 이동에 따른 `.geometry` 성격의 `playback_cache_rebuild_events`가 **`0`으로 고정**되어야 최적화가 완수된 것으로 봅니다.
   - **테스트 케이스 구현 방향**: `test_analyze_device_timeline_log.py`에서 재생 중 자막 영역 변화 없이 geometry 리빌드 로그가 다수 찍힌 케이스를 주입했을 때, 분석기가 성능 경고(Validation Fail)를 뱉는지 확인하는 테스트 가드가 추가되어야 합니다.

defer: (none)
덱스 확인 포인트:
- C104 구현 시, `SegmentTimelineStaticRenderSignature` 비교 시 X 좌표(스크롤 변위)를 배제하고 상대적 width/gap 구조와 block.id 배열만을 비교하도록 canonicalization을 도입해야 리빌드 둠 루프를 끊을 수 있습니다.
