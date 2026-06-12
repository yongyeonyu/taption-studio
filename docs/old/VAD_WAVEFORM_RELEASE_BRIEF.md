# VAD Waveform Release Brief

## 목적
- 첫 공개 릴리즈 범위 안에서 `waveform speech region highlight after media load`를 넣기 위한 구현 기준을 고정한다.
- 이 문서는 research memo가 아니라 `release-targeted architecture brief`다.
- UI / UX는 여기서 새로 바꾸지 않는다. 현재 turn의 범위는 `desktop benchmark`, `safe backend choice`, `owner seam`, `prototype gate`를 정리하는 것이다.

## 현재 truth
- 현재 모바일 repo에는 live microphone path용 `WebRTC VAD (BSD)` backend가 이미 있다.
  - owner:
    - `Taption/Core/Speech/VoiceInputWebRTCVAD.swift`
    - `Taption/Core/Speech/VoiceInputWebRTCVADBridge.c`
    - `Taption/Core/Speech/ThirdParty/libfvad/`
- 현재 waveform path는 별도다.
  - peak extraction:
    - `Taption/Core/Release/Media/AudioWaveformExtractor.swift`
  - async loading / memoization:
    - `Taption/Core/Release/Media/WaveformAsyncLoader.swift`
  - low-resolution cache and speech-aware column support:
    - `Taption/Core/Release/Media/WaveformLowResolutionCache.swift`
  - timeline rendering surface:
    - `Taption/UI/Release/VideoTimelinePanels.swift`
    - `Taption/UI/Release/TimelineViewportCanvas.swift`
  - editor state owner:
    - `Taption/UI/Release/ContentViewModel.swift`

## Desktop Benchmark
- desktop repo:
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- benchmarked behavior:
  - timeline waveform lane paints `vad_segments` as full-height translucent rectangles across the waveform band.
  - visible implementation point:
    - `ui/timeline/timeline_paint.py`
  - current overlay color:
    - `ui/ux/apple_black_palette.py`
    - `vad_overlay_rgba = (48, 209, 88, 18)`
- important product takeaway:
  - desktop behavior is not a second waveform or separate subtitle lane.
  - it is a lightweight overlay that reuses the waveform lane geometry and simply highlights speech-covered time ranges.
- first mobile parity target:
  - after media load completes, users can see speech-covered ranges on the waveform lane.
  - no subtitle auto-generation, no live microphone coupling, no edit assist in this release slice.

## Source Review

### Candidate A: WebRTC-family BSD path
- mobile first-pass recommendation: use the same `WebRTC VAD (BSD)` family already present in the repo.
- reasons:
  - no new model packaging is required.
  - current repo already carries the BSD-style notice boundary and bridge seam.
  - runtime and review complexity are lower than adding a new neural model stack.
