# Project Structure Map

This document defines the layout of the repository, key directories, layer rules, and structural split policies.

---

## 1. Directory Tree

```
taption/
├── AGENTS.md                   # Root-level bootstrap and operating rules for agents
├── README.md                   # Root-level general user README
├── ios/                        # iOS App Workspace (SwiftUI / Xcode)
│   ├── Taption.xcodeproj       # Xcode Project
│   ├── Taption/                # App source code
│   │   ├── Core/               # Models, file I/O, speech, export, pure logic
│   │   ├── UX/                 # Gesture intent, viewport snapping, timeline flow, interface settings/palette/catalog (Common)
│   │   └── UI/                 # SwiftUI Views, view controllers, styling, ContentViewModel + extensions (Release/Common)
│   ├── TaptionTests/           # Unit tests
│   └── TaptionUITests/         # UI automation tests
├── android/                    # Android app workspace
├── build/                      # Temp build and logging workspace
├── docs/                       # Consolidated developer documentation
│   ├── releases/               # Chronological release note checkpoints
│   │   ├── RELEASE_v01.00.00.md
│   │   └── ...
│   ├── PROJECT_STRUCTURE.md    # This project structure map
│   ├── ACTION_ITEMS.md         # Active backlog queue (source of truth)
│   ├── test_case.md            # QA and verification policy
│   ├── test_result.md          # Latest QA test run validation
│   ├── lesson_n_learned.md     # Repeat-prevention lessons
│   ├── waste_action_item.md    # Rejected experiments and failures archive
│   ├── term_mapping.md         # Korean-to-Swift term mapping dictionary (dictionary)
│   ├── CODEMAP.md              # Navigation map of critical owner files
│   └── ... (Other technical design and policy documents)
└── Scripts/                    # Common helper utilities and automation scripts
```

---

## 2. Layer Rules

To maintain high maintainability and testability, code inside `ios/Taption/` is split into three core layers:

1. **`UI` (User Interface)**
   - SwiftUI/UIKit view compositions, basic visual layouts, buttons, and panels.
   - *Rule*: Keep view files visual-only. No file I/O, parser routines, or direct frame calculations.

2. **`UX` (User Experience & Flow)**
   - Gesture processing, timelines, snapping logic, focus management, active selection state, and undo history focus resolvers.
   - *Rule*: Focus on user flow intent. Keep separate from drawing logic to support isolated unit testing.

3. **`Core` (Business & Media Logic)**
   - Subtitle model definitions (`SubtitleSegment`), subtitle serializers (`SRTFormatter`), audio/video synchronization (`FrameClockSync`), VAD capture, and export renderers.
   - *Rule*: Must be 100% pure Swift, dependencies-isolated, and easily unit-testable.

---

## 3. Code Splitting Rules

- **No I/O in Views**: Do not place network, file access, parser, or database logic in UI views.
- **Extract Testable Rules**: Extract snapping bounds, boundary clamping, and versioning checks into `UX` or `Core` where they can run inside target tests.
- **File Length Limits**: Files exceeding 1,500 lines should be audited and split prior to adding new functionality.
- **Verification Integrity**: Any modular splitting must preserve Xcode build compatibility, test verification passes, and snapshot proofs.

---

## 4. Documentation Mapping

All developer documentation is centralized under the `docs/` folder:
- **Active Task Queue**: [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/ACTION_ITEMS.md)
- **QA & Test Plan**: [test_case.md](file:///Users/u_mo_c/Documents/taption/docs/test_case.md)
- **Last Verification Run**: [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/test_result.md)
- **Korean Term Mapping**: [term_mapping.md](file:///Users/u_mo_c/Documents/taption/docs/term_mapping.md)
- **Archived Decisions & Learnings**: [lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/lesson_n_learned.md), [waste_action_item.md](file:///Users/u_mo_c/Documents/taption/docs/waste_action_item.md), [complete_action_item.md](file:///Users/u_mo_c/Documents/taption/docs/complete_action_item.md)
