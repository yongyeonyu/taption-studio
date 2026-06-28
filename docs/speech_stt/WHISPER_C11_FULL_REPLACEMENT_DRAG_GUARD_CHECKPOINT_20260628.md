# Whisper C11 Full-Replacement Drag Guard Checkpoint - 2026-06-28

## Scope

- Owner path: Taption `applySpeechAutoCaptionSegments(_:sourceLabel:)`.
- Goal: prevent full-replacement STT results from mutating `subtitles` while a
  timeline drag transaction is active.
- Boundary: this checkpoint does not replace the progressive Whisper guard from
  C10. It closes the older full-replacement path used by proof/beta fixture
  entry points.

## Change

- `ContentViewModel` now keeps one latest pending full-replacement packet in
  `pendingSpeechAutoCaptionReplacement` while `timelineDragSession != nil`.
- `applySpeechAutoCaptionSegments(_:sourceLabel:)` returns immediately during an
  active drag and logs `speech_auto_caption_deferred_for_drag`.
- Drag terminal paths flush the pending replacement after the drag transaction
  exits and log `speech_auto_caption_deferred_applied`.
- Finish paths protect subtitles that were changed by the just-committed drag
  before applying the pending full replacement. Cancel paths apply the latest
  pending full replacement because no user drag edit was committed.
- Editor exit, subtitle close/regeneration, video close, Recognition start/stop,
  and progressive proof start clear the pending full-replacement packet.

## Proof

- Focused simulator test:
  `TaptionTests/ContentViewModelTests/speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive`
- Focused simulator test:
  `TaptionTests/ContentViewModelTests/finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit`
- Focused simulator test:
  `TaptionTests/ContentViewModelTests/cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement`
- Command:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive -only-testing:TaptionTests/ContentViewModelTests/finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit -only-testing:TaptionTests/ContentViewModelTests/cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement -quiet`
- Result: passed.
- Generic build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Result: passed.
- Broader `TaptionTests/ContentViewModelTests` was attempted twice and failed as
  a whole suite with unrelated/order-state symptoms. The reported failure subset
  passed when rerun directly, and the closest progressive STT test also passed
  standalone. This is not counted as C11 proof.

## Notes

- A plain connected-iPad install/log collection does not prove this guard unless
  the run triggers full replacement during an active drag and records both
  `speech_auto_caption_deferred_for_drag` and
  `speech_auto_caption_deferred_applied`.
- Do not use placeholder analyzer flags for this checkpoint. Current proof is
  focused XCTest plus build until a device runner explicitly exercises this
  race.
