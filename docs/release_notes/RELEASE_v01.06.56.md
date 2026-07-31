# Taption 01.06.56 (688)

- Release app version: `01.06.56`
- Document version: `01.06.56-ios`
- App build number: `688`

This candidate tightens the editor layout and restores direct, compact controls
for portrait subtitle editing and subtitle splitting.

## Editor layout and marker presentation

- The subtitle list and Home recent-project frame start on the same content
  line as the video player.
- The waveform no longer draws a horizontal center baseline in its detailed,
  fallback or GPU renderers.
- Marker metadata appears once in one compact popup beside the owning subtitle
  row.

## Portrait editing and keyboard exit

- Portrait special controls retain the landscape card size instead of
  stretching down the trackpad column.
- The real special-control card remains visible in subtitle edit mode and above
  the software keyboard.
- A newly mounted subtitle text view receives its text and visual attributes
  before the first representable update, avoiding an empty first frame.
- Explicit software-keyboard hide commits pending text, hides the keyboard and
  returns to normal mode while preserving the current subtitle and playhead.

## Subtitle split touchpad navigation

- The split popup does not dim or intercept the touchpad outside its compact
  content.
- Touchpad drag updates the split draft playhead and all transient timeline
  surfaces on every input frame.
- The subtitle document, undo state and save state change only after the
  explicit Split confirmation.

## Required gates

- Pass version and documentation validation.
- Pass the release checkpoint and focused layout, marker, waveform, portrait
  control, keyboard and subtitle-split tests.
- Run the complete Taption unit-test target on an iPad simulator and compare
  any existing failures against `origin/main` under the same isolated settings.
- Pass a serialized generic iOS Release build.
- Commit and push the complete `01.06.56 (688)` candidate before installation.
- Install and read back `01.06.56 (688)` on the connected iPad.
- Keep install/readback separate from direct physical observation of the
  changed interactions.

## Evidence status

- Version and documentation validation passed.
- The focused simulator suites passed 200/200 with zero failures.
- The complete parallel target ran 5,222 tests. Its 25 failures were rerun as
  14 isolated suites; the candidate and `origin/main` produced the identical
  18 failed / 31-issue set, while the candidate added one passing test. The
  candidate therefore introduced zero new isolated failures.
- The serialized generic iOS Release build passed, and its app bundle read back
  `01.06.56 (688)`.
- Candidate source commit `0fd776712` was pushed to `origin/main` before
  installation.
- The connected iPad installed and launched `com.taption.app`; device app
  inventory read back version `01.06.56` and bundle version `688`.
- Physical touch and visual behavior remain unproved until the owner directly
  checks the installed candidate with representative project media and
  subtitles.
