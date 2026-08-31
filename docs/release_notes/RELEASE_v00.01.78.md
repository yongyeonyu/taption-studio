# Taption 00.01.78 (180)

- Release app version: `00.01.78`
- Document version: `00.01.78-ios`
- App build number: `180`
- Engine source contract: `TaptionCoreEngine 01.23.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Uses the attached five-color palette as the JSON-backed custom-theme default
  while retaining all 108 required color slots. A saved custom palette remains
  authoritative; an unsaved custom theme starts from the bundled default.
- Converts direct text entry on a subtitle gap into one fresh-ID subtitle in a
  single canonical commit and Undo transaction. The host rejects duplicate-ID
  packets without replacing the last valid presentation.
- Separates NLE seek-preview cache-cap, filesystem, reader/writer,
  cancellation, stale-generation and input diagnostics while retaining the
  existing 512 MiB entry and 2 GiB aggregate cache policy.
- Keeps the edit-mode subtitle overlay on the live playback or timeline-search
  cue synchronously, including gaps, so fast playback and scrubbing cannot
  retain and stack an older subtitle preview.

## Evidence status

- The custom-theme package suite is `25 / 25` PASS. The bundled JSON default
  contains 108 slots and the requested `#2656FF`, `#7B3DFF`, `#FF4D9E`,
  `#00D4FF` and `#0E1118` colors.
- The gap conversion, duplicate-packet rejection, NLE diagnostics, live overlay
  and custom-theme focused Simulator set is `19 / 19` PASS.
- Exact candidate SHA `a75799ac480ec248a2e17e2ddcb5016cf164fd9f` passed version
  validation, a clean arm64 Release Simulator build and Distribution-signed
  archive/export. The IPA SHA-256 is
  `d768259dbc468538df0f12d664ad7147efcccbc32e6f292907aca7ccb6429c54`.
- The wired iPad installed and read back `com.taption.studio` `00.01.78 (180)`
  from the exact candidate and launched successfully. Actual owner touch,
  fast-playback rendering, 240 Hz measurements and remaining physical matrices
  are separate open gates in `test.md`.
- TestFlight delivery/build `15e6e9ae-8f3d-4781-8d4d-9a2cebb0e1f0` is
  `VALID`, `INTERNAL_ONLY` and not expired. API readback confirms the exact
  build in the `Internal` group and one tester. Browser UI list/detail/tester
  readback remains open because no available browser had an authenticated Apple
  session.
- Cut Analysis v1.3 remains unsealed and is not adopted by this candidate.
  Runtime, app integration and release metadata remain on
  `TaptionCutAnalysisRuntime 1.2.0`.
