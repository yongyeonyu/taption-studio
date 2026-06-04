# Speaker / Avatar Open Questions

이 문서는 이번 speaker/avatar 확장 요청에서 바로 구현해도 되는 부분과, user confirm이 있으면 안전해지는 애매점을 분리해 둔 메모다.

## 이미 명확한 요구

- 1인 2줄이면 avatar는 첫 줄 위치에 둔다.
- 2인 대화면 줄 1 / 줄 2 위치에 speaker/avatar를 붙인다.
- avatar + prefix 동시 사용을 지원한다.
- prefix 색상은 speaker color를 따른다.
- preview 2줄은 speaker 1 / speaker 2로 보여준다.
- custom avatar는 앱 삭제 전까지 유지되게 저장한다.
- avatar를 선택한 경우 player subtitle overlay와 subtitle editor에도 보여준다.
- subtitle editor에서 2줄이면 speaker selector 2개, 3줄이면 3개를 보여주고 `none`을 추가한다.
- 현재 3명까지 직접 지원하고, 4명까지 확장 가능성을 남긴다.

## Open Questions

1. line text 색상 정책
- prefix만 speaker color를 쓰고 본문 text는 기존 subtitle style color를 유지할지,
- 아니면 해당 줄 전체 text를 speaker color로 tint할지 확인 필요.
- 현재 추천: prefix만 speaker color, 본문은 기존 subtitle style 유지.

2. iOS의 "유저폴더" 의미
- iOS에서는 일반적으로 `Application Support` 같은 app sandbox 내부 영구 저장이 가장 안전하다.
- Files 앱에서 직접 보이는 폴더를 뜻하는지, 아니면 앱 내부 영구 저장이면 충분한지 확인 필요.
- 현재 추천: private app sandbox `Application Support/Taption/Avatars` 저장.

3. avatar source pack 인터넷 수집 범위
- "인터넷을 서칭해서 많이 준비"는 실제 asset 다운로드/보관/배포까지 포함하면 라이선스와 출처 정책이 필요하다.
- 무료/상업적 사용 가능 avatar만 수집할지, 또는 placeholder preset만 먼저 두고 나중에 source pack을 붙일지 확인 필요.
- 현재 추천: 1차는 built-in preset + user custom import + favorites, 2차에서 licensed web pack 추가.

4. favorites 정책
- favorites를 speaker slot별로 따로 둘지,
- 전체 avatar library 공통 favorites로 둘지 확인 필요.
- 현재 추천: global favorites 1개 목록.

5. plain SRT 저장 정책
- plain SRT는 speaker/avatar/image metadata를 표준적으로 보존하지 못한다.
- portable하게 남길 수 있는 것은 사실상 `prefix text` 정도다.
- 일부 플레이어는 `<font color=\"...\">` 같은 inline style을 부분 지원하지만 cross-player 호환이 낮다.
- avatar image는 plain SRT에 안전하게 저장 불가.

## SRT Feasibility Review

### Option A: portable-first
- save SRT에는 prefix text만 저장
- color/avatar/favorites/custom image는 app/project metadata에만 저장
- 장점: 외부 플레이어 호환성이 가장 높음
- 단점: Taption 외부로 나가면 avatar/color semantics는 사라짐

### Option B: styled-SRT best effort
- save SRT에 prefix + limited color markup를 넣음
- avatar는 여전히 저장 불가
- 장점: 일부 플레이어에서 color distinction 가능
- 단점: player별 표시 차이가 커서 false confidence 위험이 큼

### Option C: dual-save
- plain SRT는 portable text만 저장
- Taption 전용 project/autosave/sidecar metadata에 speaker/avatar/color를 함께 저장
- 장점: 외부 호환성과 내부 fidelity를 같이 챙길 수 있음
- 단점: reopen 경로와 파일 관리 규칙을 명확히 정해야 함

현재 추천:
- 기본 저장은 `Option C`
- plain SRT export는 portable-first
- Taption reopen fidelity는 project/autosave/sidecar metadata로 유지

## First Owner Files To Touch Later

- `iPadSubtitleEditor/Core/Models/SubtitleSegment.swift`
- `iPadSubtitleEditor/Core/Models/SubtitleStyleSettings.swift`
- `iPadSubtitleEditor/UX/Editor/SpeakerPresentation.swift`
- `iPadSubtitleEditor/UI/Editor/SubtitleStylePanelView.swift`
- `iPadSubtitleEditor/UI/Editor/SubtitleEditorPanelView.swift`
- `iPadSubtitleEditor/UI/Editor/SpeakerAssignmentViews.swift`
- `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`
- `iPadSubtitleEditor/Core/SRT/SRTFormatter.swift`
- `iPadSubtitleEditor/Core/SRT/SRTParser.swift`
