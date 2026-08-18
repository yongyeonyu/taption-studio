# Main release and TestFlight handoff

- [ ] `TF18MAINC1` After explicit `ㄱㄱ` approval, reconcile the complete current
  batch, cut the next app version/build and active release note, run the required
  package/app/localization/documentation/version and Release validation, inspect
  every staged path, commit directly to `main`, push and verify matching local and
  remote SHAs plus a clean worktree, then archive/export/upload the exact candidate
  to TestFlight and report upload acceptance and App Store Connect processing as
  separate gates. Preserve the existing physical-device gates below.

# Encoded-video optimization physical gate

- [ ] `GH18ENCOPT` The current GitHub revision/license audit and the narrow
  first-party VideoToolbox change are recorded under
  `.agents/skills/taption-validate-change/references/`. After an approved iPad
  install, run repeated same-fixture H.264, HEVC, HDR/10-bit and alpha exports;
  accept the optimization only if total or named-stage time improves without
  higher peak memory, thermal regression or pixel/color/alpha mismatch.

# Auto Caption power physical gate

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

- [ ] `LOG6P4N8Q2` After an explicitly approved version/build bump and iPad
  install, reproduce dissolve-aware clip cut, hard-cut-only split, new-boundary
  dissolve creation, subtitle-time Apply/no-op, same-gesture move reversal,
  chapter popup geometry, centered time popup, and original-source fullscreen.
  Read the current app container afterward and verify projected/canonical cut
  frames, transition input source/topology revision, subtitle timing commit, and
  drag-direction events separately from build/install evidence.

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
  551,936ms for a 3840x2160 HEVC source/output.
