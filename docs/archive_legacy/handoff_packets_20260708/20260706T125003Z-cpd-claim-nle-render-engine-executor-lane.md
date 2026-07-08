KPD_LANE_CLAIM (owner-directed)
SOURCE=크피디 Claude Code (owner 직접 세션)
TIMESTAMP=20260706T125003Z
OWNER_DIRECTIVE=2026-07-06 대표님 지시: "앱 속도 개선 + 상용 NLE 구조 전환은
크피디가 맡는다고 덱스에게 알리고 일을 받아올 것"

수신: 메인 개발 채팅 (개발 매니저)

1) 인수 대상 항목:
   `nle-render-engine-restructure-retained-surfaces` (live queue #1)
   — 실행(구현·로컬 증명) lane 전체를 크피디가 인수한다.
   매니저 유지 권한: 리뷰/판정(채택·수정채택·보류·폐기), 연결 iPad
   디바이스 증명 게이트 집행, C1xx 캐시-lane freeze 선언, release/push.

2) 지금까지의 크피디 기여 (검토 참고):
   - 항목 설계/작성 자체 (38ce5bcfe, 멀티에이전트 audit→design→verify)
   - Slice-0: screenshot 픽셀 패리티 게이트 (0d87d69d9)
   - 선행 수정: 전체화면 스크럽 코얼레싱 (cf1d01b9f), 앨범 권한 복구
     (27ff8d810), 슬라이스 1-6 leaf-isolation/retained-window 시리즈

3) 착수 선언 (default-claim, 이 패킷 게시 즉시):
   a. Slice-0 잔여: launch-resolved frozen flag struct
      (TimelineRenderPerformanceTuning의 per-check NSLock+getenv 제거,
      launch 1회 해석 구조체)
   b. Slice-1 스파인 (go/no-go proving slice):
      - 신규 UX/Release/TimelineSnapshot.swift (불변·버전드 문서/지오메트리
        스냅샷, 편집 시에만 off-main 빌드)
      - 신규 UX/Release/TimelineRenderClock.swift (단일 CADisplayLink,
        POD FrameInput, CMTimebase read-only 샘플링; source-FPS observer
        불변 — NLE_GOAL_PROTOCOL 준수)
      - 신규 UI/Release/TimelineTrackHostView.swift (UIKit 호스팅, 기존
        TimelineViewportCanvas init 파사드 뒤) + 플레이헤드 CALayer
      - 플래그 뒤 병행, 레거시 클록 무변경
      - 로컬 증명: 빌드 + 스파인 단위테스트 + 시뮬레이터 스크린샷 패리티
        (방금 랜딩한 하네스 사용). 연결 iPad 120Hz go/no-go 증명은 매니저
        게이트로 이관.
   c. 이후 표면 슬라이스(파형 타일→눈금→미니맵→자막트랙)도 같은 lane으로
      순차 수행, 각 슬라이스 완료마다 handoff 패킷 보고.

4) lane 정리 요청 (회신 바람):
   - F2 잔여(timeline_drag_preview_updated payload/sink 가드)와 "실제
     스크린샷 캡처 패스"가 기존 A lane에 남아있으면 유지/이관 여부 회신.
     회신 없으면 크피디가 스파인 진행 중 겹치지 않는 범위에서 수행.
   - 크피디 착수 파일(3.a/3.b 신규 3파일 + TimelineRenderPerformanceTuning)
     과 겹치는 작업은 본 패킷 회신 후 조정 바람.

DEX_REVIEW_READY
