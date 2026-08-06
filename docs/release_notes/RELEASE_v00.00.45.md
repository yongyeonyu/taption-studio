# Taption 00.00.45 (46)

- Release app version: `00.00.45`
- Document version: `00.00.45-ios`
- App build number: `46`
- Engine contract: `01.06.00`

This candidate makes the Auto Caption timing pipeline single-pass and ordered:
VAD, Whisper using VAD boundaries, one LoRA pass, one final DL correction, one
cut-boundary magnet pass, then publication. Source FPS, exact frame boundaries,
project persistence, and export timing remain protected.

It also corrects speaker-avatar orientation in the shared player/export raster
and adds a project-persisted 1–4 speaker recognition limit. Automatic speaker
labels always begin with Speaker 1 and then follow first-appearance order.

## Changed

- Whisper decoding continues to use VAD windows and speech edges, while the
  learned DL profile is reserved for the final timing stage.
- LoRA language packaging is applied once. Final snapshot conversion no longer
  reapplies it before publication.
- DL timing correction runs once before the optional cut-boundary magnet. The
  magnet runs once when enabled and leaves the final DL timing unchanged when
  disabled.
- Post-publication cut/gap mutation was removed. Completion now only consumes
  the run-scoped magnet arm, preventing a second timing rewrite.
- Bounded diagnostics record the selected pipeline, magnet state, and actual
  snapped-edge count.
- Speaker avatars are locally unreflected inside the top-left subtitle overlay
  context, preserving crop and position while keeping asymmetric image pixels
  upright in both the video-player preview and export.
- The Speaker Recognition tab can set a project-specific speaker limit from 1
  through 4. One assigns every valid row to Speaker 1; higher values cap the
  recognizer without inventing speakers that the audio does not support.
- Previous, imported, manual, and learned speaker slots no longer reorder
  automatic visible labels. The first detected voice is Speaker 1, followed by
  Speaker 2 through Speaker 4 in chronological first-appearance order.
- The existing optional FluidAudio `v0.15.5` CoreML diarization route remains
  the selected commercial open-source backend: Apache-2.0 SDK, CC-BY-4.0 pinned
  weights, verified per-file before local inference, with bundled attribution.
- `아이디어.md` records the word-level subtitle motion-system concept without
  changing shipping app behavior.

## Evidence status

- Auto Caption order and timing focused tests passed 7 of 7.
- Related speech/timing regression suites passed 577 of 577.
- The production source-order guard passed 1 of 1.
- Speaker/avatar focused tests passed 52 of 52; the current combined caption,
  speaker, settings, renderer, and model-selection regression passed 838 of
  838.
- The opt-in FluidAudio lifecycle proof passed 1 of 1 on the simulator:
  download, pinned digest verification, CoreML inference, corruption rejection,
  and deletion.
- Version, documentation, patch-whitespace, signed device build, connected-iPad
  install, and installed bundle readback are required from this clean release
  commit before device delivery is complete.
