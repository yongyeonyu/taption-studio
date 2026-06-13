# Handoff Report — AV1 Playback Toggle/Pause Issue Analysis

## 1. Observation
- When playing AV1 encoded videos in the iOS Taption app, toggling playback to start works correctly, but toggling to pause fails (the video continues playing or immediately resumes playback).
- For regular videos using standard AVPlayer, both play and pause work correctly.
- This issue is investigated by the subagent under role `한결`.

## 2. Logic Chain
- The core issue stems from a race condition in the periodic time observer defined in `ContentViewModel+MediaOpen.swift` (within `prepareLoadedMediaPlayer(for:)`):
  ```swift
  player = playbackController.preparePlayer(
      for: asset,
      ...,
      onTimeUpdate: { [weak self] currentTime, playing in
          Task { @MainActor in
              guard let self else { return }
              self.syncPlaybackState(currentTime: currentTime)
              self.setPlaybackActive(playing)
          }
      },
      ...
  )
  ```
- When a time update triggers, it receives the captured state parameter `playing` (which is `true` during active playback) and spawns an unstructured `@MainActor` Task.
- If the user taps pause, the pause action runs synchronously on the main thread, updates the VM, and pauses the media playback immediately (`setPlaybackActive(false)`).
- Shortly after, the queued asynchronous Task executes and overrides the active state using the stale parameter `playing` (which was captured as `true`).
- For AV1 videos, this calls `syncAV1SoftwarePlayback(playing: true)` on VLC, resuming the video playback. Normal AVPlayer videos are unaffected because `setPlaybackActive(true)` does not trigger a physical restart of AVPlayer, but AV1's software playback wrapper explicitly resumes VLC.

## 3. Caveats
- Since this is a review-only task, no changes have been applied to the codebase.

## 4. Conclusion
- The exact patch point is in `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift` at line 291:
  Change `self.setPlaybackActive(playing)` to `self.setPlaybackActive(self.playbackController.isPlaying)`.
- This ensures that the dynamic, real-time play state of `playbackController` is used when the asynchronous Task runs.

## 5. Verification Method
- Open an AV1 video, toggle playback to play, then toggle it to pause, and ensure both audio and video pause synchronously and stay paused.
