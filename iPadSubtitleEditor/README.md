# Taption iPad/iPhone Editor

This repository contains the iPad/iPhone subtitle editor port of the desktop
AI Subtitle Studio workflow.

## Product Goal

- Build a touch-first SRT/video subtitle editor for iPad and iPhone.
- Keep the core subtitle editing behavior compatible with desktop AI Subtitle Studio.
- Use English for all app-visible UI, Help, and App Store-facing text.
- Keep Korean developer notes where they help the owner review direction quickly.

## Desktop Source Of Truth

- Desktop repo: `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- Mobile repo: `/Users/u_mo_c/Documents/ipad Subtitle Editor/iPadSubtitleEditor`
- Before implementing a mobile feature, inspect the matching desktop behavior first.
- Port data rules and interaction contracts to Swift/iOS; do not copy Python/PyQt UI code directly.

## Current App State

- Version baseline: `00.00.01`
- Platform: iPad first, iPhone layout prepared through movable widget specs.
- Implemented: file open with one-file same-basename subtitle/video auto pairing plus silent import-time folder-scope reuse, subtitle editor, lightweight video player, waveform extraction, longer-of-video/subtitle frame-based ruler/timeline plus global-canvas duration, blank waveform tails after media end, trailing silence synthesis for video-only tails, subtitle segment track, gesture undo/redo, footer `Settings` menu with persisted trackpad direction / White Mode / shared text-scale controls, direct-save plus numbered Save As summary, expanded Video Info, keyboard-free Go to Frame, desktop `.aissproj` editable `final.srt` support, Voice placeholder/live speech/live VAD flows with route guidance, Help model, and JSONL automation logs.
- Latest verification: 2026-05-28 timeline-duration validation passed with focused `188 tests in 5 suites`, stable UI smoke `1 test`, and snapshot `Reports/Snapshots/latest_timeline_length_waveform_tail_app.png`.
- Current queue source: `ACTION_ITEMS.md`; completed history now lives in `complete_action_item.md`, and the current top unchecked item is now the Phase 10 `Apple Developer Program` activation check.
- Current execution rule: process only the top unchecked item unless the owner explicitly redirects.

## Important Documents

Read these first in a new work session:

1. `AGENTS.md`
2. `ACTION_ITEMS.md`
3. `complete_action_item.md` when past completed context matters
4. `README.md`
5. `CODEMAP.md`
6. `test_case.md`
7. `test_result.md`
8. `waste_action_item.md`
9. `lesson_n_learned.md`
10. `FILE_STRUCTURE.md`
11. `Docs/MOBILE_RELEASE_ROADMAP.md`
12. `Docs/AUTOMATION_LOGGING.md`
13. `Docs/APP_PRIVACY_DRAFT.md`
14. `Docs/TAPTION_BRANDING.md`
15. `Reports/Morning/latest.md`
16. `Reports/LocalFixtures/latest.md`
17. `Reports/Morning/new_chat_handoff_2026-05-27.md`

## Common Commands

```bash
Scripts/check_local_fixtures.sh
Scripts/run_progress_checkpoint.sh
Scripts/capture_simulator_snapshot.sh
Scripts/local_llm_delegate.sh --task summarize-log --prompt "Summarize the failing test log." --file Reports/Logs/unit-tests.log
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests
```

Local LLM workflow details live in `Docs/LOCAL_LLM_WORKFLOW.md`. The default
local model is `deepseek-coder:6.7b`, and the intended pattern is:

- local LLM drafts and summaries
- Codex final review, edits, tests, and reporting

For connected iPad/iPhone checks:

```bash
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```

## Reporting Rules

- Keep chat reports short and in Korean honorifics.
- If a snapshot is generated, show it inline in chat, not only as a path.
- Keep long logs under `Reports/Logs/`.
- Keep latest screenshots under `Reports/Snapshots/`.
- Update `Reports/Morning/latest.md` with `Scripts/write_morning_report.sh` after meaningful work.

## Release And Distribution

- Do not commit, push, archive, upload, tag, or submit to TestFlight/App Store unless the owner explicitly asks.
- Keep TestFlight/App Store docs as preparation until the Apple Developer Program path is active.
- DMG packaging is not part of this iOS app workflow.
