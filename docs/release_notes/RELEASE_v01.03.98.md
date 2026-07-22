# Taption 01.03.98 (430)

- Release app version: `01.03.98`
- Document version: `01.03.98-ios`
- App build number: `430`
- Bundle identifier: `com.taption.app`

## Scope

- rev430 atomics A–F. A single integration checkpoint for zero-re-extraction
  project reopen plus the clip-trim arrow gesture ownership fix, landed on top of
  the `01.03.97 (429)` behavior-first playhead restoration. Each atomic is an
  additive, fail-closed step: the reopen fast paths are only taken when the
  persisted identity/alignment is exact, and every path falls back to the existing
  extraction/composition route when trust cannot be established.

## Changes

- **A — pure-split direct-source route.** A strict single-source identity
  classifier routes a pure split (one source, no re-timing) to a zero-composition
  direct-source path, avoiding an unnecessary AVComposition rebuild when the
  timeline is provably a single-source cut.
- **B — existing pure-split project-open fast path.** Reopening an already
  pure-split project reuses the direct-source route so the open does not
  reconstruct a composition it does not need.
- **C — persisted source-instance / media lineage.** The project sidecar persists
  `sourceInstanceID` + `mediaFrameCount`, and reconstruction is alignment-gated:
  exact, deterministic shared-token restore is trusted only when the persisted
  lineage aligns; re-ordered, trimmed, re-added or multi-source timelines keep the
  full composition route. This closes the atomic-B fresh-UUID gap on real FCPXML
  reopen.
- **D — project-bundled canonical waveform peaks.** The canonical waveform peaks
  are stored in the project bundle so reopen performs zero waveform re-extraction.
  Root cause addressed: a 30-minute source (~172,800 peaks) silently dropped
  against the 96k disk-cache cap and re-extracted on every open; the restore now
  rehydrates the presentation directly (bypassing the 96k cap), reuses the codec,
  and uses a fail-closed manifest.
- **E / E2 — timeline subtitle/clip frame sidecars + eager index prewarm.**
  Aligned half-open frame ranges plus UUID/id dictionaries (no per-frame entries)
  let subtitle and clip state hydrate on reopen without a full rebuild. Because SRT
  does not persist subtitle UUIDs, a canonical FCPXML/SRT SHA256 match is the strong
  identity and hydration pairs by frame-range/order. E2 makes the open truly
  pre-parse (sidecar hydration before parse) and prewarms the full index eagerly.
  `buildTimelineCache` is unchanged (additive), generation counters stay monotonic,
  and the manifest is written last for fail-closed recovery.
- **F — clip-trim arrows own the one-finger drag.** The clip-trim arrow handles
  take ownership of a single-finger drag with synchronous availability so the trim
  gesture is not lost to a competing scrub/pan recognizer.

## Verification

- `Scripts/validate_version.sh`: PASS (`01.03.98`), with source/pbxproj/test
  checkpoint consistency verified statically (AppVersion, 8× MARKETING_VERSION, 8×
  CURRENT_PROJECT_VERSION, `versionMatchesCurrentReleaseCheckpoint` literals, and
  `git diff --check`).
- The atomics A–F carry their own focused simulator tests from prior handoffs;
  the focused `versionMatchesCurrentReleaseCheckpoint` run, generic iOS build and
  device install/readback remain Dex-owned confirmation points on this integration.
- Physical gates remain OPEN: no device install, TestFlight, or physical PASS
  claim in this build. Real-device reopen timing proof for the zero-re-extraction
  paths stays owner/Dex-owned.
