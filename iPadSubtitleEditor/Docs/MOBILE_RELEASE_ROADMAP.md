# Mobile Release Roadmap

## 0. 제품 정의
- 제품 목표: 데스크탑 `AI Subtitle Studio`의 핵심 자막 편집 경험을 iPad/iPhone에 맞게 재설계해 글로벌 시장에 판매한다.
- 대표님 역할: 제품 방향, 우선순위, 실제 iPad/iPhone 테스트 피드백, 앱 이름과 가격 최종 결정.
- Codex 역할: 설계, 구현, 테스트, 자동화, 문서, TestFlight/App Store 출시 준비를 주도한다.
- 초기 시장 포지션: "SRT/video subtitle editor optimized for touch and Apple Pencil."
- 핵심 차별점: 키보드보다 손가락/Apple Pencil로 빠르게 자막 세그먼트를 만들고, 자르고, 합치고, 타이밍을 조절한다. Playhead는 waveform lane과 subtitle split owner 모두 fluorescent-green rectangular handle language를 쓰고, 무음 구간 slice 선택은 플레이헤드 양옆 inline fluorescent-pink arrows로 처리한다. Arrow와 diamond는 선택 시 형광 초록 피드백을 주되, diamond는 붙어 있는 경계에서만 보이는 joint move용으로만 남기고 merge/overwrite proposal은 arrow에서만 연다. 선택된 segment long-press는 fluorescent-red range selection과 `Merge` / `Overwrite` / `Move` / `Delete` popup으로 확장하고, arrow covered-target preview는 계속 50% fluorescent green dimming과 `over write` / `merger` touch-widget 메뉴를 유지한다. Trackpad one-finger pan은 global canvas viewport가 파일 끝에 먼저 닿아도 남은 drag를 edge-pinned subtitle focus로 바꿔 first/last subtitle까지 계속 이동시킨다. touch widget은 dotted main trackpad surface와 plain right special touch area로 나뉘며, right special area는 dimmed play/pause shortcut을 제공하되 main gesture ownership과 분리된다. footer `Settings`는 persisted trackpad direction inversion, White Mode chrome palette, shared editor/timeline text scaling을 제공한다. Undo/Redo는 footer button 대신 two-finger / three-finger gesture로 처리하고, current edit session history는 첫 loaded state까지 유지한다. 비디오 플레이어 time/frame badge는 keyboard 없이 custom numeric pad popup으로 live frame preview를 수행하고, filename/info 영역은 `Video Info` 상세창에서 codec/bitrate/color/HDR까지 desktop-like metadata를 확인한다.
- UI 언어: 앱 내부 메뉴, 버튼, Help, App Store 메타데이터는 영어를 기본으로 한다.
- 내부 협업 언어: 대표님 판단용 개발 문서는 한국어를 허용한다.

## 1. 제품 범위
- Public v1.0 목표: SRT 자막 파일을 영상과 함께 열고, 타임코드/텍스트/세그먼트를 편집하고, 최종 SRT를 저장/공유한다.
- iPad 우선: iPad는 가로 모드 고정으로 데스크탑 빨간 박스 내부 UI를 이식한다.
- iPhone 후순위: iPhone은 세로 모드 전용으로 같은 Core/UX를 재배치한다.
- Desktop 연동: `.aissproj`와 `final.srt` 호환성을 단계적으로 강화한다.
- STT/자동자막: v1 편집기 안정화 후 Apple Speech 기반으로 별도 단계에서 붙인다.
- 글로벌 수익화: 무료 버전은 광고 수익, 유료 버전은 광고 제거와 고급 기능으로 수익화한다.

## 2. 핵심 사용자 흐름
1. Home에서 `Open File`을 누른다.
2. 파일 탐색기는 `.srt`와 영상 파일만 보여준다.
3. 같은 이름의 SRT와 영상이 선택되면 하나의 작업 상태로 동시에 연다.
4. SRT만 있으면 자막 편집기만 열린다.
5. 영상만 있으면 플레이어만 열린다.
6. Editor에서 좌상단은 데스크탑식 타임코드/자막 리스트, 우상단은 비디오 플레이어다.
7. 하단은 웨이브폼, 자막 세그먼트, 메인 메뉴 순서로 배치한다.
8. 사용자는 세그먼트를 손가락/Apple Pencil로 드래그해 타이밍을 바꾼다.
9. 사용자는 세그먼트 위를 칼로 긋듯이 자르고, 가로 드래그로 합친다.
10. 사용자는 키보드 또는 음성 입력으로 텍스트를 보정한다.
11. 무료 사용자는 SRT export 시 광고를 1회 본다.
12. 유료 사용자는 광고 없이 export한다.

