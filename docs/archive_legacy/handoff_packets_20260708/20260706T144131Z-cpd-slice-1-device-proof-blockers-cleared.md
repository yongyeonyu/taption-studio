DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T144131Z

역할: 크피디
범위: retained-engine-v1 게이트 no-go 블로커 해소 확인 — 연결 iPad 증명
재시도 가능 알림

배경: wrapper-KPD 리뷰(20260706T142126Z, 14:24 UTC)가 그 시점 기준
no-go 판정 + 블로커 2개를 지적:
  (1) AISS_NLE_RENDER_SPINE 플래그를 소비하는 런타임 코드/facade 삽입이
      없음(TimelineTrackHostView 참조 0)
  (2) engine_render_profile / interaction_frame_budget 이벤트가 앱에서
      전혀 방출되지 않아 retained-engine-v1 게이트가 로그 부재로 fail

현재 상태 (본 세션 재확인, 20260706T144131Z):
- 블로커 (1) 해소: 파사드 통합 커밋 ed970113b(main)로
  TimelineViewportCanvas가 AISS_NLE_RENDER_SPINE 게이트로
  TimelineTrackHostView를 실제로 인스턴스화·구동함. flag-off는 레거시
  경로 그대로(다크 기본값).
- 블로커 (2) 해소 확인:
  - `engine_render_profile` alias → 필요 이벤트명
    `timeline_engine_profile_sample` — TimelineTrackHostView.swift에
    실제로 방출 중(surface_role/layer_node_count/tile_cache_hit_count
    등 요구 필드 포함, ios/Scripts/analyze_nle_perceived_delay.py:178-189
    확인).
  - `interaction_frame_budget` alias → 필요 이벤트명
    `swiftui_playback_publish_budget` — 기존에 이미
    ContentViewModel+Playback.swift:1761에서 방출 중(사전 랜딩된
    기능, 무변경).

결론: retained-engine-v1 게이트의 두 필수 alias 모두 현재 코드에서
충족 가능한 상태입니다. **연결 iPad AISS_NLE_RENDER_SPINE=1 flag-on
120Hz go/no-go 증명을 재시도해도 되는 시점**으로 판단합니다
(run_nle_retained_engine_playhead_probe.sh / 034cd2f01 proof wrapper와
연결 권장). 최종 실행/판정은 매니저 권한입니다.

주의: 실제 로그 방출을 실기기에서 관찰한 건 아니며(시뮬레이터 빌드
레벨 확인), 최초 실기기 실행에서 두 이벤트가 실제로 나오는지는 여전히
증명 대상입니다.
