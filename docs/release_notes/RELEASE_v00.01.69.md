# Taption 00.01.69 (170)

- Release app version: `00.01.69`
- Document version: `00.01.69-ios`
- App build number: `170`
- Engine source contract: `TaptionCoreEngine 01.22.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `25` repository-owned packages and linked libraries

## Changes

- Completes and dismisses the final continued-analysis Live Activity directly
  when its last owner finishes, while preserving immediate progress when Cut
  Analysis follows Auto Caption.
- Stores the complete custom palette in app-owned `custom_theme.json`, migrates
  valid legacy values, restores Obsidian Gold on reset or malformed data, and
  keeps editable HEX text readable on light and dark surfaces. Adds Electric
  Lime, Neon Pulse, Hanji Warmth, Forest Canopy, Moonlit Sea and Desert Sun.
- Promotes Clip Reorder to transient Clip Edit: short taps retain selection and
  seek exactly, reorder starts only after a 0.5-second hold, the filmstrip gains
  a routed lower pan lane and three-row scrolling subtitle previews, and the
  contextual trash action stages frame-exact deletion. Boundary subtitles are
  shown on both clips, split at deleted clip edges, rippled exactly and committed
  with reorder as one Undo transaction; Reset and Cancel remain lossless.
- Replaces Help's open-source summaries with per-component tabs and selectable
  complete notice text, and replaces Privacy Policy cards with one selectable
  behavior-accurate document. Audits all 11 Help topics and adds theme-aware
  vector illustrations plus standard Action — Method names to all ten Touch
  Widget instructions.
- Moves the remaining UI-free subtitle interaction and Pencil/F2 decisions into
  `TaptionCoreEngine`, and moves canonical subtitle-preview geometry into
  `TaptionSubtitlePolicy` without changing frame, FPS or rendered-size truth.
- Adds source package `TaptionVideoOutputKit` for the shared transparent-caption
  and burned-caption output policies and required-hardware VideoToolbox runtime;
  app adapters retain UI, project, destination and delivery ownership.

## Evidence status

- Source-package tests pass: `TaptionCoreEngine 200 / 200`,
  `TaptionSubtitlePolicy 31 / 31`, `TaptionThemeKit 25 / 25`, and
  `TaptionVideoOutputKit 4 / 4`.
- Localization generation/check, dependency-catalog validation, JSON parsing,
  package-boundary assertions, `git diff --check`, the local support/privacy
  artifact audit, and the open-source notice reachability audit pass.
- Source-freeze app tests pass `416 / 416`. Simulator runtime confirms all ten
  Touch Widget instructions, all six new themes, live Custom Theme HEX contrast,
  complete per-component Open Source notice text, the single Privacy document,
  and Clip Edit entry with dual boundary-subtitle display; no crash or fatal app
  event was observed in the captured sessions.
- Serialized generic iOS build, archive/export/readback, signing, upload and App
  Store Connect processing evidence are recorded outside this source note after
  the candidate is cut; no pre-cut result is promoted into those gates.
- Physical iPad/iPhone install, installed version/build/SHA readback, direct
  touch proof and the owner-canceled XCUITest remain outside this batch.
- Cut Analysis v1.3 remains corpus-gated. The ignored corpus contains `60`
  unique samples, but labels, adjudication and the seal/tag are incomplete;
  the shipping Cut runtime remains `1.2.0`.
- The separately tracked software-codec public-release approval and physical
  proof gate remains open; this source cut is for internal TestFlight processing
  and does not promote that public-release gate to PASS.
