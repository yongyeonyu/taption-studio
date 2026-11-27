# LAYJMP1127: the video keeps its edit-mode size after returning to main

Owner 2026-11-27: "편집모드에서 화면 크기 조정 후 메인으로 나오면 화면 사이즈가
변하지 않는 버그가 있음" (recording `ScreenRecording_11-27-2026 08-20-19_1.MP4`,
iPad, build 375). Owner choice: "메인은 메인 크기 유지".

## What the recording shows (frame measurements, points)

- 0.1 s, main before edit: the player panel spans x 733–1366, y 24–503, and
  the video fills its aspect box (925–1172).
- Edit mode: the owner shrinks the video to about 196 × 347.
- 3.9–8.1 s, back in main: the panel is unchanged (main keeps its size), but
  the video picture stays about 197 × 347, pinned to the panel's top-left,
  with black on its right and bottom.
- 8.2–8.5 s: the ㄴ corner handle moves by about (+57, −72) over a few frames,
  like a drag. After that relayout the video fills the panel again.

So the late change at 8.2 s is a corner resize. The defect is the picture
size between exit and the next relayout.

## Cause

The player surface (`LightweightPlayerLayerView`) is one shared view
(`LightweightPlayerLayerViewStore`). SwiftUI builds the incoming main host
before it dismantles the outgoing edit host, so both hosts can update the same
view. A late `updateUIView` from the edit host re-applied the edit-mode
`renderTargetRect`, which places the `AVPlayerLayer`, over the main host's rect.
Nothing else updates the main host until its inputs change, so the picture kept
the edit size.

This was found from source and the recording. It has not been measured on the
device: the iPad was disconnected, and simulator input needs the owner's
approval.

## Solution

`ios/Taption/UI/Release/LightweightVideoPlayerView.swift`:

- each `LightweightVideoPlayerView` host has a coordinator token;
- the store tracks live hosts, and the newest one owns the surface;
- `update(_:from:...)` records every host's request but applies only the
  owner's (log phase `stale_host_update_ignored` otherwise);
- when the owner is released first, the remaining host's last request is
  applied at once (`owner_released_remaining_host_applied`).

Layout values, edit-mode geometry and the main split are unchanged.

## Acceptance

- In edit mode, resize the video, then return to main: the video fills the
  main player at once, with no edit-size picture or black margins, and the
  main split keeps its size.
- Edit-mode entry still shows no player blink (the surface is still shared).

## Evidence

- Tests in `TaptionTests/UI/LightweightVideoPlayerViewTests.swift`:
  - `lateUpdateFromOutgoingHostDoesNotOverrideIncomingHost()`
  - `releasingTheOwnerAppliesTheRemainingHostsLastRequest()`
- run1 (simulator iPad Pro 13-inch M5, iOS 27.0): `LightweightVideoPlayerViewTests`,
  `EditorInputCallbackVisibilityContractTests`,
  `VideoPlayerPanelViewportPolicyTests`, `NLEClipStripTimelineLayoutTests`. 151
  tests in 4 suites pass, both new tests included.
- run2mut: with the owner guard disabled, the late-update test fails (player
  layer keeps the edit rect). The source was restored afterwards.

## Remaining gates

- iPad: the acceptance steps above, with `video_player_surface_lifecycle` log
  lines from the exit.
