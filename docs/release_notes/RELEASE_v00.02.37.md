# Taption 00.02.37 (241)

- Release app version: `00.02.37`
- Document version: `00.02.37-ios`
- App build number: `241`
- Requests: `ALL922P002`, `NSF922V001`, `VAD922U240`, `VAD922P240`,
  `HLP917S003`, `PAD927A007`

## Changes

- Run voice filtering only when `VAD Start` or `Start All` begins while keeping the apply control as stored intent.
- Use the lower WebRTC noise-reduction level as the single APM setting, with Off plus five measured levels, and expose four measured Clear Voice levels.
- Apply phase-preserving WebRTC post-processing and Clear Voice smoothing selected from controlled Korean and English noise measurements.
- Keep Photos and Files source media unchanged, store filtered audio as a derivative, and keep canonical export audio bound to the original media.
- Stream long filter intermediates through disk-backed PCM storage to bound memory use.
- Preserve playback while combined Auto Caption and cut analysis runs, and reduce synchronous timeline input work under the 240 Hz budget.
- Ship 28 English and 28 Korean blue-theme Help tutorial sequences with twelve validated frames per step.
- Localize the playhead's no-subtitle state and update the current Help and Photos UI automation paths.
- Stop tracking the generated TaptionFileSupportKit `.build` cache and document the validated Xcode 27 compatibility lane.

## Evidence status

- Focused simulator validation passed 298 tests with zero failures; the independent media golden test matched all nine app outputs to ffmpeg PCM hashes.
- The controlled matrix produced 406 selected filter outputs and 42 Photos-route outputs. Default phase-preserving WebRTC and combined sustained-noise cases passed the numeric gate for all 24 inputs; Clear Voice passed 8/8 sustained-noise cases.
- Files and Photos menu automation each completed all 12 noisy inputs, split evenly between `VAD Start` and `Start All`. The 20-second media runtime completed all 27 route/stage/level combinations under normal memory pressure.
- Help validation produced 28/28 English and 28/28 Korean clips and 672 shipping frames; localization generation, parity checks and three current Help UI tests passed.
- Xcode 27 Debug and Release archive, distribution IPA export and upload succeeded from `main@dd83191b81b6`. The iPad developer install read back `00.02.37 (241)` and launched. The IPA SHA-256 is `f3fb2c154732d995e7363bdf6aa49d3d07d7da84e550ef185c8e151c62404467`.
- App Store Connect processed build 241 as `VALID`/`INTERNAL_ONLY`; it is visible in the Internal group with one tester. The iPad TestFlight screen shows build 241 with an Install button. TestFlight-origin installation and launch await the on-device tap and readback.
- Equal-volume listening for speech-ending loss, muffling and metallic artifacts remains a human observation and is not inferred from objective scores.

- iPad 120 Hz normal-playback probe: 30 fps observer, 0 reported video drops and 64.2% CPU p95 on the correctly scoped current session. The 16.7 ms display-frame claim is not derived from AVPlayer observer intervals.
- A 1,250-second synthetic Photos-route combined filter and two WebM/Opus resume runs completed on the iPad. The original user Photos asset and equal-volume listening remain separate open observations.
