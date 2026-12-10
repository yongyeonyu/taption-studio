# VAD, silence and word-boundary candidate matrix

This reference records the 2026-08-10 investigation boundary for Taption's
offline, closed-source App Store product. It is a research and gate document,
not release proof. Current-session measurements belong under `ios/Reports/`.

## Non-negotiable contract

- User media and subtitle text remain on device. No benchmark or runtime path
  may upload them.
- Source FPS and canonical-frame conversion remain the timing truth. A detector
  returns time ranges; the existing mapper performs the one canonical
  conversion.
- Recognition order remains VAD -> Whisper using the VAD windows -> selective
  STT2 when enabled -> one language-packaging pass -> word/speech-edge
  refinement -> learned readability timing -> verified local boundary model or
  exact 50:50 integer-frame midpoint -> one exact-cut finalizer -> publish. No
  strategy may rewrite subtitle text or run another timing pass after publish.
- Each persisted VAD, silence or word-boundary result must identify engine,
  engine version, model/artifact identifier, model/artifact version, SHA-256 (or
  an explicit `unavailable_system_managed` value), parameters and provenance.
  A system-managed engine with no exposed model hash cannot become the default
  persisted boundary authority.
- Code and model licenses are independent gates. GPL/AGPL, noncommercial model
  terms and unapproved field-of-use restrictions are excluded. LGPL and custom
  commercial terms require owner/legal approval before integration.
- A candidate is enabled only after the same-fixture gate below passes on a
  connected iPad. Simulator results are development evidence only.

## Candidate matrix

| Candidate | Code license | Model/artifact license | iPad and offline fit | Boundary fit | Decision before benchmark |
|---|---|---|---|---|---|
| Vendored libfvad / WebRTC VAD | BSD-3-Clause plus WebRTC patent notice | GMM tables are in the licensed source; no separate downloaded model | Existing 8/16/32/48 kHz C path, cancellable surrounding pipeline, fully offline | 10/20/30 ms decisions plus existing hangover/padding | **Baseline and retained strategy.** Pin exact upstream commit and vendored-tree hash. |
| WebRTC APM noise suppression | WebRTC BSD, Abseil Apache-2.0, bundled notices | Bundled RNNoise-derived assets covered by the pinned APM source notices | Existing opt-in XCFramework, fully offline | Preprocessor only; may improve noisy recall or damage low-energy onset | **Retain only when same-fixture ablation does not regress.** Never mutate source audio. |
| First-party RMS + adaptive floor + dual-threshold hysteresis | Taption first-party | None | Small fixed-memory CPU pass, offline, cancellable | Fine frame support for WebRTC decisions; not an independent speech semantic authority | **Implement as replaceable support strategy.** Existing RMS percentile floor and hangover are the baseline; add only measured ZCR/spectral-change support and onset/offset hysteresis. |
| ZCR and spectral flux/flatness support | Taption first-party; algorithms are conventional DSP | None | Small fixed-memory CPU pass, offline | Useful for unvoiced consonant onset and stationary-noise rejection, but music/transients can raise FP | **Ablate separately.** Fuse conservatively with WebRTC/RMS; reject if silence FP or timing error rises. |
| Silero VAD v6.2.1 through pinned FluidAudio 0.18.6 | FluidAudio Apache-2.0; upstream Silero code MIT | FluidInference Core ML card declares MIT; exact selected bundle still needs SHA-256 pin | Already available through Taption's pinned FluidAudio package; offline after local staging; Core ML resource proof required | Pinned FluidAudio artifact emits a unified 256 ms hop, too coarse to own frame-exact boundaries alone | **Shadow/fusion candidate only.** May supply speech-presence confidence; cannot replace libfvad unless frame error gate passes. No runtime download during analysis. |
| Direct Silero ONNX / sherpa-onnx | Silero MIT; sherpa-onnx Apache-2.0 | Silero model MIT; every alternate sherpa model must be checked separately | sherpa supports arm64 iOS and offline operation, but adds ONNX runtime and a second lifecycle | Silero can segment; exact iPad timing/resource evidence absent | **Research only.** Existing FluidAudio route is the smaller experiment surface. |
| TEN VAD | Apache-2.0 text plus additional field-of-use restrictions | Bundled/prebuilt artifact follows the same custom terms | Official table says iOS arm64, not simulator and **not iPad** | Claimed low RTF, but no Taption same-fixture evidence | **Excluded.** Custom competitive-use restriction is not approved for a paid closed app, and the supplied iOS framework excludes iPad. |
| Apple SpeechDetector (iOS 26+) | Apple system framework terms | System-managed model; version/hash not exposed | On-device system module with result ranges, sensitivity levels and cancellation through SpeechAnalyzer | Potential VAD strategy, but OS-only and model provenance cannot meet hash gate | **Diagnostic shadow candidate only.** Do not make persisted default authority without exact device quality proof and a documented hash exception. |
| Apple SpeechTranscriber / SFSpeechRecognizer on-device | Apple system framework terms | System-managed model; version/hash not exposed | Current Taption alternative STT route; locale/device availability varies | Time-indexed transcript attributes can provide word ranges; it is not the shared VAD authority | **Keep as recognition alternative, not VAD replacement.** Compare word-boundary MAE; preserve engine and OS provenance. |
| SoundAnalysis built-in classifier | Apple system framework terms | System classifier is system-managed; hash unavailable | Offline system framework | Fixed analysis windows and general sound classes are not a frame-exact speech-boundary contract | **Excluded as primary VAD.** A future first-party Core ML classifier would be a separate model/data/license project. |
| Standalone RNNoise | BSD-3-Clause source | Reviewed standalone model archive lacks a separate, attributable model license | Possible on device, but model provenance gate is open | Enhancement/VAD prior only | **Excluded until the exact model license and hash are proven.** Existing pinned APM path remains the only RNNoise-derived route. |
| WhisperKit/OpenAI Whisper attention alignment | Argmax OSS 1.0.0 MIT at revision `25c62997041c134b03ca82731ce2f6fd2cae1eb9`; vendored swift-transformers notices include Apache-2.0 | OpenAI Whisper code/weights MIT; Taption already verifies downloaded artifact manifests and directory SHA-256 | Existing Core ML on-device runtime, bounded lifecycle and cancellation path | Current word-timestamp source; selected attention heads and DTW-like token alignment | **Active baseline.** Compare word timestamps on identical decoded text; a candidate that changes subtitle text fails the timing-only gate. |
| WhisperX plus CTC alignment | BSD-2-Clause wrapper | Language-specific alignment models have independent terms; known defaults include noncommercial models | Python/PyTorch stack is not an iPad runtime | Can improve word timestamps with a known transcript | **Excluded from shipping.** Code license alone is insufficient; model terms and iPad resource/lifecycle gates fail. |
| TorchAudio Wav2Vec2/MMS CTC forced alignment | PyTorch/TorchAudio BSD-family code | Bundle/model and training-data terms are model-specific | Python/PyTorch reference path; no current Core ML/iPad lifecycle | Trellis/CTC alignment is a useful benchmark reference | **Offline research oracle only.** No shipping integration without a separately licensed compact model and iPad proof. |
| Montreal Forced Aligner / Gentle | Tool and dependency licenses are mixed and must be audited per distribution/model | Acoustic models and dictionaries are separate artifacts | Desktop Python/Conda/Kaldi workflow, not on-device iPad | Strong controlled-transcript alignment reference | **Benchmark oracle only.** Not a shipping strategy. |
| aeneas | AGPL-3.0 | Bundled dependencies/assets have separate terms | Desktop Python/C toolchain | General audio/text synchronization | **Excluded by AGPL.** |
| Picovoice Cobra | Proprietary SDK/commercial agreement; examples require AccessKey | Proprietary model/runtime | On-device iOS is possible, but key, commercial terms and exact artifact provenance are unapproved | Dedicated VAD | **Excluded pending explicit commercial/legal approval.** |
| SpeechBrain CRDNN VAD | Apache-2.0 toolkit | Pretrained checkpoint terms must be verified separately | PyTorch research stack; no current iPad package | Neural VAD | **Research only.** Larger unproven surface than the already pinned Silero route. |