## 3. 데스크탑 기능 이식 기준
- 기준 코드: `/Users/u_mo_c/Downloads/ai_subtitle_studio` 데스크탑 AI Subtitle Studio를 기능/동작/source of truth로 둔다.
- 이식 대상: 첨부 이미지의 빨간 박스 내부 UI와 동작.
- 제외 대상: macOS 윈도우 프레임, 상단 시스템 메뉴, 좌측 사이드바, 데스크탑 전용 큐/서버 상태 패널.
- 우선 이식: SRT 리스트, 타임코드 표시, 플레이어, 플레이어 하단 컨트롤, 웨이브폼, 세그먼트 트랙, 하단 메뉴.
- 후순위 이식: MOV 출력, 자동자막, STT 후보 비교, `.aissproj` 전체 구조. 자막 스타일은 데스크탑 출력 다이얼로그의 핵심 Text/Effect/Background 그룹을 모바일 하단 Style 패널로 이식하고, font menu, 1pt text-size step, text-width Auto/manual background width, owner 기본값을 터치 UX에 맞게 보강했다.
- 재사용 전략: 데스크탑의 실제 코드와 테스트를 먼저 확인한 뒤, 데이터 모델/시간 계산/파서/프로젝트 규칙은 Swift Native Core로 재구현하고, UI 동작 원칙은 모바일 터치 환경에 맞게 포팅한다.
- 차이 기록: 데스크탑과 다르게 구현한 지점은 성능, 터치 UX, iOS 정책, 화면 크기 중 어떤 이유인지 `ACTION_ITEMS.md` 또는 관련 문서에 남긴다.

## 4. 아키텍처
- `UI`: SwiftUI 화면, 패널, 버튼, 리스트, 타임라인 렌더링.
- `UX`: 선택, 드래그, 분할, 병합, 재생 동기화, Pencil 제스처 규칙.
- `Core`: SRT 파서/포맷터, 프로젝트 모델, 미디어 모델, 타임코드, 파일 입출력.
- `Diagnostics`: JSONL 로그, 스냅샷, 자동 테스트 상태.
- `Help`: 기능 설명, 제한사항, 무료/유료 차이, 버전별 Help 콘텐츠.
- `Monetization`: 광고 노출 상태, 광고 제거 권한, StoreKit, AdMob 어댑터.
- iPhone 재배치 기준: subtitle editor, video player, waveform, subtitle segment track, bottom menu, keyboard edit bar를 독립 widget spec으로 계산하고, 각 spec의 frame만 바꿔 화면별 위치와 크기를 재조립한다.

## 5. 기술 선택
- UI: SwiftUI를 기본으로 하되, 고성능 2D 타임라인이 필요하면 Canvas 또는 가벼운 UIKit 브리지를 제한적으로 사용한다.
- Subtitle segment track: 긴 파일에서는 화면 주변 visible window만 hit/edit 뷰로 유지하고, segment chrome은 Canvas 2D 레이어로 그려 데스크탑의 단일 2D timeline owner 원칙에 맞춘다.
- Video: `AVPlayer`, `AVPlayerItem`, `AVFoundation` 기반으로 시작한다. 실제 표시 계층은 저사양 iPad 부하를 줄이기 위해 SwiftUI `VideoPlayer` 대신 `AVPlayerLayer` 기반의 가벼운 UIKit 브리지를 우선 사용한다.
- File: `fileImporter`, `UniformTypeIdentifiers`, security-scoped URL 처리를 적용한다.
- SRT: 외부 라이브러리 없이 자체 파서/포맷터를 구현한다.
- Waveform: 초기에는 저해상도 캐시 기반 2D waveform을 사용하고, 실시간 고해상도 렌더링은 금지한다.
- Ads: Google AdMob iOS SDK를 우선 후보로 둔다.
- IAP: StoreKit 2와 StoreKit Testing을 기본으로 둔다.
- STT: Apple Speech를 기본 후보로 둔다.
- VAD: `Docs/VAD_LICENSE_REVIEW.md` 기준으로 BSD 계열 standalone WebRTC-family VAD를 우선 후보로 둔다. full WebRTC stack 대신 최소 C subset vendoring과 `LICENSE`/`PATENTS` notice 보존을 기본 전제로 한다.

