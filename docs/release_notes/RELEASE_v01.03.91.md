# Taption 01.03.91 (423)

- Release app version: `01.03.91`
- Document version: `01.03.91-ios`
- App build number: `423`
- Bundle identifier: `com.taption.app`

## Scope

P0 project-open waveform lifecycle and source-space reuse (candidate; not merged to `main`). Grounded in the owner iPad log `ios/Reports/Automation/owner-current-file-open-delay-20260722/20260722-012913-ipad-current-file-open-delay-latest.jsonl`, where opening `taption-heydealer-first180s_1.fcpxml` reached `ready_to_play` at ~21.7 s and `waveform_loaded` at ~51.6 s with `cache_hit=false`, and a prior project's waveform extraction was orphaned (no terminal event) when the next project opened ~15.7 s later.

- Project-switch generation (`projectSwitchGeneration`, bumped once per `beginMediaLoadSession`) added as an explicit stale-guard so a previous project's late composition/player completion publishes nothing — even when the new project has not yet scheduled its own composition rebuild.
- Terminal diagnostics for superseded work: `nle_multisource_composition_superseded` on the previously-silent composition-task cancel, and `waveform_load_superseded` on the previously-silent waveform/combined-load supersede early-returns (proves a stale publish was suppressed).
- `is_player_ready` now reflects `currentItem.status == .readyToPlay` (not player existence) at every NLE composition/probe and photo-restore log site.
- New pure `NLECompositionWaveformSynthesizer` maps already-resident source peaks into timeline composition peaks with an exact source→timeline frame mapping over cut / gap / trim / reorder; a missing or different source aborts synthesis so wrong peaks never reach the display. Wired into the composition waveform reload behind `AISS_NLE_WAVEFORM_SOURCE_REUSE` (default off) for the single-media-instance case, falling back to the full composition decode otherwise.
- The 01.03.89 (421) `AISS_WAVEFORM_PARALLEL_DECODE` flag and its serial fallback are untouched.

## Verification

- `git diff --check`, `Scripts/validate_version.sh` PASS.
- Focused simulator unit tests (`NLECompositionWaveformSynthesizerTests`, `WaveformSourceReuseDedupTests`, `NLEPlayerReadinessTruthTests`, `versionMatchesCurrentReleaseCheckpoint`) — selectors and execution counts reported in the Dex handoff.
- Device open-delay improvement is UNVERIFIED; the source-reuse decode-avoidance path is default-off pending owner/Dex device measurement.
