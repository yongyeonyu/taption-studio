# Taption 01.03.63

Release app version: `01.03.63`
Document version: `01.03.63-ios`
App build number: `395`

## Subtitle split correctness

- Captures the main timeline playhead frame once when the subtitle split popup opens.
- Keeps the captured split frame fixed while the popup text cursor moves.
- Uses the live text-input draft immediately when opening the split popup.
- Flushes pending editor-row and timeline-row text before non-text actions without creating duplicate no-op edits.

## Validation scope

- Focused `SubtitleSplitDraftStateTests`
- Generic/device build and connected-iPad install/readback
- Full `TaptionTests` excluded because of the pre-existing `ContentViewModelTests+Import.swift:677` crash.