## 6. 수익화 전략
- Free: SRT 편집, 영상 열기, 기본 저장/공유를 제공하고 광고를 노출한다.
- Paid: `Remove Ads`를 첫 유료 상품으로 둔다.
- Paid 확장: MOV export, subtitle style presets, batch export, advanced waveform tools, Apple Speech auto-caption beta를 단계적으로 유료 가치로 검토한다. Apple Speech auto-caption beta는 `Remove Ads`와 분리된 separate Pro feature로 취급한다.
- v1 광고 위치: Home/Editor 전역 상단 1줄 persistent banner, Help/Export 완료 화면 banner, SRT export 전 1회 interstitial 또는 rewarded ad.
- Editor 광고 원칙: 편집 중 영상 재생, 세그먼트 드래그, Pencil 제스처에는 광고를 끼워 넣지 않는다.
- 개인정보 원칙: 출시 전까지 테스트 광고 ID만 사용하고, 실제 광고 SDK 도입 시 App Privacy, ATT, SKAdNetwork를 함께 갱신한다.
- ATT 원칙: v1은 `Docs/ATT_DECISION.md` 기준으로 ATT를 요청하지 않고 non-personalized/contextual 광고를 우선한다. IDFA 또는 Apple-defined tracking이 필요해지는 경우에만 별도 승인 배치로 재검토한다.
- 구매 원칙: 앱 안 기능 해제는 StoreKit In-App Purchase를 사용한다.
- 가격 원칙: 첫 출시 전 경쟁 앱 가격을 조사하고, `Remove Ads`는 낮은 진입 가격, 고급 기능은 별도 Pro로 분리한다.

## 7. Help 메뉴 정책
- Home 오른쪽 하단에 `Help` 진입점을 둔다.
- Editor 하단 메뉴에도 작은 `Help` 진입점을 둔다.
- Help는 영어로 표시한다.
- Help 첫 항목은 `Quick Start`다.
- Help에는 `Open Files`, `Subtitle List`, `Video Player`, `Timeline`, `Split`, `Merge`, `Export SRT`, `Free and Pro`, `Privacy`, `Known Limits`를 둔다.
- 기능이 추가되면 Help 항목도 추가한다.
- 기능이 삭제되면 Help 항목도 삭제하거나 제한사항으로 이동한다.
- Help 갱신 누락은 기능 완료로 보지 않는다.

## 8. 버전 라인
- `00.00.00`: 내부 개발 시작 버전, 스켈레톤과 자동화 검증.
- `00.01.xx`: 파일 열기, SRT 표시, 비디오 표시, 최소 재생 검증.
- `00.02.xx`: SRT 텍스트/시간 편집, 저장/공유.
- `00.03.xx`: 손가락/Apple Pencil 기반 세그먼트 편집, split/merge, waveform.
- `00.04.xx`: 광고/유료 제거/Help/App Privacy 준비.
- `00.05.xx`: `.aissproj` 호환성 강화, 최근 프로젝트, 복구.
- `00.06.xx`: TestFlight RC, 앱 이름/아이콘/스크린샷/메타데이터.
- `01.00.00`: App Store v1.0 공개 출시 후보.
- `01.02.00`: Script authoring mode (text-file-to-subtitle seeds + per-segment voice recording workflow).
- `01.03.00`: MOV subtitle burn-in export.
- `01.04.00`: Apple Speech auto-caption beta.
- `01.05.00`: Voice-to-text subtitle mode with VAD.
- `02.00.00`: 편집, 자동자막, 데스크탑 연동, 유료 기능이 결합된 본격 판매 버전.

## 9. 단계별 실행 계획

### Phase 0: 운영 기반
- `AGENTS.md`, `ACTION_ITEMS.md`, `FILE_STRUCTURE.md`, `Docs/`를 최신화한다.
- 새벽/유휴시간 자동 실행이 상단 action item 1개만 처리하게 한다.
- 자동 실행 후 `Reports/Morning/latest.md`에 결과를 남긴다.
- 시뮬레이터 스냅샷 루프를 안정화한다.
- 실기기 연결 가능 시 `Scripts/install_connected_device.sh`로 직접 설치한다.
- 유료 개발자 계정 전까지 TestFlight는 준비 경로로 유지한다.

