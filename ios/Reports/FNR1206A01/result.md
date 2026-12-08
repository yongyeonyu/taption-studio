# FNR1206A01: WhisperX stages against the current on-device route (interim)

Bridge directive `pickle-bridge/inbox/20261206-1208-finalier-ondevice-whisperx.md`
(owner 2026-12-06). This is the interim result for §4-1 only: confirm the §3
comparison table against current source, no code change. §4-2 (device
measurement) is not started: the owner must be told before a device is used.
The directive stays in `inbox/`.

Source read on `5d328614c` (origin/main, 2026-12-08). Nothing was built or
run in this session; no model was downloaded.

## Cause

The directive's §2 and §3 were written from a read of `main` by 비야 and ask
for confirmation from source, with wrong cells corrected.

## §2 repository facts: confirmed

| Claim | Result | Source |
|---|---|---|
| Default STT route is WhisperKit | Confirmed | `Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift` |
| WhisperKit pin Argmax OSS 1.0.0, rev `25c62997…` | Confirmed | `Packages/TaptionSpeechRuntimeKit/Package.swift` (`exact: "1.0.0"`), `Package.resolved` |
| Two speaker engines, both `isRuntimeBound: true` | Confirmed; the fallback when the stored choice is unusable is the built-in engine | `SpeakerDiarizationEngineCatalog.swift` |
| FluidAudio artifact: 21 files, 21,599,417 bytes, digest `587cc818…62fd`, HF rev `1ed7a662…` | Confirmed (21 manifest entries) | `SpeakerDiarizationEngineArtifactManifest.swift`, catalog |
| FluidAudio code pin rev `19600a48…` | Confirmed | `Package.resolved` |
| Speaker label is a subtitle-segment attribute; timing, text, ids unchanged | Confirmed | `SpeakerDiarizationSubtitleAssembler.swift` |
| Built-in engine gates 0.18 / 0.03 / 0.12 | Confirmed | `Packages/TaptionCoreEngine/.../SpeakerDiarizationSeparationPolicy.swift` |

One addition to §2: the default menu model in the device log below is
`openai_whisper-large-v3-v20240930_626MB` (`large_multilingual`); the turbo
632MB model is the STT2 slot, as §2 says.

## §3 comparison table: confirmed, with three corrections

| WhisperX stage | FINALiER now | Verdict |
|---|---|---|
| ① VAD cut and batch | WebRTC-family VAD (vendored `libfvad` in `Packages/TaptionVADRuntime`), Whisper run per VAD window | Confirmed |
| ② Batched Whisper | WhisperKit progressive windows, batched (`plan.windows`, `batchWindowCount`) | Confirmed |
| ③ Forced alignment for word timestamps | WhisperKit attention-head alignment, then `SubtitleTimingRefinementPipeline` | Confirmed; **correction 1 and 2** |
| ④ pyannote diarization | FluidAudio CoreML pyannote community-1, or the built-in engine | Confirmed; device quality proof open (`BUG-002`) |
| ⑤ Speaker label on words/segments | Segment attribute plus per-line assignment in a two-speaker caption | Confirmed; **correction 3** |

**Correction 1: whether word timestamps are on does not depend on the
language.** `wordTimestampsEnabled(policy:decoderSupportsWordTimestamps:)` is
`policy.requestsWordTimestamps && decoderSupportsWordTimestamps`.
- The policy side is `SubtitleTimingPolicy.shippingDefault`
  (`requestsWordTimestamps: true`); every production caller passes
  `usesWordVADRefinement: true`. Only the environment key
  `AISS_SUBTITLE_TIMING_POLICY` set to an off value disables it.
- The decoder side is WhisperKit's `textDecoder.supportsWordTimestamps`
  (`SpeechRuntimeDecoder.supportsWordTimestamps`): true when the installed
  CoreML decoder publishes `alignment_heads_weights`. It is a property of the
  model files, not of Korean.
- Dated device evidence, not from this session: the owner's iPad Pro log of
  2026-11-29 (FINALiER 00.03.72 (378) Debug,
  `ios/Reports/PLYSTT1129/20261129-224902-ipad-latest.jsonl`, 12
  `subtitle_timing_policy_probe` events) records, for `language_tag ko-KR`,
  `alignment_heads_available true`, `word_timestamps_enabled true`,
  `word_timestamps_supported true`, strategy `whisper_attention_dtw`, for both
  the 626MB default model and the 632MB turbo model; for example
  `word_boundary_count 18`, `word_boundary_snap_count 7`. So on that build
  Korean word timestamps were active on a device.
