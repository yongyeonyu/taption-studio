# RELEASE v00.00.10

Release date: 2026-06-11
Phase: IOS_EDITOR_RELEASE_v00_00_10
Base branch: `main`
Immediately previous release: `v00.00.09`
Release app version: `00.00.10`
Document version: `00.00.10-ios`
TestFlight build number: `22`

## Summary

v00.00.10 advances the current Taption release candidate on `main` by consolidating the repo documentation layout, tightening timeline/editor interaction behavior, and replacing the old static Help asset flow with a Notion-backed runtime help pipeline that still preserves in-app automatic translation.

## Highlights

- **Repo Documentation Consolidation**:
  - Promoted the repo-root `docs/` tree to the active documentation hub and removed the duplicated `ios/Docs` / `ios/RELEASE_*` release-note surfaces from the shipping workflow.
  - Updated release verification ownership so version checks now follow `docs/release_notes/`.
- **Notion Help Runtime Integration**:
  - Kept Korean help topics as the source-of-truth content, added public Notion runtime loading, and preserved automatic translation for non-Korean app languages.
  - Dropped dependence on bundled help image assets for the primary help text path and refreshed the Notion sync script so page summaries and slide bullets stay aligned with the app parser.
  - Kept Privacy Policy and Open Source Notices as English legal-source topics.
- **Editor and Timeline Interaction Tightening**:
  - Expanded subtitle drag/edit ownership across `ContentViewModel+SubtitleDrag.swift` and `ContentViewModel+SubtitleEdit.swift`.
  - Continued cleanup around playhead, trackpad, waveform, viewport, and boundary-adjustment behavior to support the active timeline hotfix batch.
- **Keyboard and UI Routing Cleanup**:
  - Replaced the older global keyboard shortcut responder path with the current `GlobalKeyboardShortcutView` flow.
  - Refined editor canvas, video player, and settings popup behavior to fit the current iPad release UI contract.
- **Localization and App-Visible Copy Sync**:
  - Refreshed app UI localization surfaces, Korean strings, and help-language tests so localized preview and translated help caches match the new help source flow.

## Verification

- `python3 -m py_compile ios/Scripts/sync_notion_help.py`
- `git diff --check -- ios/Taption/Core/Common/Help/HelpContent.swift ios/Taption/Core/Common/Help/NotionPublicHelpLoader.swift ios/Taption/UI/Release/Components/Help/HelpScreenView.swift ios/TaptionTests/Core/Help/NotionPublicHelpLoaderTests.swift ios/TaptionTests/Core/Help/HelpLanguageTests.swift ios/Scripts/sync_notion_help.py`
- `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination "platform=iOS Simulator,name=iPad Air 11-inch (M4)" build-for-testing -quiet`
- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination "platform=iOS Simulator,name=iPad Air 11-inch (M4)" -only-testing:TaptionTests/NotionPublicHelpLoaderTests -only-testing:TaptionTests/HelpScreenViewTests -only-testing:TaptionTests/HelpLanguageTests -only-testing:TaptionTests/HelpContentTests -quiet`
