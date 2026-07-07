# [Owner Directive → Dex] Single-finger playhead drag 첫 반응 지연 수정 지시

- issued: 2026-07-07T14:50Z (KST 저녁)
- from: 대표님 (via Claude Code 매니저 채팅)
- to: 덱스 (Codex, 최종 구현/검증 owner)
- priority: high — 대표님이 실기기에서 "엄청 딜레이"로 직접 체감한 문제

## 문제

실기기 iPad에서 single-finger playhead drag의 첫 시각 반응이 p50 677ms / max 746ms.
같은 로그에서 pan은 47ms, twoFingerSlice는 51ms — playhead drag만 10배 이상 느리다.

- `gesture_intent_lock_ms` 185~266ms (의도 판별 대기) + 첫 visual callback까지 추가 ~450ms 지연.
- 일단 드래그가 시작되면 `touch_move_to_visual_ms` 1~3ms로 정상 → 렌더링 문제 아님, 제스처 시작 경로 문제.
- 드래그 도중에도 `touch_visual_callback_gap_max_ms` 254~678ms 간헐 히치 존재.

## 증거 (source of truth)

- 2026-07-07 연결 iPad 앱 컨테이너 `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/input.jsonl` (10:43~14:33, 29,649 events)
- `input_touch_trackpad_drag_summary` / `mode=singleFingerPlayheadDrag` 6건 전수:

| timestamp (UTC) | first_preview | intent_lock | move_to_visual | gap_max |
|---|---|---|---|---|
| 13:54:19.158Z | 677ms | 184ms | 1.4ms | - |
| 13:55:52.662Z | 193ms | 189ms | 2.1ms | 496ms |
| 14:14:00.354Z | 705ms | 189ms | 3.1ms | 254ms |
| 14:16:59.260Z | 26ms | 24ms | 1.8ms | 678ms |
| 14:29:29.250Z | 746ms | 185ms | 2.0ms | 312ms |
| 14:29:57.880Z | 270ms | 266ms | 3.5ms | 471ms |

혐의 제외 확인: playback toggle→playing p50 129ms/max 172ms 양호, pan/scrub move_to_visual p95 4.9ms 양호, 2초 이상 갭 214건은 전부 사용자 유휴로 프리즈 아님.

## 의심 owner

- `Taption/UX/Editor/TimelineTrackpadGesturePolicy.swift` — single-finger playhead 의도 판별 지연 창
- 첫 preview 발행 경로 (`TimelineTrackpadView.swift` / `TimelineTrackpadCompletionPolicy.swift` 인접)
- ⚠️ 전부 "건드리지 말아야 할 영역" 목록에 포함 — 수정 전 계획을 대표님께 먼저 확인받을 것.

## 요청 (실행 규율)

1. 재현 → 경쟁 3가설: (a) 의도판별 타이머/lock 창, (b) 첫 commit 스로틀, (c) long-press 인식 대기.
2. 각 가설을 가장 싸게 구분하는 측정부터 실행 (기존 drag_summary 필드 활용 가능).
3. UI/UX 동작 계약(제스처 의미, 오인식 방지)은 변경하지 말고 첫 반응 latency만 단축.
4. 검증은 cheapest-first: focused test → build → 연결 iPad에서 동일 로그 필드로 before/after 비교 (first_preview p50 목표 <100ms, pan과 동급).
5. 완료 시 결론 우선 closeout + 이 파일에 판정(채택/수정채택/보류/폐기) 기록.
