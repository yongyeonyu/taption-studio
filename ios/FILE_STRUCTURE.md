# FILE_STRUCTURE.md

현재 구조와 앞으로 유지할 분리 기준만 짧게 남긴다.

## Current Shape
```text
iPadSubtitleEditor/
  AGENTS.md
  ACTION_ITEMS.md
  README.md
  CODEMAP.md
  test_case.md
  test_result.md
  complete_action_item.md
  lesson_n_learned.md
  waste_action_item.md
  Docs/
  Reports/
  Scripts/
  iPadSubtitleEditor/
    ContentView.swift
    iPadSubtitleEditorApp.swift
    Core/
    UX/
    UI/
  iPadSubtitleEditorTests/
  iPadSubtitleEditorUITests/
```

## Layer Rules
- `UI`
  - SwiftUI / UIKit view composition, layout, visible chrome
- `UX`
  - gesture intent, focus, snapping, selection, timeline behavior, edit flow
- `Core`
  - models, parser/formatter, files, speech, media, export, reusable pure logic

## Split Rules
- View 파일에 file IO, parser, frame math를 넣지 않는다
- 테스트 가능한 규칙은 `UX` 또는 `Core`로 뺀다
- 1500줄이 넘는 owner는 새 기능 추가 전에 분리를 검토한다
- behavior-preserving split이라도 build / tests / snapshot proof는 유지한다

## Current Split Priorities
- `VideoTimelinePanels.swift`
- `ContentViewModel.swift`
- `EditorCanvasView.swift`

자세한 수치는 `LONG_FILE_OWNERSHIP_MAP.md`를 본다.
