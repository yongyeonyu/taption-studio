# LONG_FILE_OWNERSHIP_MAP.md

큰 파일을 새 채팅 초반에 빠르게 경계하기 위한 문서다.

## Current Long Owners

측정일: `2026-05-31`

| File | Lines | Note |
| --- | ---: | --- |
| `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift` | 5603 | 타임라인 / 웨이브폼 / 세그먼트 / 플레이헤드 UI owner. 최우선 분리 후보 |
| `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift` | 5062 | import / playback / subtitle mutation / undo / voice / export state owner |
| `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift` | 4216 | 기능별 test file 분리 후보 |
| `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift` | 1859 | layout host + focus + routing. edit logic 추가 주의 |
| `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift` | 981 | touch-widget lifecycle owner |
| `iPadSubtitleEditorUITests/iPadSubtitleEditorUITests.swift` | 783 | UI smoke 집적도가 높음 |

## Immediate Guardrails
- 새 기능 추가 전 owner를 먼저 점검한다
- UI 파일 안으로 pure rule을 더 밀어넣지 않는다
- 분리할 때 behavior 변경을 같이 하지 않는다
- 분리 후에는 적어도 focused tests와 snapshot proof를 다시 만든다

## Immediate Split Direction
- `VideoTimelinePanels.swift`
  - waveform / ruler
  - segment track
  - playhead visuals
  - popup presentation seams
- `ContentViewModel.swift`
  - import
  - undo/redo focus
  - voice input state
  - save/export
- `ContentViewModelTests.swift`
  - import
  - voice
  - undo/redo
  - timeline behavior
