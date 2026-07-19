# Taption 01.03.69 (401)

- Release app version: `01.03.69`
- Document version: `01.03.69-ios`
- App build number: `401`

## Scope

- Use one canonical pixel-space subtitle layout for the video player and transparent subtitle-video export.
- Render the player subtitle with the same Core Graphics rasterizer used by export.
- Scale subtitle style against the full destination-video geometry while encoding only a bottom-aligned transparent strip.
- Preserve ProRes 4444 as the high-quality alpha primary and HEVC-with-alpha as the compatibility fallback.
- Quantize subtitle ownership as half-open frame intervals so adjacent cues switch on exactly one frame and one-frame cues survive.

## Performance contract

- The alpha movie contains only the lower subtitle strip instead of a full transparent video frame.
- Pixel buffers are reused through the writer adaptor pool.
- Frames are appended only at cue/gap boundaries, plus the terminal hold sample.

## Validation contract

- Focused tests encode and decode a real alpha MOV and compare its raster profile with the shared player image.
- Focused tests verify exact cue-boundary sample timestamps and 23.976/29.97/59.94 one-frame scheduling.
- Generic iOS build, connected-iPad install/launch and installed-version readback are separate proof surfaces.
- Full `TaptionTests` remains excluded because of the pre-existing `Import.swift:677` crash.