- Not confirmed: the same on the current candidate (00.03.80 (388)) and on a
  second Korean clip. No simulator check was possible: the simulator has no
  installed Whisper model and downloading one is not allowed in this analysis.

**Correction 2: what word timestamps do to the final caption timing is
narrow.** They are snap targets, not a re-timing:
- Word timings below probability 0.35 are dropped
  (`SubtitleWordBoundaryTable`).
- A cue edge snaps to a word boundary only within 0.25 s, to a VAD speech edge
  within 0.20 s (only for edges no word boundary claimed), and no edge moves
  more than 0.35 s in total. Then overlap, minimum and maximum duration are
  repaired, and every edge is quantized to the source frame grid last
  (`SubtitleTimingRefinementPipeline.refined`, order documented in the file).
- Text, cue identity, order and speaker are never changed there.
- Separately, acoustically aligned word units are stored in the reopen-safe
  `SpeechTimelineAnalysis` as canonical frame ranges under their cue, and Clip
  Edit uses them to decide where caption text splits when a clip is cut
  (`NLESubtitleTrimSync.wordTimingsBySubtitleID`). So word-level data exists
  after recognition; it is not shown or edited as words.
- The word-boundary error in seconds against a reference transcript has no
  number in the repository. That is §4-2.

**Correction 3: time base.** "Same axis" is true for seconds, not for frames:
- Whisper word timings, VAD speech ranges and speaker spans are all seconds
  (`TimeInterval`). Captions are seconds quantized to the source frame grid.
- Speaker spans come from 16 kHz mono audio read from the resolved asset
  (`SpeakerDiarizationAudioExtractor`, `resolvedSpeakerDiarizationAsset`): the
  player's composed asset when the loaded media asks for it, otherwise the
  selected source video. A caption gets the speaker whose spans overlap its
  start…end in seconds (`OnDeviceSpeakerDiarizer.speakerLabel`); speaker spans
  are never quantized to frames and never move a caption edge.
- Not confirmed by a run: that the diarization audio and the caption times
  share one zero point on an edited multi-clip timeline. Source says the
  composed asset is used when `prefersPlayerAssetWaveformReload` is set;
  whether every edited project sets it was not traced end to end.
- Word-level speaker attribution does not exist (as §3 says). The stored word
  units would make it possible without a new model; whether it is wanted is
  the owner's choice in §4-3.

## Evidence

- Source lines named above, read on `5d328614c`.
- Device log of 2026-11-29 named above (read only; from an earlier request).
- Tests that cover this code exist (`SubtitleTimingPolicyTests`,
  `AudioSpeechRegionExtractorTests`); they were not run in this session.

## Not confirmed (stated plainly)

1. Korean word timestamps on the current candidate build and on a second clip.
2. Word and caption boundary error in seconds (no reference transcript run).
3. One zero point for diarization audio and captions on an edited timeline.
4. Everything in §4-2: speaker mislabel rate, peak RSS, RTF, thermal state,
   cancellation, offline run, first-download time, requested/effective engine
   in the log.

## What §4-2 needs (preparation only; nothing was done)

- Device: one supported iPad, wired. The earlier logs are from the owner's
  iPad Pro 12.9 (6th generation). Devices are shared and hold the owner's
  data, so the run needs the owner's word first, uses the `Taption Tests`
  host, and never uninstalls, erases or reboots.
- Media, staged in a request-owned folder on the device:
  - one clip of two people with similar voices, Korean, 3 to 5 minutes, with
    turns and some overlap (`BUG-002` asks for exactly this);
  - a hand-labelled sidecar for it: who speaks on each caption line, and the
    turn-change times;
  - one Korean clip of 1 to 2 minutes with a reference transcript whose
    caption start and end times were set by hand (for the boundary MAE).
  The owner supplies or approves the media; labelling the sidecar is hand
  work (about 30 to 60 minutes for 5 minutes of dialogue).
- Run: both engines on the same clip on one build; the FluidAudio artifact
  (21.6 MB) downloads once through the existing download UI.
- Time: build and install about 30 minutes; each engine run a few minutes;
  resource capture (RSS, thermal, cancel, offline) about 1 hour; scoring and
  the report about 1 hour. About half a day once media and labels exist.

## Remaining gates

- Owner's word for the device run, and the media and labels above.
- §4-3 owner choice after numbers exist; no candidate is proposed before.
- The directive stays `pending` in `inbox/` with an interim reply.