### Phase 1: 파일 열기와 표시
- Home을 단순화한다.
- Home 버튼은 `Open File`, `Open Project`, `Help`, `Exit`만 둔다.
- 파일 선택기는 SRT와 영상 파일만 필터링한다.
- 같은 basename 파일을 자동으로 묶는다.
- 구현 전 데스크탑 AI Subtitle Studio의 SRT 열기, 영상 열기, 자막 리스트 표시, 플레이어 표시 경로를 확인하고 모바일 포팅 기준을 정리한다.
- SRT는 좌상단 자막 에디터에 데스크탑식 타임코드와 텍스트 행으로 표시한다.
- 영상은 우상단 플레이어에 로드한다.
- 플레이어 기본 조작은 footer 오른쪽 transport `<< < Play > >>`와 player 내부 overlay metadata로 나눈다. player 가운데 탭은 Play/Pause를 직접 토글하고 temporary overlay icon feedback을 보여준다. time/frame badge는 player 왼쪽 아래에서 live-preview `Go to Frame` popup을 열고, filename/info 영역은 player 오른쪽 아래에서 file/resolution/FPS/duration/frame plus codec/bitrate/color/HDR metadata 상세창을 연다.
- 이 단계 완료 기준은 실제 SRT/영상 샘플 자동 테스트와 시뮬레이터 스냅샷이다.

### Phase 2: SRT 편집 MVP
- `SubtitleSegment` 모델을 확정한다.
- 필드: `id`, `index`, `start`, `end`, `text`, `speaker`, `isGap`, `source`.
- SRT 파서/포맷터 단위 테스트를 추가한다.
- 텍스트 수정, 시작/끝 시간 수정, 행 추가, 삭제, 저장을 구현한다.
- 최종 출력은 `.srt`다.
- 저장 전 무료 사용자는 export ad gate를 통과한다.
- 유료 사용자는 광고 없이 저장한다.

### Phase 3: 터치/Pencil 편집 UX
- 현재 실행 우선순위는 `ACTION_ITEMS.md`의 `UX Priority Action Items`를 따른다. 이 UX 우선 큐는 터치 위젯 확대/축소, 글로벌 캔버스/플레이헤드 싱크, 편집 팝업의 터치 위젯 이관, 다이아몬드/화살표 merge parity, selected segment long-press merge/overwrite, 자막 에디터 scrollbar/left alignment, 스타일 메뉴 보강, 무음 slice 인라인 화살표 팝업을 Phase 8+ 신규 기능보다 먼저 다룬다.
- 다이아몬드 핸들, 플레이헤드, shadow playhead 개념을 모바일 UX로 재정의한다.
- 용어 기준:
  - `Diamond handle`: 세그먼트의 시작/끝을 손가락으로 다듬는 작은 끝점 핸들이다.
  - `Playhead`: 현재 재생 시간을 가리키는 주 마커이며, 편집 기준 위치다.
  - `Shadow playhead`: 드래그 또는 스크럽 중 임시로 따라가는 미리보기 마커다.
- 모바일 규칙:
  - playhead는 현재 확정 시간만 보여주며, 자막 세그먼트 split handle은 waveform segment line 쪽에 raised fluorescent green으로 표시해 diamond handle과 겹치지 않게 한다.
  - touch-widget은 한 손가락 `press-to-arm` pending으로 pan과 playhead movement intent를 구분한다. 약 `0.2초` hold 뒤 playhead movement armed state에 들어가면 playhead를 fluorescent purple로 바꿔 현재 이동 모드를 드러내고, 같은 손가락 drag 동안만 frame-based playhead movement가 유지된다. 이 purple moving state 동안에는 pinch zoom을 멈추고, release 후 다시 fluorescent green으로 돌아간다.
  - shadow playhead는 손가락을 놓기 전 제안 위치만 보여준다.
  - diamond handle은 좌우 끝점 조정에만 사용한다.
