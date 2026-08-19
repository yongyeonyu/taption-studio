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
  cut, hard-cut-only split, new-boundary dissolve creation, equal-delta subtitle
  ripple, duration-only single-segment edits, black-tail silence, same-gesture
  move reversal, Special-button hold movement, post-move playhead/highlight
  alignment, move-then-dissolve-then-`I`, chapter popup geometry, centered time
  popup, fullscreen seek and original-source fullscreen. Read the current app
  container afterward and verify projected/canonical cut frames, transition
  input source/topology revision, subtitle timing commit, retained-presentation
  revision and drag-direction events separately from build/install evidence.

# Encoded-video physical-device performance gate

- [ ] `ENC7H3M9Q2`, `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` After the current
  parallel source work is frozen into one clean candidate, export the same
  representative 4K fixture as H.264 and HEVC on iPad, then export a selected
  full-canvas HEVC-alpha subtitle track. Confirm SDR remains BT.709 rather than
  being promoted by the literal `SDR`, real HLG/PQ remains HDR, the contributing
  clip quality envelope is retained, eligible unchanged audio is packet
  passthrough with matching PTS/layout/sample rate, and edited audio is explicitly
  classified AAC fallback with no cut click. Confirm the effective VideoToolbox
  encoder ID and hardware flag, Metal compositor, direct compression-pool render,
  overlapping audio pump, stage timings, cancellation, duration, alpha,
  aspect/resolution, peak memory and thermal parity. Force the
  hardware-unavailable route once and confirm the localized notice is shown and
  no encode or output file starts. Compare elapsed time against the build 143
  baseline of `551,936 ms`; build `151` still has only the smaller 640x360 proof.

# Subtitle translation and black-tail physical gate

- [ ] `ST18RIPBLK`, `ST18BOUND0` On the next clean physical-iPad candidate,
  reproduce the attached 3840x2160 59.94fps project. Confirm equal canonical
  start/end deltas shift the selected and every following subtitle without
  changing durations or gaps, a duration change affects only the selected row,
  and a backward anchor crossing the previous row is rejected. Verify subtitle
  rows, blocks, player/playhead, overlap validation and total frames publish in
  the same callback; save/reopen and one Undo retain the exact result. Every
  waveform sample after the real source-audio end must remain explicit zero in
  the generated black tail at every zoom level.

# Build 154 editor interaction physical gate

- [ ] `CR8M4Q2K7N`, `MV19K2Q7R4` Source and simulator work is complete. On the
  physical iPad, keep clip-move mode active and verify `middle -> last` and
  `last -> middle -> last`; then confirm/cancel and inspect clip order, caption
  remap, waveform, Undo/save, container logs and sustained trackpad smoothness
  against the 4.167 ms frame budget. Include a long density-LOD drag on the
  largest representative subtitle document and record frame time, peak memory
  and thermal state so simulator-only array/texture allocation evidence is not
  promoted to a physical-device guarantee.
- [ ] `CA9R2M7K4Q` With real media, drag both visible clip boundary arrows and
  verify frame-exact live trim plus one release commit. Confirm the square
  transition handle remains a separate dissolve-properties action and that
  video, waveform and captions stay synchronized.
- [ ] `SE8M3Q7K2R` Open the subtitle-style footer export popup and verify exactly
  SRT, transparent subtitle-only MOV and subtitle-plus-video outputs. Confirm
  outside-tap dismissal, current-style save/apply before export, localized copy,
  progress/cancel/error behavior and the three resulting files.
- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M` Verify long-press and `<<` / `>>`
  chord enter the same subtitle reorder session; first/last ordered slots are
  reachable; special buttons use dark blue and the subtitle editor uses its
  themed move background; every button step is visible in the editor; release,
  one trackpad tap, and a repeated chord each commit once and exit; the tap does
  not seek; the final playhead/highlight is the moved subtitle start; and
  `move -> dissolve -> I` preserves the exact rebased subtitle timing. Correlate
  preview, terminal, document and retained-presentation revisions in the device
  log.
