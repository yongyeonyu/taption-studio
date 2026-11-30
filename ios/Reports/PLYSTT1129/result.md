# PLYSTT1129 — playback does not start after speech recognition (iPad)

Owner report 2026-11-29 22:49 KST, iPad Pro wired, FINALiER 00.03.72 (378)
Debug. Evidence: `20261129-224902-ipad-latest.jsonl`, `screen1.png` (read-only
log pull and screenshot; nothing was run inside the owner's app).

## Observed (device log)

- Media `dji_export_20261129_215057_0.f_compose_0.MOV`, 3840x3840, 60 fps,
  1557 frames.
- Before recognition, play works: 13:37:27Z frames 10 → 115 → 235 in 4 s,
  render clock `playing` throughout, pause committed frame 316.
- Recognition: started 13:39:31Z, stopped by the menu 13:41:45Z, restarted
  13:41:46Z, completed 13:46:54Z (307 s). At completion
  `whisper_post_stt_playback_timeline_cache_prewarmed` with
  `post_stt_playback_preroll_requested=true`.
- After recognition, five play requests (13:48:18Z–13:49:00Z): each logs
  `video_playback_toggled is_playing=true` and `play_requested`
  (`time_control_status=waiting`, `AVPlayerWaitingWhileEvaluatingBufferingRateReason`),
  the render clock extrapolates for about 280 ms (498 → 511) and then reports
  `idle_state=stale_playback_anchor`, and the pause commits the start frame
  (498 → 498, 483 → 483). No player time update arrived. Process CPU 10–18 %
  against 31–47 % during working playback.
- Paused seeks still work after recognition (nine drag seeks, the screenshot
  shows frame 919).

## Cause

Not determined. Competing causes:

1. `prerollForImmediatePlayback()` after recognition
   (`ContentViewModel+WhisperProgressiveRecognition.swift`,
   `player.preroll(atRate:)`) leaves AVPlayer unable to start. The call has
   been in the source since `288bda703`, so it would need a second condition
   (this media, the cancelled first run, or the wait setting).
2. The audio side of the item cannot start (seeks render video, playback needs
   the audio renderer). The play path re-activates the playback session on
   every request, so a left-over record session is unlikely.
3. The stopped-then-restarted recognition left a lane holding the player or
   its item.

## Measurements after the report

- Simulator `sim1.log` (`VideoPlaybackPrerollThenPlayTests`, tiny video
  without audio): play advanced 1.5 s in 1.5 s with no preroll, after a
  preroll, after a preroll plus three paused seeks, and with the preroll still
  pending. So the preroll alone does not block playback there. Cause 1 is not
  ruled out for the device or for media with audio.
- Reading the recognition completion path found no other call on the player.

## Change (380)

- `VideoPlaybackUXController` emits one `play_progress_check` diagnostic a
  second after each play request (dropped when paused or the player changed):
  player advance, rate, item status and error, the wait setting, delivered
  time updates and the refresh lease, with a verdict
  (`advancing`, `player_not_advancing`, `time_updates_not_delivered`).
  `ContentViewModel+PlaybackDiagnostics.swift` logs the fields.
- Found on the way: `VideoPlaybackUXController.init` asserted main-actor
  isolation inside the rate subscription's replay (`PLAYRT1129`, in 379), so a
  controller made off the main thread crashed
  (`VideoPlaybackUXControllerTests`, `sim2.log`). The replay is dropped; the
  current rate is read directly.
- Tests `sim3.log`: 24 tests in 4 suites passed
  (`VideoPlaybackPrerollThenPlayTests` 7, `VideoPlaybackUXControllerTests`,
  `VideoPlaybackUXControllerRateTests`, `PlaybackRateStoreTests`).

## Remaining gates

- Cause and fix: not done. The next occurrence on the iPad with 380 names the
  branch through `play_progress_check`.
- Whether reopening the project restores playback (not observed).
