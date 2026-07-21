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

## 423 revision (Dex FAIL follow-up, same build)

Revised in place on `kpd/project-open-waveform-reuse` (no `main` merge, no version bump; build 423 stays uninstalled) to close the Dex review points:

- **In-flight source reuse (C2):** `WaveformAsyncLoader.residentOrInFlightSourcePeaks(forCacheKey:)` now *joins* an already-running source extraction instead of only reading resident peaks, so opening a project while the raw source waveform is still extracting reuses that decode rather than starting a second (composition) decode. Concurrent same-source loads share one extraction; a joined result carries `source_awaited_in_flight`.
- **Rational source→timeline mapping (C3):** synthesis maps each timeline fraction to the source range by the *ratio* of the clip's timeline and source spans, not a raw 1:1 frame offset, so a differing source fps or a speed/duration-scaled clip maps exactly. Full-span endpoints clamp back into the last frame → endpoint gap 0.
- **Overlap fallback (C4):** overlapping video spans (which need a real two-source mix) reject synthesis and fall back to the composition decode.
- **Off-main, O(points + clips) synthesis (C5):** synthesis runs off the main actor via `Task.detached` and uses a single monotonic clip cursor; a `complexitySteps` counter is bounded to `points + clips` even at 30-minute / 300-clip scale.
- **Exactly-one terminal cancel (C1) + generation-safe stale cleanup (C6):** `cancelInFlightNLEMultisourceComposition` cancels the composition task, pending playback and readiness observation with a single `nle_multisource_composition_superseded` diagnostic; it runs on `beginMediaLoadSession` (project switch) and the rebuild supersede path. Stale completions now clear pending-playback refs too.
- **Truthful ready milestone (C7):** the 1-second readiness poll is replaced by a bounded (45 s) `currentItem.status` KVO/async observation, so a ~21.7 s ready is recorded as a terminal `ready` (not a premature `timeout`); a pure `resolveNLEPlayerReadiness` reducer is unit-tested against a simulated 21.7 s observation.
- **Rollback gate (C8):** a one-shot `nle_multisource_waveform_source_reuse_flag` log records `AISS_NLE_WAVEFORM_SOURCE_REUSE` ON/OFF explicitly; default stays OFF (safe installed-app behavior) and the 421 `AISS_WAVEFORM_PARALLEL_DECODE` flag + serial fallback remain untouched.
- Focused unit tests: `NLECompositionWaveformSynthesizerTests` 13, `WaveformSourceReuseDedupTests` 4, `NLEPlayerReadinessTruthTests` 7, `versionMatchesCurrentReleaseCheckpoint` 1 — 25 executed / 25 PASS. Device A/B and installed-app performance remain UNVERIFIED (Dex).
