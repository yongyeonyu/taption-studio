---
name: taption-edit-timeline
description: Implement or diagnose Taption timeline, playback, subtitle-segment, clip, waveform, playhead, pinch, drag, trim, cut, edit-mode, or keyboard interaction changes. Use for editor correctness or responsiveness work where frame-exact full-surface behavior must be preserved; do not use for unrelated release metadata or documentation-only tasks.
---

# Edit the Taption timeline safely

## Establish the owner and symptom

1. Preserve the current dirty worktree.
2. Read the closest owner in `docs/project_reference/CODEMAP.md`.
3. Inspect the current screenshot, recording, log, report or selected source
   before theorizing.
4. For an unknown-cause bug, use:
   `reproduce -> competing hypotheses -> cheapest distinguishing measurement`.
5. Read only the relevant product contract:
   - all editor input: `docs/product_behavior/EDITOR_INPUT_CALLBACK_VISIBILITY.md`
   - subtitle segments: `docs/product_behavior/SUBTITLE_SEGMENT_UX_SCENARIO.md`
   - keyboard scenes: `docs/product_behavior/KEYBOARD_INPUT_SCENES.md`
   - performance method: `references/benchmarking.md`

## Preserve the absolute interaction contract

- Keep the complete playhead handle and tail fixed at one shared center X
  during playback, seek, scrub, pan, drag and zoom.
- Present video, ruler, waveform, clips, subtitle blocks and text, active
  editor, selection and highlights at one exact project frame on every input
  update.
- Move all playback surfaces from the same AVPlayer timebase and frame-to-X
  transform.
- Keep every visible timed subtitle block and its text present.
- Reproject retained subtitle and clip vector nodes during pinch. Keep glyphs,
  filenames, strokes, handles and hit targets fixed in screen space.
- Keep trim destination previews visible on every input frame.
- Preserve pan/zoom, selection, trim and edit semantics from ruler, clip,
  subtitle and empty-canvas regions.
- Restore saved cut-delete controls after reopen.

A faster path that freezes, hides, stretches, ghosts or delays any required
surface until release is a functional failure.

## Implement the smallest complete change

- Keep decoded media and waveform peaks source-owned; timeline trim, cut and
  movement should change in/out mappings instead of forcing source re-decode.
- Keep user-visible layer placement separate from output-track ownership.
- Borrow open-source NLE concepts only. Do not copy GPL/AGPL code into the paid
  closed-source app; require explicit review for any LGPL dependency.
- Use transient preview state for per-input visible updates.
- Commit document, undo and save state exactly once on release.
- Avoid whole-document sorting, diffing, persistence or waveform work per
  input frame.
- Reuse valid frame, subtitle, clip and waveform indexes.
- Keep exact FPS, frame boundaries, subtitle timing, project data and export
  output.
- Do not change established UI layout or interaction semantics beyond the
  explicit owner request.
- Keep iPad and iPhone public behavior equivalent; vary only layout or resource
  tuning.

## Route keyboard and text-focus changes

Start with the current matches for:

- `EditorInputScenePolicy`
- `EditorTextInputNavigationController`
- `EditorCanvasView+Keyboard`
- `SubtitleMultilineTextInputView`
- `KeyboardRetentionResponderView`
- `GlobalKeyboardShortcutView`
- `PencilInputPolicy`

Focused proof begins with the matching
`EditorInputScenePolicyTests`,
`EditorTextInputNavigationControllerTests`,
`EditorExplicitKeyboardHideStickinessTests`,
`KeyboardShortcutCatalogTests` and
`SubtitleMultilineTextInputViewTests`. On a device, verify explicit keyboard
hide, deliberate re-entry, playback cursor restoration, drag-session retention
and a real external keyboard separately.

## Measure without weakening behavior

- Treat the `4.167 ms` synchronous work budget and physical display
  presentation budget as different metrics.
- Measure model/frame commit, visible presentation, preview seek and decoder
  settle separately.
- Use one representative saved project with real media and subtitles.
- Reject synthetic or missing-media results for touch, playback, keyboard,
  pinch or visual conclusions.
- Store per-run results under `ios/Reports/`; do not copy them into this skill
  or a product document.

## Validate

Use `$taption-validate-change`. Prefer focused owner tests first, then the
smallest physical proof that can establish the requested behavior. A static
screenshot alone does not prove motion.