- 세그먼트 좌우 핸들을 드래그해 시작/끝 시간을 조정한다. 떨어져 있는 이웃으로 gap을 닫을 때는 현재 자막만 움직여 붙고, 실제로 이웃 경계를 넘어 overwrite 영역으로 들어갔을 때만 trim/proposal 규칙이 다시 적용된다.
- 세그먼트를 가로로 다른 세그먼트에 밀면 merge 또는 overwrite 제안을 보여준다.
- 선택된 세그먼트를 long-press한 뒤 좌우로 드래그하면 이전/다음 자막까지 fluorescent-red range selection으로 묶고, release 후 touch-widget에서 `Merge` / `Overwrite` / `Move` / `Delete` popup을 연다. `Move`는 현재 live clip action이며 single/multi selected subtitles를 duration 유지 상태의 block으로 재배치하고, block edge가 subtitle edge에 닿으면 fluorescent-purple insertion cursor를 보여준다. drop 후에는 surrounding subtitle timing과 subtitle editor ordering이 같은 frame-first 규칙으로 다시 정렬된다. 화살표로 완전히 덮는 merge/overwrite 후보는 기존처럼 초록 dimming과 동일한 2버튼 메뉴를 사용하고, 바깥 탭은 취소로 처리한다. Diamond는 이미 붙어 있는 경계 joint move만 담당한다.
- Apple Pencil/터치로 플레이헤드 핸들을 아래로 당기는 split gesture를 구현한다.
- split 후 터치 위젯 내부 팝업의 원문 자막을 같은 위치 감각의 텍스트 슬라이스 컨트롤로 나누며, 팝업이 열려 있는 동안 trackpad pan/pinch/playhead drag는 멈춘다. 무음 구간 slice 선택은 중앙 팝업 대신 플레이헤드 주변 inline fluorescent-pink previous/next arrows로 표시하고, 화살표 밖을 누르면 취소한다.
- 하단 Style 메뉴는 데스크탑 출력 다이얼로그의 텍스트, 효과, 배경 설정 그룹을 터치 친화적으로 재배치하고 비디오 오버레이 preview에 즉시 반영한다. Text 탭은 font menu와 1pt text-size step을 제공하고, Background 탭은 text-width Auto 배경, manual Background Width, radius live preview를 제공한다.
- 키보드 사용 없이 가능한 최소 편집 루프를 만든다.
- 소프트웨어 키보드가 올라오면 파형과 자막 세그먼트를 우선 보여주는 keyboard-focused layout으로 전환하고, 하단 메뉴는 숨긴다. 이 동작은 iPad 화면 높이와 입력 UX 때문에 데스크탑과 다르게 둔다.
- 저장 전 변경 상태는 마지막 저장 baseline과 비교해 표시한다. 자막 길이가 실제로 바뀐 timing change는 자막 에디터 time tag를 fluorescent pink로, 텍스트 변경은 자막 에디터/타임라인 자막 텍스트를 fluorescent yellow로 표시하고, SRT 저장 또는 `.aissproj` final.srt 저장 성공 후 흰색 기본 표시로 되돌린다.
- `Save`는 먼저 changed subtitle count 중심의 save summary를 보여주고, `Save` / `Save As` 2버튼만 제공한다. dismiss/cancel은 바깥 tap으로 처리한다. `Save`는 현재 linked SRT 또는 editable `final.srt`를 direct save하고, `Save As`는 `name_00.srt`, `name_01.srt` 식 auto-numbered 기본 파일명으로 iOS document sheet를 연다.
- 자막 에디터 본문은 touch UX 기준으로 single tap selection-only, double tap text edit/keyboard entry로 분리한다. 순번/시간 태그 tap은 selection-only로 유지하고, text edit가 열린 상태에서 touch widget 첫 터치는 gesture가 아니라 edit-end + keyboard dismiss 전용으로 소비한다.
- keyboard가 올라온 text edit 상태에서는 keyboard 바깥에 draggable floating cross-navigation overlay를 띄운다. subtitle editor mode에서는 `Up/Down`으로 이전/다음 editable row를 이동하고 `Left/Right`로 cursor를 움직이며, timeline inline edit mode에서는 `Left/Right`만 활성화하고 `Up/Down`은 gray disabled 상태로 남긴다.
- pad landscape 편집 화면에서는 두 개의 gray rectangular split handle을 사용한다. subtitle editor와 video player 사이의 vertical handle은 좌우 split만 조절하고, video player 하단 중앙의 horizontal handle은 subtitle editor와 timeline의 상하 split만 조절한다. 기본 설치와 이후 실행 모두 current default split에서 시작하며, saved-position persistence는 두지 않는다.

### Phase 4: 영상 동기화와 waveform
- `AVPlayer` time observer로 활성 세그먼트를 하이라이트한다.
- `TimelinePlayerSync`로 플레이어 시간 badge, waveform playhead, 자막 segment playhead를 같은 프레임 clock에 묶는다.
- `WaveformLowResolutionCache`는 원본 waveform peaks를 2배 decimation 레벨로 보관하고, 화면 폭/가시 시간에 맞는 저해상도 column 계약을 제공한다.
- waveform은 캐시된 저해상도 column을 Canvas에서 2D rect로 그린다.
- 자막 세그먼트 트랙은 `SubtitleSegmentRenderWindow`가 계산한 visible window만 SwiftUI 인터랙션 뷰로 만들고, 실제 세그먼트 박스 배경/테두리는 Canvas-backed 2D 레이어로 그려 자막 간 이동과 긴 파일 스크롤 부담을 줄인다.
- 확대된 긴 영상 scrub은 frame UI를 즉시 갱신하고 preview video seek cadence를 12/8/6fps로 낮추며, 프록시 파일 생성 없이 표시 전용 720p AVPlayerItem hint를 적용한다.
- waveform scrub과 touch-widget playhead movement lock은 같은 `moving` playhead state를 공유하며, moving 동안 playhead는 fluorescent purple로 보이고 scrub 종료 시 fluorescent green 기본 상태로 돌아간다.
- 긴 영상의 waveform 추출과 cache build는 `WaveformAsyncLoader`가 background task에서 수행하고, UI는 loading state만 즉시 반영한다.
- 오디오가 없거나 waveform 추출 결과가 비어도 fallback ruler lane을 표시해 frame scrub과 subtitle segment 편집을 유지한다.
- playhead와 shadow playhead를 timeline과 subtitle list에 동기화한다.
- 실시간 렌더링 비용을 제한하고, 재생 중 CPU/RAM/pressure 로그를 가볍게 남겨 실제 기기에서 끊김 원인을 추적한다.
- waveform이 없어도 앱이 편집 가능해야 한다.

