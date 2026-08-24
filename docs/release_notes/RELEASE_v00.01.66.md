# Taption 00.01.66 (167)

- Release app version: `00.01.66`
- Document version: `00.01.66-ios`
- App build number: `167`
- Engine source contract: `TaptionCoreEngine 01.21.00`
- Frozen full-engine binary artifact: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.2.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Help dependency catalog: `24` repository-owned packages and linked libraries

## Changes

- Recovers missing local source companions for reopened AV1-origin projects
  without changing the established AV1 decode route.
- Makes Clip Reorder thumbnail and subtitle-column swipes scroll from selected
  or unselected clips, decodes visible-first thumbnails at actual rendered size,
  shows each clip's first subtitle and exposes the red lifted-state border.
- Adds the Top/Bottom main-playback setting with a non-persisted Top override in
  Clip Reorder, and aligns transition, Auto Caption, Settings and subtitle-style
  popup presentation with the shared UI language.
- Adds project-session Undo/Redo controls and history badge, importable custom
  fonts with live face previews, prefix spacing and Save footer behavior.
- Adds a fully custom accent theme backed by TaptionThemeKit and keeps Obsidian
  Gold as the factory-reset theme.
- Removes low-zoom subtitle whitening while retaining overlap-line visibility.
- Adds complete in-app third-party notice tabs, reviewed privacy content and a
  consent-gated, forced-sanitization support-mail attachment flow.
- Separates transient subtitle-presentation identity from canonical document
  revision so Voice/timing previews cannot reject newer committed edits.

## Evidence status

- Localization, documentation, dependency-catalog and support-page script tests
  pass. TaptionThemeKit passed `24 / 24`, TaptionCoreEngine passed `179 / 179`,
  the latest focused simulator runs passed `165 / 165` and `35 / 35`, and the
  serialized generic iOS `build-for-testing` passed before this version-only cut.
- This owner-authorized cut is an internal physical-device candidate. The exact
  committed source SHA, signed build, iPad installation, installed readback,
  launch, runtime log and device test verdict are recorded separately in its
  handoff cycle.
- PV-007 requires real iPad and iPhone scrolling, lift, thumbnail, subtitle,
  Reset/Confirm and playback-position proof; iPad automation does not prove the
  remaining iPhone compact-width surface or owner-finger feel.
- Public distribution remains blocked: the privacy controller/address/
  jurisdiction fields are not owner-confirmed, so public support-page generation
  fails closed. The unavailable red-box screenshot also leaves `MW9K4M2Q7V`
  outside this candidate's implemented scope.
- No archive, TestFlight upload or App Store Connect write is authorized by this
  device-test cut. Upload acceptance, processing, tester visibility and physical
  installation remain separate facts.