Primary sources:

- [libfvad](https://github.com/dpirch/libfvad), [WebRTC software
  license](https://webrtc.github.io/webrtc-org/license/software/), and [WebRTC
  additional IP grant](https://webrtc.github.io/webrtc-org/license/additional-ip-grant/)
- [Silero VAD](https://github.com/snakers4/silero-vad), [FluidAudio
  v0.18.6](https://github.com/FluidInference/FluidAudio/tree/v0.18.6), and the
  [pinned FluidInference Core ML model
  card](https://huggingface.co/FluidInference/silero-vad-coreml/blob/23c10905c270d8407bc08c23c78a78b983fdb9e0/README.md)
- [TEN VAD source and license](https://github.com/TEN-framework/ten-vad)
- [Apple SpeechDetector](https://developer.apple.com/documentation/speech/speechdetector),
  [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber),
  [SFSpeechRecognitionRequest](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest),
  and [SoundAnalysis](https://developer.apple.com/documentation/soundanalysis)
- [RNNoise](https://github.com/xiph/rnnoise)
- [OpenAI Whisper model card](https://github.com/openai/whisper/blob/main/model-card.md),
  [Whisper alignment heads](https://github.com/openai/whisper/blob/main/whisper/model.py),
  and [Argmax OSS](https://github.com/argmaxinc/argmax-oss-swift)
- [WhisperX](https://github.com/m-bain/whisperX), [TorchAudio forced
  alignment](https://docs.pytorch.org/audio/stable/tutorials/forced_alignment_tutorial.html),
  [Montreal Forced Aligner](https://github.com/MontrealCorpusTools/Montreal-Forced-Aligner),
  and [aeneas](https://github.com/readbeyond/aeneas)
- L. R. Rabiner and M. R. Sambur, [An algorithm for determining the endpoints
  of isolated
  utterances](https://doi.org/10.1002/j.1538-7305.1975.tb02840.x) (energy and
  zero-crossing endpoint detection)
- J. Sohn, N. S. Kim and W. Sung, [A statistical model-based voice activity
  detection](https://doi.org/10.1109/97.736233) (adaptive statistical decision
  and hangover)
- J. P. Bello et al., [A tutorial on onset detection in music
  signals](https://doi.org/10.1109/TSA.2005.851998) (spectral-flux/onset
  evidence and the transient false-positive risk that keeps flux supportive)
- A. Graves et al., [Connectionist Temporal Classification: Labelling
  Unsegmented Sequence Data with Recurrent Neural
  Networks](https://www.cs.toronto.edu/~graves/icml_2006.pdf) (the monotonic
  alignment basis for the CTC oracle lane)

## Same-fixture benchmark plan

### Fixture lanes

1. **Deterministic synthetic boundary fixture:** 16 kHz mono PCM with exact
   constructed onset/offset and word concatenation points. It covers voiced
   speech-like harmonics, unvoiced/noisy attacks, breath-like noise, stationary
   noise, impulses, music-like tones, short pauses and long silence. Evaluate at
   23.976, 24, 25, 29.97, 30, 50, 59.94 and 60 source FPS through the existing
   canonical-frame mapper.
2. **Public real-speech fixture:** locally downloaded, redistributable
   Korean/English speech mixed with redistributable noise at clean, 20, 10, 5
   and 0 dB SNR. Record dataset licenses, file hashes, local paths and label
   provenance in the report; do not check large media into the repository.
3. **Taption owner fixture:** run only when an existing local fixture is
   configured. Never upload it, quote subtitle text in reports, or silently
   substitute it for a missing fixture.
4. **Word-boundary fixture:** identical audio and identical transcript text for
   Whisper attention timestamps, Apple time-indexed attributes and offline CTC
   oracle comparison. Timing-only ablation fails if decoded subtitle text,
   segment order or publish-stage frame values change.

### Required metrics

- Frame confusion counts and speech/silence precision, recall and F1.
- Silence false-positive and false-negative duration and event counts.
- Matched-segment onset MAE/median/p95/max and offset MAE/median/p95/max in
  seconds, source frames and canonical frames.
- Word-start, word-end and combined boundary MAE/median/p95/max; coverage and
  unmatched-word count.
- Wall and CPU time, VAD/word-alignment RTF, peak resident memory, model disk
  size, cancellation latency and leftover-task/cache check.
- Offline behavior with networking unavailable after required artifacts are
  staged.
- Connected-iPad device model, OS, app SHA/version/build, thermal-state
  sequence, battery delta and repeated-run throttling. Simulator measurements
  are labelled as simulator only.
- Project save/reopen equality for ranges, source/canonical frames, text,
  engine/model provenance and cache key.

### Promotion gates

- Compare every candidate and fusion ablation against the current libfvad +
  adaptive-RMS baseline on the exact same files and labels.
- No regression in subtitle text, frame ordering, long-silence preservation,
  exact-cut protection, the single final-boundary/publish order, or project
  round trip.
- VAD F1 must improve, while both precision and recall remain no worse than
  baseline beyond 0.5 percentage point. Silence FP and FN duration may not
  increase.
- Onset and offset p95 source-frame error may not regress; a replacement default
  must improve at least one without worsening the other. Boundary max error
  must remain within the existing 120 ms timing ceiling.
- Word-boundary MAE and p95 may not regress, coverage may not fall and subtitle
  text must be byte-identical.
- First-party DSP fusion RTF must be <= 1.10x baseline and add <= 8 MiB peak RSS.
  A neural shadow/fusion candidate must remain <= 0.05 RTF and add <= 32 MiB
  peak RSS on the lowest supported iPad tier used by the release gate.
- Cancellation acknowledgement must occur within 250 ms at the next existing
  checkpoint and leave no active analysis task. Sustained runs may not reach
  `serious` or `critical` thermal state.
- Code and exact model artifact licenses, version/pin, SHA-256, notices and
  offline lifecycle must all pass before the strategy can ship enabled.

### Ablation order

1. Existing libfvad only.
2. Existing adaptive RMS intersection/fallback.
3. APM noise suppression on/off.
4. Dual-threshold RMS hysteresis.
5. ZCR support only.
6. Spectral-change support only.
7. Conservative DSP fusion.
8. Silero Core ML shadow confidence, then conservative fusion only if step 7
   and all resource gates pass.
9. Apple SpeechDetector shadow on supported OS/device; never promote without
   provenance exception and exact round-trip proof.
10. Whisper attention word timestamps versus time-indexed Apple output and a
    local CTC/forced-alignment oracle on byte-identical transcript text.

Failed candidates stay out of the runtime and are reported with the failing
license, quality, provenance or resource gate. A favorable upstream benchmark
does not substitute for the Taption same-fixture iPad result.
