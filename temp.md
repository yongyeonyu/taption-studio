# Main candidate and iPad handoff

- [ ] `REL18IPD01` Freeze the currently approved encoding and Auto Caption
  changes as the next patch/build candidate, validate the admitted scope,
  commit and push it directly on `main`, then build, install, launch and read
  back that exact clean candidate on the dynamically connected iPad. Finish
  with `main` clean and synchronized; keep unobserved interaction and 4K
  performance items as separate physical gates.

# Build 148 video-export thermal regression

- [ ] `EN18HOT148` The matching iCloud log proves build `148`, version
  `00.01.47`, SHA `deb68b6ee505`, and a `2,423,990 ms` 3840x2160 HEVC export
  using `com.apple.videotoolbox.videoencoder.hevc` with hardware enabled.
  Named stages total only about `780,847 ms`; roughly `1,643,143 ms` was
  unclassified writer-readiness waiting while pixel conversion alone consumed
  `121,941 ms`. The current renderer now records `writer_backpressure` around
  that wait. Repeat the same fixture/settings on physical iPad and classify
  elapsed time, peak memory and thermal behavior; simulator timing cannot close
  the reported heat regression.

# Encoded-video optimization physical gate

- [ ] `TE18ENGIN1` The Studio export path now adopts the first-party Taption
  Encoder performance boundary from private repository
  `yongyeonyu/taption-encoder` at
  `1fab2e446ce2d0f6a19774bc8c4568fe9226925a`: bounded asynchronous frame
  submission, source-frame-count scheduling and cooperative writer
  backpressure. Studio retains strict hardware confirmation, cancellation,
  color/HDR/alpha, audio, layered composition and project/frame ownership. The
  repository has no root license file, so provenance is recorded as same-owner
  first-party reuse. Build `151` passed a 640x360 physical-iPad HEVC export with
  the effective Apple hardware encoder, audio/duration/cancellation parity,
  nominal thermal state and all new stage keys. Its `831.5 MB` peak RSS and
  `8,937 ms` render time are not comparable to the missing 4K fixture. Require
  same-fixture physical-iPad parity, elapsed time, peak-memory and thermal
  evidence before accepting the migration.

- [ ] `GH18ENCOPT` The current GitHub revision/license audit and the narrow
  first-party VideoToolbox change are recorded under
  `.agents/skills/taption-validate-change/references/`. After an approved iPad
  install, run repeated same-fixture H.264, HEVC, HDR/10-bit and alpha exports;
  accept the optimization only if total or named-stage time improves without
  higher peak memory, thermal regression or pixel/color/alpha mismatch.

# Auto Caption power physical gate

- [ ] `VAD18MID50` and `VAD18DLMID` source work is complete: the completed STT1
  preview and final publication now use a verified DL boundary inside the two
  VAD lines first, otherwise their canonical integer-frame midpoint (`50:50`).
  Generic learned duration/CPS timing and exact-cut snapping remain final-only,
  and 78 focused/regression simulator tests pass. After an approved install,
  verify the shared boundary, persistence and DL/midpoint provenance on a real
  physical-iPad VAD gap.
- [ ] `AC18LOGBUG` The current source now routes an explicit speech-language
  setting as a hard pin and Automatic from the iPad primary language, rebuilds
  an unreadable shared CAF on an immediate restart, and clamps generated cues
  to the media window. Focused and timing regression tests pass. After an
  approved install, verify the 8-second English `Welcome to Taption` fixture in
  Automatic with English first in iPad Languages, an explicit Korean override,
  stop/immediate restart, and a final cue that never exceeds the media end.
- [ ] `AC18POWER0` Implementation and focused source/simulator tests are
  complete. After an approved install, verify the localized prompt appears
  before Auto Caption creates a job on battery and unknown power, Continue on
  Battery starts a cancellable run, Cancel creates no job, and charging/full
  starts without the battery prompt.
- [ ] `AC18CUTZER` Implementation and policy tests are complete. On the same
  physical run, verify configured `+1...+10` is shown and logged as effective
  `0` on battery/unknown, `-10...0` is unchanged, external power retains the
  configured value, and the stored preference plus existing cut boundaries are
  unchanged after completion.

