DEX_REVIEW_READY
역할: 서린 (QA Specialist / False confidence analyst)
범위: C124 post-C123 NLE owner QA skepticism (C124 static text surface pruning analyzer and iPad proof gate)
읽은 파일:
- `ios/Scripts/analyze_device_timeline_log.py`
- `ios/Scripts/test_analyze_device_timeline_log.py`
- `ios/Scripts/run_nle_text_visible_playback_probe.sh`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`

결론:
C124(static text surface pruning) 최적화 및 로깅 구조는 `SubtitleFrameTrackView.swift` 및 `SegmentTimelineChromeStyleResolver.swift`에 정상 반영되어 있고, `analyze_device_timeline_log.py`에 검증 규칙 역시 준비되어 있습니다. 그러나 세부적인 QA skepticism 분석 결과, 다음 3가지 핵심 취약점이 식별되어 최종 채택(Pass)을 유보하고 **"수정채택 (Accept with Edits)"** 조치를 권고합니다.
1. **C124 Analyzer 검증 규칙의 단위 테스트 전무 (False Confidence Risk - 상)**: analyzer 스크립트의 누락 필드, unknown owner, active ratio, drawn surface count 오작동을 사전에 가드할 테스트 장치가 없습니다.
2. **실기기 text-visible proof 스크립트의 검증 누락 (상)**: `run_nle_text_visible_playback_probe.sh` 에 C124 관련 검증 인자가 전혀 포함되지 않아 C123 canvas pruning 수치만 재증명하는 구조적 공백이 존재합니다.
3. **Playhead/Widget 01.00.15 계약 리스크 (중)**: 01.00.15 width guard(108.0/240.0)는 유지되나, 뷰포트 경계면 텍스트 pruning 연산 도중 display scale 차이에 의한 SwiftUI layout invalidation stall이 발생해 high-zoom active playback 시 playhead와 attached widgets 간의 desync(어긋남)를 유발할 위험이 있습니다.

findings:
1. **analyzer의 C124 실패 검증 및 False Confidence 분석**:
   - **C124 Unit Test 공백**: `test_analyze_device_timeline_log.py` 내에 C124 검증(필드 누락, unknown owner, active ratio, drawn overprune/underproof)에 대한 단위 테스트가 전혀 작성되어 있지 않아, validation 로직 검증의 False Confidence가 존재합니다.
   - **부분 필드 누락 미탐**: `analyze_device_timeline_log.py`가 `c124_required_field_counts[field_name] == 0`인 조건(at-least-once)만 체크하므로, 전체 세션 중 일부 프레임에서만 필드가 로깅되고 나머지는 전부 누락되더라도 패스 처리되는 위험이 있습니다.

2. **text-visible iPad proof의 검증 누락**:
   - 실기기 text-visible 검증 자동화 스크립트인 `run_nle_text_visible_playback_probe.sh`에 `--require-c124-...` 및 resolved/drawn/pruned/ratio 관련 수치 요구사항 인자가 전혀 지정되어 있지 않습니다.
   - 이로 인해 C124 static text surface pruning의 실기기 성능 결과는 게이트 검증을 거치지 않고 우회하게 됩니다.

3. **Playhead/Widget 01.00.15 계약 리스크**:
   - **Width Guard**: 01.00.15 width guard(time widget 108.0, preview widget 240.0)를 깨뜨리는 하드코딩이나 제약 조건 삭제는 없습니다.
   - **01.00.15 Desync**: `SubtitleFrameTrackView.swift`에서 `viewportStaticTextSourceRect`와 교차하는 surfaces만 pruning할 때, 뷰포트 edge 부근의 text rendering 삽입/삭제 과정에서 display scale 별 floating rounding 차이로 인해 SwiftUI layout invalidation stall이 발생할 수 있습니다. 이 latency는 고배율 재생(high-zoom active playback) 시 `playhead_grip_line_desync > 0.0px`를 유발해 line과 widgets 간의 어긋남을 초래할 소지가 있습니다.

defer:
- C124 검증 규칙을 실기기 proof 게이트에 통합하기 위한 `run_nle_text_visible_playback_probe.sh` 수정.
- `test_analyze_device_timeline_log.py`에 C124 validation assert failures를 검증하는 단위 테스트 케이스 4종 추가.

덱스 확인 포인트:
- `run_nle_text_visible_playback_probe.sh`에 다음 인자를 포함하여 실기기 text-visible proof를 다시 수행할 것을 요구합니다:
  `--require-c124-viewport-static-text-surface-pruning-evidence`
  `--min-c124-viewport-static-text-surface-pruning-active-record-ratio 0.8`
  `--min-c124-playback-static-text-resolved-surface-count 20`
  `--min-c124-playback-static-text-drawn-surface-count 1`
  `--max-c124-playback-static-text-drawn-surface-count 4`
  `--min-c124-static-text-surface-pruned-ratio 0.75`
- `test_analyze_device_timeline_log.py`에 C124 validation fail을 트리거하는 단위 테스트 추가 여부를 재확인해야 합니다.