- primary sources:
  - [WebRTC Software License](https://webrtc.github.io/webrtc-org/license/software/)
  - [WebRTC Additional IP Rights Grant](https://webrtc.github.io/webrtc-org/license/additional-ip-grant/)
  - [libfvad](https://github.com/dpirch/libfvad)

### Candidate B: Silero benchmark path
- use as an accuracy benchmark reference, not the first release backend.
- reasons:
  - good quality reference and permissive license, but it adds model/runtime packaging complexity for iOS.
  - first release needs `visible speech ranges`, not a new inference stack.
- primary source:
  - [Silero VAD](https://github.com/snakers4/silero-vad)

### Candidate C: in-house heuristic fallback
- keep as a rollback path if offline asset VAD bridging proves unstable.
- suggested scope:
  - energy
  - hangover
  - minimum speech / minimum silence
  - smoothing
- paper reference for unsupervised direction:
  - [rVAD](https://arxiv.org/abs/1906.03588)

### Quality ceiling reference
- use only as a ceiling / comparison reference for future work:
  - [pyannote.audio paper](https://arxiv.org/abs/1911.01255)
- not recommended for first release mobile packaging.

## Release Decision
- first prototype backend:
  - existing `WebRTC VAD (BSD)` path
- benchmark-only challenger:
  - `Silero VAD`
- fallback:
  - in-house heuristic detector
- non-goals for first release:
  - live mic waveform overlay
  - VAD-driven subtitle auto segmentation
  - transcript-aware speech region labeling
  - backend abstraction for multiple production VAD providers

## Architecture Contract

### 1. Extraction timing
- waveform peak extraction remains first.
- speech-region extraction starts after waveform load begins or completes, on a separate utility-priority task.
- the first release contract is `deferred analysis after open-file`, not `blocking open-file before editor appears`.

### 2. Cache boundary
- keep `speech-region cache` separate from `waveform peak cache`.
- reasons:
  - waveform peaks and speech decisions have different invalidation rules.
  - VAD version / aggressiveness changes should not force waveform cache rebuilds.
  - future detector swaps should only invalidate speech-region cache.
- shared cache identity inputs:
  - source identifier
  - duration
  - detector source
  - detector mode / frame duration
  - schema version

### 3. Media pipeline seam
- recommended owner seam:
  - new media-side extractor that reads asset audio and emits `[WaveformSpeechRange]`
- preferred layering:
  1. `AudioWaveformExtractor`
     - peak extraction only
  2. new `AudioSpeechRegionExtractor`
     - asset audio to speech ranges
  3. `WaveformAsyncLoader`
     - waveform cache load
  4. `ContentViewModel`
     - request / cancel / apply speech-region results
  5. timeline rendering
     - consumes ranges, does not own detection logic

### 4. Backend reuse
- do not add a second unrelated VAD core for media files.
- reuse the same speech-decision rules already live in:
  - `VoiceInputWebRTCVADStream`
  - `VoiceInputSpeechDecisionSegmenter`
- import-media path should differ only in input source:
  - media asset PCM
  - not microphone PCM

### 5. Cancellation and reset
- cancel speech-region analysis when:
  - a new file/video opens
  - editor exits current project
  - paired import is replaced
- clear speech-region results when:
  - waveform resets
  - source video changes
- do not allow stale analysis from a previous source to paint the current waveform lane.

## First Prototype Gate
- success criteria:
  1. speech region becomes visible after media load
  2. no main-thread hitch during long-file analysis
  3. source reopen reuses cached speech regions when identity matches
  4. music-only / no-speech clips do not flood the whole lane
- fail-fast conditions:
  - unsupported sample rate path causes reader instability
  - stale speech cache paints the wrong file
  - analysis blocks file-open responsiveness
  - detector false positives fill most of the waveform on music-only clips

## Next Implementation Slice
- code, no UI/UX change:
  1. add `AudioSpeechRegionExtractor`
  2. add pure tests for speech segment assembly from PCM frames
  3. add async loader / cache wrapper for media-file speech regions
  4. wire `ContentViewModel` lifecycle without changing visible UI yet
  5. only after cache/lifecycle proof, let waveform rendering consume the ranges

## Current Progress
- completed:
  - `AudioSpeechRegionExtractor`
  - `WaveformSpeechRegionAsyncLoader`
  - `ContentViewModel` request / cancel / stale-request guard / reset lifecycle for media-file speech ranges
  - waveform-lane rendering consumption through `VideoTimelinePanels` and `EditorCanvasView`
  - speech-region memoizer now retains recently reused entries instead of pure FIFO eviction
  - same-cache-key concurrent speech-region requests now join one in-flight extraction task before memoized reuse takes over
- validated with:
  - `AudioSpeechRegionExtractorTests`
  - `WaveformAsyncLoaderTests`
  - `WaveformSpeechRegionAsyncLoaderTests`
  - `WaveformLowResolutionCacheTests`
  - generic iOS build
  - synthetic acceptance guards for `flat tone does not flood full lane` and `noisy bed keeps short speech burst bounded`
  - real fixture acceptance guards for repo `no_audio_fallback_8s.mp4` and local bench clip non-flood
  - `ContentViewModel` stale-request guards for `stale request result ignored` and `settings-change latest-only deferred start`
- still intentionally deferred:
  - editor toggle surface
  - any visual-language change beyond the already agreed desktop-style overlay direction

## Jammini Queue
- send as one batched support list:
  - 한결:
    - cache boundary, detector config identity, cancellation seam
  - 서린:
    - music-only / crowd-noise / long-video / stale-cache risk checklist
  - 유진:
    - desktop overlay parity check only, no new UI proposal