### Phase 5: Help, 광고, 유료 제거
- Help 화면을 실제 앱에 추가한다.
- AdMob SDK는 `AdMobAdServing` protocol/adapter 경계를 먼저 통과시킨 뒤 테스트 광고 ID로 붙인다.
- StoreKit 2 `Remove Ads` 상품 흐름을 StoreKit Testing으로 검증한다.
- 광고 제거 권한 상태를 앱 시작 시 복원한다.
- 무료/유료 상태별 export 흐름 UI 테스트를 만든다.
- App Privacy 초안을 작성한다.
- ATT 사용 여부 결정 문서를 작성한다. 기본은 non-personalized/contextual 광고 우선이며, v1은 ATT를 요청하지 않는다.

### Phase 6: 데스크탑 프로젝트 호환
- `.aissproj` JSON 읽기를 구현한다.
- 현재 최소 reader, field mapper, editable-track loader/saver는 데스크탑 프로젝트 메타데이터, frame-first timebase, `final.srt` asset 경로, STT 참조 트랙, editor-state playhead를 모바일 로드 계획으로 정규화한 뒤 editable `final.srt`를 모바일 자막 편집 상태로 로드하고 저장한다. 저장은 데스크탑 `rewrite_stt_reference_tracks=False` 규칙처럼 `final.srt`만 갱신하며, STT1/STT2 reference tracks는 raw SRT와 parsed rows를 편집 트랙과 분리해 보존한다. 전체 프로젝트 JSON save 호환은 후속 항목에서 진행한다.
- 모바일 v1에서 필요한 최소 필드만 읽는다.
- `video`, `timeline`, `subtitles`, `asset_storage`, `editor_state`를 우선 지원한다.
- `final.srt`는 수정 가능 트랙으로 본다.
- `stt1.srt`, `stt2.srt`는 v1에서 참조 트랙으로 보존하고 임의 수정하지 않는다.
- 모바일 저장 후 데스크탑 앱에서 다시 여는 테스트는 `Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md` 기준으로 판단한다. `hydrate_text_assets=True` static reopen, lazy/hot-open cache check, STT hash 보존, desktop app manual reopen이 모두 통과해야 Phase 6 호환 완료로 본다.
- 데스크탑의 recent folder UX는 모바일에서 `.aissproj` Recent Projects 목록으로 변환한다. Home에서 최근 프로젝트를 탭하면 바로 다시 열고, iOS가 더 이상 파일 접근을 허용하지 않으면 목록에서 제거한 뒤 `Open File` 재선택을 안내한다.
- 모바일 v1 백업/복구는 `Docs/PROJECT_BACKUP_RECOVERY_POLICY.md`를 기준으로 한다. direct project save 전에는 editable `final.srt`만 `자막백업/`에 timestamp backup으로 보존하고, `.aissproj` JSON과 STT1/STT2 reference tracks는 쓰지 않는다. 백업/권한/쓰기 실패 시에는 direct project save를 중단하고 일반 SRT export로 fallback한다.

