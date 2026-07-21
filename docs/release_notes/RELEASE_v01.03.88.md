# Taption 01.03.88 (420)

- Release app version: `01.03.88`
- Document version: `01.03.88-ios`
- App build number: `420`
- Bundle identifier: `com.taption.app`

## Scope

- Fix: NLE clip trim (dragging a clip's edge arrow) did nothing on device — no boundary-shadow preview, no commit, even after selecting the clip. Root cause: the timeline scrub gesture is `.highPriority` (a blocking touch overlay over the whole lane); only the rects returned by `nleClipTrimHandleScrubExclusionRects` pass touches through to the trim gesture, but those rects only covered the *selected* clip's edges and only a `touchTargetSize`-tall band pinned to the top of the strip — while the interactive trim arrows sit at the vertical center of the full waveform-height strip (`trimHandleSurfaceHeight == waveformHeight`) and every clip's arrows are directly draggable. The scrub overlay therefore swallowed the drag before the trim gesture could receive it. The exclusion columns now span the full band height and are emitted for every clip edge, matching the actual handle geometry.

## Verification

- Simulator BUILD SUCCEEDED (iPad Pro 11-inch, Debug); version checkpoint 1/1 PASS.
- Touch behavior is device-only: on-device confirmation that dragging any clip's edge arrow trims (shadow preview + commit) belongs to Dex + owner.