# Remaining physical-device interaction gate

- [ ] `LOG6P4N8Q2` Build `151` is installed and independently read back on the
  iPad. Its automated model fixture passed boundary resize and whole-segment
  move, while the overall fixture remains a harness failure in unrelated
  legacy L-handle and gap-index checks. Physically reproduce dissolve-aware clip
  cut, hard-cut-only split, new-boundary dissolve creation, subtitle-time
  Apply/no-op, same-gesture move reversal, Special-button hold movement,
  chapter popup geometry, centered time popup, fullscreen seek and
  original-source fullscreen. Read the current app container afterward and
  verify projected/canonical cut frames, transition input source/topology
  revision, subtitle timing commit and drag-direction events separately from
  build/install evidence.

# Encoded-video physical-device performance gate

- [ ] `ENC7H3M9Q2` After an explicitly approved build/install, export the
  representative 4K fixture as H.264 and HEVC on iPad, then export a selected
  full-canvas HEVC-alpha subtitle track. Confirm the recorded effective
  VideoToolbox encoder ID and hardware flag, Metal compositor, decode,
  subtitle-raster, composite, pixel-conversion, audio-copy and encode/mux stage
  timings, cancellation, color, audio, duration, transparent alpha, configured
  aspect/resolution and fullscreen placement parity. Force the
  hardware-unavailable route once and confirm the localized notice is shown and
  no encode or output file starts. Compare against the build 143 baseline of
  551,936ms for a 3840x2160 HEVC source/output. Build `151` has only the smaller
  640x360 HEVC hardware/export/cancellation proof described under `TE18ENGIN1`.

# Special-button subtitle move-mode redesign

- [ ] `SP18CHORD1` Disconnect the current per-button long-press entry path and
  rebuild the Special `<<` / `>>` interaction as one explicit mode. Pressing
  both buttons simultaneously enters subtitle move mode and changes both button
  backgrounds using the active theme color. The currently highlighted real
  subtitle becomes the move target and is rendered with a black background,
  blue border and white text. While the mode is active, tapping `<<` or `>>`
  moves that subtitle's actual timeline time by exactly one previous/next
  subtitle position; holding repeats the same real move and accelerates up to
  `x2`. Preserve exact frame timing, live timeline visibility and a single
  document/undo/save commit per completed interaction.
  Pressing `<<` and `>>` simultaneously again exits the mode. A hold repeats at
  one subtitle per `0.5` seconds, then after one second accelerates to one
  subtitle per `0.25` seconds (`x2`); releasing resets the acceleration.

# Subtitle ripple timing and black-tail waveform resynchronization

- [ ] `ST18RIPBLK` Reproduce the attached 3840x2160 59.94fps project where a
  subtitle time-tag edit with `Move All Following Subtitles` extends the
  timeline beyond the original media end. Commit the edited subtitle and every
  following subtitle at one shared canonical frame delta, rebuild the extended
  project duration, and immediately publish matching subtitle rows, timeline
  blocks, player time, playhead frame and overlap validation. Save/reopen must
  retain that exact synchronized result with one document/Undo/save
  transaction.
- [ ] `ST18BOUND0` When moving all following subtitles, translate every later
  subtitle by the same canonical frame delta while preserving each original
  start/end boundary, duration and inter-subtitle gap. Do not independently
  clamp or round later boundaries into overlaps; reject or resolve the edited
  anchor at the canonical-frame layer before publishing a result with crossed
  or overlapping subtitle boundaries.
- [ ] `ST18RIPBLK` Treat the generated black video tail as silent media. The
  waveform must end at the last real source-audio frame and remain empty across
  every appended black frame; it must not stretch, repeat or extrapolate source
  peaks to the extended duration. `ST18BOUND0` requires every displayed
  waveform sample in the generated black tail to be an explicit zero. Rebuild
  the ruler, waveform coverage,
  playhead limits and subtitle projection against the new total frame count,
  then validate the exact screenshot scenario on physical iPad after a future
  explicit execution approval.
