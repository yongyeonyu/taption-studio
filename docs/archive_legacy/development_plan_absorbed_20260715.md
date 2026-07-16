# 개발계획.md

이 문서는 장기 방향만 남기는 축약 문서다. 현재 실행 기준은 아래 문서를 본다.

- 현재 상태 / 새 채팅 부트스트랩: `AGENTS.md`
- 완전 NLE 전환 goal protocol: `docs/nle_engine/NLE_GOAL_PROTOCOL.md`
- 완전 NLE 전환 execution protocol: `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`
- 현재 queue: `ACTION_ITEMS.md`
- 장기 출시 로드맵: `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`

## 현재 방향
- iPad 편집 UX 안정화가 TestFlight 준비보다 먼저다
- 첫 공개 릴리즈는 paid-upfront / no-ads 앱이다. on-device Auto Caption /
  Recognition은 paid v1의 핵심 가치로 포함하고, 광고/Remove Ads 중심
  monetization은 public v1 방향에서 제외한다
- 데스크탑 parity는 유지하되 모바일 터치 UX에 맞게 조정한다
- 앱 사용자 표시 문구는 영어로 유지한다
- Taption의 장기 구조는 Final Cut Pro, LumaFusion, CapCut, VLLO 같은
  NLE-class 동영상 편집 앱의 내부 구조로 완전히 전환한다
- 완전한 NLE 전환은 `docs/nle_engine/NLE_GOAL_PROTOCOL.md`의 phase gate, 병렬
  에이전트 프로토콜, evidence ledger, false-done 방지 규칙으로만 완료 판정한다
- 실제 장시간 실행은 `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`의 sleep guard,
  clean worktree checkpoint, simulation gate, commit/push checkpoint 규칙을 따른다
- 자막 타임라인 조작감은 owner-requested UI/UX 방향을 source of truth로
  갱신한다
- 성능 개선은 Metal/SwiftUI 중 하나를 고르는 문제가 아니라, playback clock,
  render surface, interaction transaction, document commit, text focus owner를
  분리하는 방향으로 진행한다
- iPad Pro는 화면이 지원하는 최대 재생/타임라인 cadence를 목표로 하며, 60Hz/30Hz
  cap으로 끊김을 숨기지 않는다

## NLE 구조 전환 원칙
- Final Cut Pro, LumaFusion, CapCut, VLLO는 내부 구조 reference class다.
  Taption의 visible UI, 버튼 배치, 자막 편집 시나리오, 터치 제스처, 키보드 흐름은
  owner-requested UI/UX 방향과 별도 evidence gate로 관리한다
- 전환 범위는 timeline renderer 하나가 아니라 앱 전체다. media session, playback
  clock, timeline render surface, interaction transaction, document command,
  undo/autosave, text focus, export render, diagnostics/lifecycle owner를 분리한다
- 자막 타이밍/파형/프레임 범위 데이터는 이미 RAM에 올라온 초경량 데이터로 본다.
  병목은 데이터 로딩이 아니라 SwiftUI view tree diff/measure/layout/redraw 비용이다
- AVPlayer는 동영상 소스 프레임 cadence만 책임진다. 30fps 영상이면 AVPlayer/decoder/
  periodic observer는 30Hz 근처, 60fps 영상이면 60Hz 근처가 기준이며, iPad Pro 120Hz
  표시를 위해 AVPlayer observer를 120Hz로 올리지 않는다
- Playback clock은 120Hz visual cadence를 담당하되 SwiftUI 전체 상태를 매 tick
  갱신하지 않는다
- 120Hz 부드러움은 timeline visual clock과 dynamic overlay transform이 담당한다.
  AVPlayer callback은 source-frame anchor일 뿐 display driver가 아니다
- Timeline render surface는 자막 세그먼트 fill/border, 플레이헤드 꼬리, 빨간 점선,
  이동 경계선을 하나의 hard 2D owner에서 pixel-aligned filled rect로 그린다
- Static timeline content와 Dynamic overlay를 분리한다. 자막 상자/파형/배경은 cached
  bitmap/texture/CALayer content로 유지하고, 플레이헤드/프레임 텍스트/가이드만
  독립 overlay로 움직인다
- 타임라인 hot path에서 자막 상자를 개별 SwiftUI View로 계속 재측정하지 않는다.
  장기 방향은 하나의 retained 2D surface에서 rect/vertex data를 직접 그리는 것이다
- 현재 자막 검색은 frame range 정렬 데이터 위에서 binary search 또는 interval index를
  사용한다. 재생 중 전체 자막 배열 순회는 금지한다
- 영상 로드, 줌, viewport, scale 변경 시 frame-to-X map을 미리 계산하고, 재생 중에는
  `currentFrame`으로 O(1) 조회한 X 값을 layer/surface transform에 직접 주입한다
- Interaction layer는 드래그 중 preview transaction을 담당하고, 손을 뗄 때만 document
  mutation / undo / autosave를 commit한다
- Text focus owner는 재생 중 자막 경계 통과만으로 live `UITextView`나 키보드를
  remount/reacquire하지 않는다
- Metal은 필수 방향이 아니라 render surface 후보 중 하나다. 실기기
  pixel/input parity를 증명하기 전까지 release default로 올리지 않는다
- Media/codec owner도 NLE 전환 범위에 포함한다. TaptionEncoder의 route-based
  codec 구조를 참고해 Taption에는 `MediaCodecRouteOwner`를 만들고, 첫 source
  codec lane은 AV1 -> H.265 / HEVC로 둔다. 이후 codec은 같은 route model에
  하나씩 추가한다
- AV1 영상은 hardware AV1 decode가 없으면 software decode로 재생/처리하고,
  출력은 hardware HEVC encode가 없거나 부적합하면 software HEVC encode로 H.265
  결과를 만든다. 출력 비디오 코덱은 H.265 / HEVC 고정이며 MP4/MOV container
  정책을 우선 유지한다