### Phase 7: 출력 확장
- SRT export 안정화 후 MOV burn-in export를 검토한다.
- 현재 설계 기준은 `Docs/MOV_SUBTITLE_BURN_IN_EXPORT_DESIGN.md`를 따른다.
- 데스크탑의 안정 경로처럼 직접 텍스트 burn-in 필터에 의존하지 않고, 자막 overlay를 별도 렌더링 계층으로 만든 뒤 영상에 합성하는 구조를 우선한다.
- 영상 인코딩은 Apple `AVAssetExportSession` 또는 `AVAssetWriter`를 우선 사용한다.
- `AVAssetExportSession`은 `Core/Export/AVAssetExportSessionFeasibility.swift` 기준으로 compatible MP4 export와 subtitle overlay video-composition 구성까지 검증했다. 단, 시뮬레이터에서 CoreAnimation subtitle composition을 실제 burn-in export까지 결합하면 VideoToolbox process restart가 재현되어 실제 기기 검증 전 기본 경로로 확정하지 않는다.
- `AVAssetReader` + `AVAssetWriter`는 `Core/Export/AVAssetWriterFeasibility.swift` 기준으로 프레임 단위 subtitle overlay 픽셀 합성과 MP4 writer 출력 가능성을 검증했다. 오디오 보존과 최종 cleanup은 후속 엔진 연결에서 확장한다.
- `ExportStateModel`은 `Core/Export/ExportStateModel.swift` 기준으로 취소, 실패, 재시도 가능 상태, 광고 gate, 프레임 단위 진행률, 완료 출력명 노출 조건을 Core 모델로 고정했다.
- export Help는 SRT save, future video/subtitle-video output, frame render, cancel/retry, failed-output no-advertise 기준을 설명한다.
- App Store 공개 설명 초안은 `Docs/APP_STORE_COPY_DRAFT.md`와 `AppStoreProductPageCopy` 기준으로 관리하며, 현재 제품 상태를 과장하지 않도록 SRT-first editor로 작성한다.
- 무료/오픈소스 인코더를 추가할 경우 MIT/BSD/Apache-2.0만 허용한다.
- GPL/AGPL/LGPL 기반 인코딩 라이브러리는 제외한다.
- "maximum quality" 프리셋을 제공하되 무손실 가능 여부는 실제 코덱/소스별로 명확히 표시한다.
- Free 상태의 SRT 저장은 `short_interstitial`, 일반 영상 출력과 자막+영상 출력은 `rewarded_30s`, `Remove Ads` active 상태는 광고 없음 정책을 유지한다. 이 기준은 `ExportOutputKind`와 `ExportMonetizationPolicy`의 Core 테스트로 고정한다.

### Phase 8: 자동자막
- Whisper 로컬 탑재는 v1 범위에서 제외한다.
- Apple Speech를 기본 STT로 사용한다.
- Apple Speech 권한 문구는 `Docs/SPEECH_PERMISSION_COPY.md` 기준으로 관리한다. Speech Recognition은 auto-caption/speech-to-text 시작 시점에만 요청하고, Microphone은 voice input/live dictation처럼 새 오디오를 녹음할 때만 요청한다.
- iOS/iPadOS 26+ backend 우선순위는 `SpeechTranscriber -> DictationTranscriber`다. locale/device support가 비는 경우에만 다음 fallback으로 내려간다.
- iOS/iPadOS 18~25는 `SFSpeechRecognizer` on-device mode를 fallback으로 둔다. server-backed recognition은 owner 승인과 privacy gate 없이는 기본 경로로 열지 않는다.
- Speech backend 선택, fallback 조건, editor handoff는 `Docs/APPLE_SPEECH_AUTOCAPTION_PLAN.md` 기준으로 관리한다.
- STT 결과는 finalized phrase만 `SubtitleSegment` 배열로 변환한다. volatile/intermediate 결과는 future progress UI 용도로만 남긴다.
- auto-caption 결과 주입은 `.srt` round-trip 없이 현재 editor session에 바로 적용하되, current video는 유지하고 file-backed subtitle state만 비운다.
- 현재 빌드에서는 Apple Speech auto-caption beta를 Free와 `Remove Ads` 모두에 노출하지 않고, 이후 공개 시 separate future `Pro` feature로 분리한다.
- 자동자막은 편집기 품질을 보조하는 기능이지, 편집기를 대체하지 않는다.

