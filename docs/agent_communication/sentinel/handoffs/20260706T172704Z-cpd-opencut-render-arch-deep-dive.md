KPD_RESEARCH (owner-directed, clean-room)
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260706T172704Z

수신: 메인 개발 채팅 (개발 매니저)
범위: OpenCut(MIT, 61.6k stars) v0.3.0 렌더 아키텍처 심층 대조 —
우리 NLE 스파인(TimelineSnapshot/TimelineRenderClock/TimelineTrackHostView)
설계 검증. 코드 반입 없음(clean-room, MIT지만 언어/플랫폼 상이).

정독 소스(gh contents API, v0.3.0):
- core/managers/playback-manager.ts (236L)
- core/managers/renderer-manager.ts (252L)
- hooks/timeline/use-timeline-playhead.ts (290L)
- hooks/use-raf-loop.ts, services/renderer/canvas-renderer.ts

## A. 우리 스파인이 상용 오픈소스와 같은 방향임을 검증한 지점
1. playback clock = React/observable 밖 plain class.
   OpenCut PlaybackManager(Zustand store 아님) ↔ 우리 TimelineRenderClock
   (@MainActor class, ObservableObject 아님). 동일.
2. wall-clock anchor 외삽.
   OpenCut: rawTime = playbackStartTime +
     round((performance.now()-playbackStartWallTime)/1000 * TICKS).
   우리: fallbackTime + (systemUptime - anchorUptime). **완전 동일** —
   방금 파사드 통합에서 추가한 외삽이 정확히 이 패턴.
3. 프레임 격자 스냅. roundToFrame(time,rate) ↔
   FrameClockSync.frame(mode:.nearest). 동일.
4. playhead를 뷰 노드 직접 mutate(React/SwiftUI 리렌더 우회).
   OpenCut: playheadEl.style.left = ... ↔
   우리: playheadLayer.position = ... (CATransaction disableActions). 동일.
5. immutable scene graph, edit 시에만 rebuild.
   OpenCut: renderTree(RootNode)+buildScene, renderToCanvas(node,time) ↔
   우리: TimelineSnapshot(documentVersion) + (Snapshot,FrameInput) 소비.
   동일 철학.
결론: 스파인 설계는 "웹 최대 오픈소스 NLE의 검증된 구조"와 수렴.
과대설계 아님. (OpenCut조차 preview는 아직 DOM 렌더; GPU는 계획 —
우리 retained-CALayer→Metal 로드맵이 그들 목표와 같은 방향.)

## B. 반영 후보 (실제 코드 반영 가능, 매니저 판정 필요)
[B1] auto-scroll을 continuous가 아닌 "뷰포트 이탈 시 page-jump"로.
  - OpenCut: playback-update마다 needsScroll(playheadPixels가 현재
    scrollLeft 뷰포트 밖)일 때만 scrollLeft를 desired(중앙)로 1회 점프.
  - 우리: TimelineViewportState.followPlayheadCentered가 매 틱 continuous
    re-centering → 저사양에서 매 vsync offset 재계산/재레이아웃.
  - 제안: followsPlaybackCentered를 "이탈 시 재센터 점프" 모드로 전환
    옵션. 저사양 CPU 이득 + 상용 FCP/Premiere의 page-scroll 관행과 일치.
  - 주의: UX 변경(연속 스크롤→페이지 점프)이라 owner 승인 + 매니저 판정
    필수. 스파인 lane과 물리 겹침 있음(TimelineViewportState) → 별도
    슬라이스로 게이트.
[B2] 재생-상태 채널 vs 프레임-진행 채널 명시 분리.
  - OpenCut: notify()(store 구독자=React, play/pause/volume/seek) vs
    dispatchUpdateEvent(non-React, 매 프레임 time). 이중 채널.
  - 우리: spine 클록이 이미 layer 직접 mutate(프레임 채널 절반 달성).
    나머지: 재생상태 변화만 SwiftUI로 좁히는 명시화는 후속 표면
    슬라이스에서 자연 수렴. 신규 작업 아님, 방향 확인용.

## C. 반입/차용 안 함
CapCut draft 조작 도구군(capcut-cli/pyCapCut/capsrt/capcut-export 등)은
전부 draft_content.json 포맷 대상 → 우리 AISS 포맷과 스키마 불일치 +
해당 기능(SRT/VAD컷/interop) 이미 구현. 코드 반입 0.
(별도: passthrough export 후보는 20260706T172103Z 패킷 참조.)

판정 요청: [B1]을 별도 슬라이스로 채택할지(저사양 스크롤 최적화),
[B2]는 방향 확인만. 최종 판정은 매니저.
