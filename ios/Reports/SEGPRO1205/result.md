# SEGPRO1205 — subtitle segment pro-tool look

## Request
Owner 2026-12-05: make the timeline feel like a commercial editor (Final Cut,
Premiere, DaVinci, CapCut, LumaFusion). Focus on subtitle segments: silence
outline, text display/truncation across zoom, arrow shape, max zoom-out
handling. Preview first. Owner chose "시안 B" in full, and placed the
typing-effect glyph "왼쪽 화살표 부분 위에… 크기에 맞춰서".

## Cause
- Every segment painted a 24 pt block arrow pair, so a dense lane was mostly
  arrows. Idle silence had a black 1 pt frame that out-shouted the subtitles.
- Below the box LOD all segments became the same grey bar; nothing said who
  speaks.

## Solution (branch `claude/project-thread-wnk7af`)
- `SubtitleSegmentVisualContract`: `paintsBoundaryHandle` (highlighted or
  live move only), one end-cap handle path (`boundaryHandlePath`,
  `boundaryCentredHandlePath`), speaker stripe rules and `speakerColor(hex:)`,
  silence dash `[2, 2]` with `usesSilenceDashedOutline`.
- Retained node (`TimelineSegmentSurfaceHostUIView+SegmentNode.swift`): idle
  handles paint clear (layers, placement and hit targets unchanged), handle
  paths from the contract, 3 pt leading speaker stripe, speaker-coloured dense
  bar, dashed idle silence outline.
- Live trim overlay and SwiftUI press glyph use the same end-cap path
  (`TimelineSegmentSurfaceHostView.swift`, `TimelineDiamondHandleView.swift`).
- `TimelineSnapshot.Segment.speakerColorHex` from
  `SubtitleStyleSettings.speakerColorHex(forSpeakerID:)`.
- Idle silence stroke now uses `inactiveSegmentStroke`, not black `gapStroke`
  (token unchanged, so its contrast test still applies to other users).
- Typing-effect badge: 9 pt glyph, 3 pt leading / 5 pt top inset, above the
  start handle.

Not changed: text top alignment (owner directive 2026-07-29 keeps one
top-aligned layout at every zoom), clip-strip and waveform arrows (other
owners), rounded segment corners.

## Acceptance
- Idle segment: no handle paint, stripe in speaker colour, silence dashed.
- Selected segment: handle pair painted, no stripe, silence solid.
- Edges of idle segments still trim (hit targets unchanged).

## Evidence
- 2026-12-08, tree = branch merged with main `403a1404d`, iPad Pro 13 simulator
  (iOS 27.0), Debug: 7 suites, 287 tests passed (TimelineSegmentSurfaceHostTests,
  SubtitleSegmentArrowVisibilityPolicyTests, SubtitleBoundaryHandleVisualPolicyTests,
  NLEClipStripTimelineLayoutTests, SubtitleTypingEffectTimelineRefreshTests,
  SubtitleSegmentInteractionContractTests, EditorChromePaletteWhiteModeContrastTests).
  The two new tests appear by name in the log.
- Fix disabled (`paintsBoundaryHandle` → true, `usesSilenceDashedOutline` →
  false): both new tests fail with 6 issues (idle handle fill/stroke not
  clear, silence not dashed, contract rule). Source restored afterwards.
- Simulator evidence only; no physical claim. No new `@Published`, so the
  Release stack gate was not run for this change.

## Remaining gates
- Physical iPad check at three zoom steps, light and dark theme
  (`ACTION_ITEMS.md` §2 "SEGPRO1205 segment look").