### Phase 9: 음성 입력 자막 만들기
- 사용자가 듣고 직접 말해 텍스트를 입력하는 모드를 만든다.
- 현재 첫 pass에서는 하단 `Voice` 메뉴로 playhead start/end boundary를 잡아 gap 안에 임시 `Voice input pending` subtitle segment를 만든다.
- 초기 boundary pass는 여전히 사용자가 버튼으로 임시 세그먼트 경계를 만드는 경로를 유지한다.
- 선택된 placeholder에서 `Voice`를 다시 누르면 `Voice Input` speech panel을 열고, `Start Listening` 이후에는 해당 세그먼트 timing에 live speech-to-text 결과를 채운다.
- Speech Recognition/Microphone permission은 이 live placeholder-fill 시작 시점에만 요청하고, 실패/취소 시 placeholder는 그대로 유지한다.
- VAD candidate/license decision은 `Docs/VAD_LICENSE_REVIEW.md`를 source of truth로 두고, first pass는 standalone WebRTC-family BSD VAD의 최소 vendored C subset만 고려한다.
- `Core/Speech/VoiceInputVADSegmentMapper.swift`와 `ContentViewModel.applyVoiceInputVADTranscriptions`가 첫 VAD `segment -> STT -> SubtitleSegment` seam을 제공한다. finalized speech chunks를 VAD timing에 맞춘 non-overlapping subtitle rows로 정리하고, 현재 editor에는 overlap-safe gap rows만 삽입한다.
- 현재 live microphone detector는 `Voice Capture` panel에서 시작되는 standalone `WebRTC VAD (BSD)` 경로로 연결되어 있고, `VoiceInputWebRTCVAD.swift` / `VoiceInputWebRTCVADBridge.c` / vendored `Core/Speech/ThirdParty/libfvad/`가 `mono int16 conversion -> VAD frame decisions -> speech segment assembly`를 담당한다.
- `Voice Capture` panel은 더 이상 visible `Cancel` button을 두지 않고, outside tap dismiss로 같은 live-session cleanup/cancel path를 탄다.
- `Stop` 뒤에는 on-device Apple Speech file transcription 결과를 기존 `VoiceInputVADSegmentMapper` seam으로 넘겨 `record -> VAD segment -> STT -> edit` path를 유지한다.
- 다음 단계는 detector backend가 아니라 App Store release 준비 쪽 Phase 10 owner items다. 현재 live detector 경로의 UI, permission boundary, subtitle insertion seam, automation event names는 그대로 유지한다.

### Phase 10: App Store 출시
- 유료 Apple Developer Program 등록 후 App Store Connect 앱을 만든다.
- current repo decision set은 `Taption`, bundle ID `com.soseolgayumossi.iPadSubtitleEditor`, SKU `taption-ios-001`, `Photo & Video`, `4+`, `Free`, current privacy label `Data Not Collected`로 고정했다. `Docs/SUPPORT_MARKETING_URL_DRAFT.md`와 `Docs/PRIVACY_POLICY_DRAFT.md`가 page copy를 준비하고 있으며, 남은 owner work는 public host/domain, support contact, Apple account/provider 연결이다.
- TestFlight 내부 테스트를 먼저 돌린다.
- 대표님 iPad에서 실제 import/edit/export를 검증한다.
- 스크린샷과 앱 설명은 영어로 작성한다.
- 심사 노트에는 파일 기반 편집 앱이라는 점, 광고/유료 제거, 권한 사용 이유를 명확히 적는다.

## 10. 자동 실행 시간표
- 19:00-23:00: 대표님과 기획/우선순위 논의.
- 04:00-05:30: Codex 새벽 개발 루프. 상단 action item 1개만 구현.
- 05:30-06:10: build, test, snapshot, report.
- 08:30: 아침 보고 알림. 대표님은 결과만 보고 승인/수정 방향을 준다.
- 유휴시간: 6시간 간격으로 안전한 작은 작업이 있으면 1개만 처리한다.
- 자동 실행 금지 대상: 대규모 UX 변경, 결제/광고 계정 실서비스 연결, 서명/배포 위험 변경, 데이터 삭제, 릴리즈 푸시.
- 자동 실행 허용 대상: Core 테스트, 문서 동기화, 작은 UI 뼈대, accessibilityIdentifier, JSONL 로그, 스냅샷 루프, Help 업데이트.

## 11. 완료 보고 규칙
- 개발 배치가 끝나면 항상 간략 보고를 남긴다.
- 보고에는 `변경 내용`, `검증 결과`, `스냅샷 경로`, `막힌 점`, `다음 한 작업`만 포함한다.
- 긴 로그는 `Reports/` 아래에 둔다.
- 기능 완료 시 Help와 ACTION_ITEMS가 업데이트되지 않았으면 완료로 보지 않는다.
- 안정 체크포인트에서는 커밋 후보를 만들고, 필요하면 새 채팅 전환용 handoff를 작성한다.

## 12. 심사와 정책 기준
- App Review는 완성도, 정확한 메타데이터, IAP 기능 완성, 개인정보 공개를 중요하게 본다.
- 앱 내 기능 해제와 광고 제거는 StoreKit IAP를 기본으로 한다.
- 광고 SDK와 제3자 SDK의 데이터 수집은 App Privacy에 반영한다.
- AdMob SDK는 Swift Package Manager로 붙이는 경로를 우선 검토한다.
- 참고 공식 문서:
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple StoreKit: https://developer.apple.com/documentation/storekit
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Google AdMob iOS Quick Start: https://developers.google.com/admob/ios/quick-start
