# temp.md 전체 리뷰 — 그룹 정렬 큐

## `TMP01RUN01` — 병렬 실행 총괄

원인: 승인된 장기 큐가 서로 다른 기능 소유자에 걸쳐 순차 대기하면서 완료
시간이 늘어났습니다. 해결: 공유 checkout에서는 경로가 겹치지 않는 항목만
Luna xhigh 에이전트에 병렬 배정하고, Cut Analysis와 공용 문서·tracker 정리는
총괄 트랙에서 단일 처리합니다. 각 항목은 소스·집중 테스트·필요한 빌드 증거가
모두 통과한 뒤에만 이 파일에서 삭제하며, owner 승인·물리 장치·외부 계정이
필요한 게이트는 미완료로 유지합니다. 대표님이 이번 source batch의
staging·main commit·push를 승인했으며, 별도 요청 `DF26FTIP01`에서 동일 후보의
TestFlight upload와 Internal 그룹 연결/readback을 1회 승인했습니다.

검토일: 2026-09-02
현재 source batch 시작 기준 `main`은
`0fec43df833d1dd795e6c4ae94860328f18da17e`였고 앱은
`00.01.82 (184)`였습니다. 중간 후보 `00.01.83 (185)` 이후
ProjectFormatKit과 VAD runtime package 경계를 적용한 최종 앱 소스는
`00.01.84 (186)`입니다. Cut Analysis runtime은 canonical cold-seven
`147 / 147`과 exact ladder `693 / 693`을 통과한 sealed `1.3.2`이며, 활성
XCFramework의 lock은 source revision
`68488c3f9a2836bf13338aca6a9432d579be50a6`을 가리키고
`--verify-existing` 및 checkout-path 누출 검사를 통과합니다.
`cut-analysis-v1.3.2` annotated tag는 로컬에만 있고 `upstream`에는 없으며,
이번 범위에서 tag push는 금지합니다. 앱 집중 경계는 기존 수정 suite
`80 / 81`에서 stale `1.3.0` 테스트 literal 1건만 실패했고 이를 `1.3.2`로
수정한 뒤 runtime boundary `10 / 10`, release checkpoint `1 / 1`이
PASS했습니다. 최종 결합 Simulator selection은 `82 / 82` PASS이며
xcresult summary는 103 passed, 1 environment skip, 0 failed입니다. clean
app-source commit `df35efb2ffd6772d6e052383489e7c026e4c7d36`은
`upstream/main`에 푸시됐고, 동일 provenance의 signed Release를 iPad에
설치한 뒤 `00.01.84 (186)` readback과 별도 launch를 통과했습니다.
실행 파일 SHA-256은
`d023905bda061c57ed38f938d578a6cdc5282fcee29cf3942e20c4d963644c8e`입니다.
이후 Cut Analysis background CPU 보강 소스 commit
`6c44ae7c3ca558d43921b701efa49b51231a14fd`를 봉인해 runtime `1.3.3`으로
채택했고, 앱 버전 소유자는 다음 후보 `00.01.85 (187)`로 일치합니다.
runtime `--verify-existing`, 앱 집중 Simulator `34 / 34`, builder `17 / 17`,
background evaluator `5 / 5`, dependency catalog `8 / 8`이 PASS했습니다.
앱 소스 commit `663ed83a9b3e9d619a2f157fb6f3c7fe284b10eb`의 signed
Release가 PASS했고, 최종 전달 실행 파일 SHA-256은
`f700b389c42f634d1f90245bcda0fda488ffdac7fdcedbe2b24f14fa81ea05de`입니다.
동일 후보를 연결된 12.9-inch iPad Pro에 설치해 `00.01.85 (187)`로
readback하고 별도 launch까지 PASS했습니다. 물리 Cut Analysis background
XCUITest 두 시도는 제품 테스트 실행 전에 host Automation Mode enable
timeout으로 중단되어 제품 PASS/FAIL 근거로 사용하지 않습니다.
TestFlight
upload/processing/Internal 그룹 연결은 승인되지 않았습니다. 실제
background continuation, 터치·렌더링·성능·VoiceOver·thermal과 현재 세션
로그는 `test.md`의 미완료 게이트로 유지합니다.
정리 원칙: 현재 소스·release note·로그를 기준으로 적용이 끝난 구현 요청은 큐에서 제거하고, 미완료 구현/검증 게이트만 유지합니다. 소스·빌드·설치/readback·실제 터치·TestFlight 상태는 서로 합치지 않습니다.

## 실행 그룹 순서

| 순서 | 그룹 ID | 범위 |
|---:|---|---|
| 01 | `GR28EDIT08` | 편집 표면: trim arrow·L handle·Canvas Adjust·Subtitle Time Edit·Transition |
| 02 | `GR28MED002` | 미디어·Cut Analysis: AV1 및 v1.3 분석 |
| 03 | `GR28AUDIO8` | 오디오: Noise Filter·Clear Voice |
| 04 | `GR28TEXT04` | 번역 표시·다중 번역·영상/SRT 출력 |
| 05 | `GR28AI0003` | AI Settings·provider·Codex·Subtitle Learning |
| 06 | `GR28UIUX05` | Help·Theme gallery |
| 07 | `GR28ARCH07` | 아키텍처·clean-room command layer·모듈화 |
| 08 | `GR28OPS006` | QE·candidate·TestFlight |

그룹 ID는 모두 영문/숫자 10자리입니다. 같은 구현 주인의 중복 항목은 canonical 항목에 흡수했습니다.

## 정리 결과

- 현재 main에 적용된 Clip Edit와 trim-arrow 구현 항목은 active queue에서 제거했습니다. 관련 물리·렌더링·성능·owner-finger 게이트는 `test.md`에 남아 있습니다.
- 배포 항목의 과거 후보 증거는 release note와 Reports의 역사 사실로만 유지하고,
  현재 `00.01.85 (187)`의 source/build/device 상태는 아래 active gate에서
  서로 분리해 추적합니다.
- 나머지는 현재 소스에서 적용 또는 증거가 닫히지 않아 삭제하지 않았습니다. 단위 테스트 PASS, Simulator PASS, 과거 설치 기록만으로 완료 처리하지 않았습니다.

## 인터뷰 결과

`AI8T4M2Q7V` — 외부 번역은 Taption 관리 backend/proxy로 처리하고, 별도로
기기에 설치한 로컬 LLM도 사용합니다. 두 경로는 capability별로 구분하며,
원격 provider의 raw API key는 iOS 앱에 넣지 않습니다.

- 원격 경로: OpenAI/Gemini 요청은 Taption 관리 서버/credential boundary를
  통해 처리하고, 사용자 동의·비용·보존·실패 상태를 표시합니다.
- 로컬 경로: 사용자가 승인한 모델을 기기에 내려받아 checksum·license·지원
  기기/OS·저장공간·메모리·발열·취소 조건을 확인한 뒤 로컬에서 실행합니다.
- 실행 순서: AI Settings/provider registry 계약 → 관리형 backend/proxy
  계약 → 다운로드형 로컬 LLM admission → 공통 proposal/Preview/Apply 연결.
- 수동 ChatGPT 교환, Mac Codex companion 및 Shortcuts는 첫 경로가 아니라
  후속 선택지로 남깁니다. 정확한 로컬 모델/버전은 별도 artifact admission
  결과 없이는 확정하지 않습니다.

# Complete AV1 ingest, editing, preview and export with a permissive codec stack

> Group ID: `GR28MED002` · queue order: 02

- [ ] `AV1R4M2Q7V` Make AV1 video a complete, frame-exact Taption workflow:
  import supported AV1 containers, preview and edit the project, then encode a
  final AV1 file without private Apple APIs or a copyleft codec dependency.
  Preserve the original media and every existing H.264/HEVC route. This queue
  item records the investigation and owner decisions only; it does not yet
  authorize a dependency, package, source, UI, build or Git change.

  **Current-state cause analysis.** Taption already recognizes AV1 in
  AVFoundation-demuxable MP4/MOV assets. A playable asset on hardware reporting
  native AV1 decode opens directly; otherwise the pinned `dav1d 1.5.2` decoder
  creates an H.265 compatibility asset for native AVPlayer editing. The original
  remains the source of truth, and the current route has cache, cancellation,
  frame-contract and release-notice owners. WebM/Matroska AV1 now routes through
  the bundled libwebm bridge into dav1d, then publishes an exact-identity H.265
  compatibility derivative with Opus-to-AAC audio. Final output is still
  H.265-only because `CodecRoutePlanner.firstReleaseOutputCodec` is `.hevc`;
  there is no AV1 encoder, AV1 mux owner or AV1 export choice.

  Apple publishes `kCMVideoCodecType_AV1` and generic VideoToolbox encoder
  discovery/session APIs, but the current public `AVVideoCodecType` catalog does
  not name AV1. Treat a codec constant as neither an encoder guarantee nor an
  AVAssetWriter mux guarantee: enumerate public encoders and create a public
  session at runtime, then fail closed when the exact device/OS does not expose
  a usable AV1 encoder. Never call the private Apple-only AV1 symbols visible in
  framework binaries. A software encoder is therefore required if AV1 export
  must work independently of an Apple-provided encoder.

  **License and dependency firewall.** Retain the current narrow, pinned
  `dav1d` BSD-2-Clause decoder and its bundled AOM Patent License 1.0 notice.
  Retain the pinned BSD/WebM-patent libwebm and Opus stack. If approved,
  evaluate the official `libaom` reference encoder first: its source is
  permissively licensed and also carries the AOM Patent License 1.0, whose
  notice/reciprocity/defensive-termination conditions must be shipped and
  reviewed. Pin an exact upstream release/archive SHA, audit every compiled
  transitive source, rebuild reproducibly for arm64 device and Simulator, record
  Mach-O and source hashes, and expose the full copyright and patent texts in
  Help and release evidence. “Royalty-free” is not a legal guarantee; final paid
  release remains blocked on owner/legal acceptance of the exact artifact and
  patent terms. Do not add FFmpeg, VLC/libVLC, GPL, AGPL, an unapproved LGPL
  build, a remote codec service or a private Apple symbol.

  Primary references for the later dependency review are Apple's public
  [`kCMVideoCodecType_AV1`](https://developer.apple.com/documentation/coremedia/kcmvideocodectype_av1),
  [`VTCompressionSessionCreate`](https://developer.apple.com/documentation/videotoolbox/vtcompressionsessioncreate%28allocator%3Awidth%3Aheight%3Acodectype%3Aencoderspecification%3Aimagebufferattributes%3Acompresseddataallocator%3Aoutputcallback%3Arefcon%3Acompressionsessionout%3A%29),
  and [`AVVideoCodecType`](https://developer.apple.com/documentation/avfoundation/avvideocodectype);
  AOMedia's [software and patent-license statement](https://aomedia.org/about/legal/),
  official libaom [LICENSE](https://aomedia.googlesource.com/aom/+/refs/heads/main/LICENSE)
  and [PATENTS](https://aomedia.googlesource.com/aom/+/refs/heads/main/PATENTS),
  the [AV1 ISOBMFF binding](https://aomedia.org/specifications/av1/), the AV1
  bitstream specification's
  [profile definitions](https://aomediacodec.github.io/av1-spec/av1-spec.pdf),
  the Matroska
  [AV1 codec mapping](https://datatracker.ietf.org/doc/draft-ietf-cellar-codec/15/),
  and the container-level
  [Matroska alpha contract](https://datatracker.ietf.org/doc/html/rfc9559#section-5.1.4.1.28.4).

  **Confirmed owner choices.** Accept AV1 from MP4, MOV, WebM and
  MKV; make WebM with AV1 video and Opus audio the first output container; use
  the public Apple encoder first when it is genuinely available and otherwise
  use the approved, pinned libaom fallback; use direct `dav1d` decoding when
  native playback is unavailable; and, only when that route misses the admitted
  playback, memory or thermal budget, explain the measured reason and offer an
  HEVC edit proxy through a separate user-approved action. Target every
  currently supported iPad and iPhone. Expose Fast, Balanced and High Quality
  presets plus advanced bitrate/CRF controls. After an AV1 output failure, show
  the exact reason and offer HEVC output only through another explicit approval.
  Support AV1 Main 8/10-bit 4:2:0 SDR, HLG and PQ HDR, with Professional 12-bit
  as a separately labelled advanced profile. AV1 output is opaque only; any
  alpha request stays on the existing HEVC-with-alpha route and must not be
  represented as AV1 alpha.

  **Proposed import, preview and edit architecture.** Keep one capability-first
  route owner. Accept MP4, MOV, WebM and MKV, but determine the container and
  codec from parsed content rather than a filename extension. Native-playable
  AV1 may keep the current AVFoundation/VideoToolbox route. Otherwise libwebm
  demuxes bounded WebM/MKV packets and `dav1d` supplies frames directly to one
  project-owned playback/edit surface; MP4/MOV requires an equally bounded
  existing-or-new demux adapter approved under the container owner. Extend the
  current WebM bridge narrowly for `V_AV1`; do not add a second Matroska parser.
  Retain the existing H.265 compatibility-asset path only as a separately
  admitted, explicit user-approved fallback. Never create that proxy silently.
  Preserve original file identity, rational source FPS,
  PTS/duration, frame count, clean aperture, rotation, pixel aspect, color
  primaries/transfer/matrix/range, HDR/static metadata and audio timing. The
  derivative identity must include source content hash, codec/container and
  conversion policy; save/reopen must reuse only an exact valid derivative and
  must never silently replace or mutate the original. Thumbnails, player,
  scrubbing, waveform, VAD, Cut Analysis, subtitle timing, transitions and
  export all consume the same canonical frame truth. Cancellation, stale source,
  background expiration, low storage, memory pressure and thermal limits leave
  no published partial asset.

  **Proposed AV1 export architecture.** Render once from the existing immutable
  export snapshot, then feed ordered pixel buffers to exactly one selected AV1
  backend. The first container is WebM with AV1 video and Opus audio. Prefer a
  public Apple encoder only when encoder enumeration,
  supported-property inspection, compression-session creation and a short
  readback probe all succeed for the requested profile. Otherwise use the
  approved, narrowly wrapped and reproducibly pinned libaom fallback after the
  exact artifact, compiled sources, notices and patent terms pass the dependency
  review. Neither route may become a generic codec framework or run unbounded
  parallel frame jobs.
  Container muxing is a separate explicit owner: extend the existing libwebm
  writer narrowly for AV1 plus Opus, while MP4/MOV AV1 remains a later reviewed
  permissive ISO-BMFF mux task because a raw AV1 elementary stream is not a user
  video and AVAssetWriter support must not be assumed. An unavailable backend,
  unsupported profile or failed readback is a typed AV1 failure; any H.265
  alternative is an explicit user choice, never a silent codec substitution.

  **Feature boundary and expected allowlist.** Before source work, register the
  AV1 import/proxy/export state, coordinator, runtime, cache and persistence
  owners in `docs/project_reference/FEATURE_BOUNDARIES.md` and update the codec
  row in `docs/project_reference/CODEMAP.md`. The likely source owners are
  `Core/Codecs/MediaIngestCodecPolicy.swift`,
  `MediaCodecCapabilityProbe.swift`, `CodecRoutePlanner.swift` and codec models;
  the existing `Core/Release/Media/AV1*` transcode/cache owners; the narrow
  `Packages/TaptionDav1d/` and `Packages/TaptionWebMCodecs/` bridges; and, only
  after approval, a separately pinned AV1 encoder package/source owner. Import
  prompt and Video Output menu wiring stays in their current UI owners. Every
  new visible label/error/accessibility string goes through
  `AppUIStrings.swift`, `Language/screens/` and generated catalogs. Dependency
  identity, Help notice catalog, bundled notices, release audit scripts and
  focused codec/import/export tests change only for the finally selected stack.
  `ContentViewModel` may connect these owners but must not own encoder state,
  packet queues, cache lifecycle or persistence.

  **Focused tests and evidence gates.** Add pure route tests for native direct,
  dav1d proxy, WebM AV1, missing backend and every explicit fallback. Use
  licensed/generated fixtures covering MP4/MOV/WebM/MKV; AV1 Main 8/10-bit
  4:2:0 SDR, HLG and PQ; Professional 12-bit as a separately identified advanced
  profile; opaque AV1 output; and alpha requests routed only to the existing
  HEVC-with-alpha path; portrait/landscape and mirrored transforms; CFR/VFR,
  non-zero and reordered PTS; mono/stereo/multichannel audio; silent video;
  keyframe seeking; long GOP; film grain; short/empty/corrupt/truncated files.
  Prove exact source FPS, frame count/boundaries, duration, audio sync, color
  metadata, thumbnail/scrub/playback, edits, Cut Analysis, subtitles,
  save/reopen and preview/export parity. Read every encoded result back with an
  independent parser/decoder and compare the requested codec, container,
  profile, bit depth, dimensions, frame timestamps, audio and terminal frame.
  Exercise cancellation at each stage, low storage, background expiration,
  memory pressure and thermal escalation with atomic cleanup. Audit the app and
  binaries for the exact pinned hashes/notices, zero forbidden dependencies and
  zero private symbols.

  **Explicit exclusions.** Do not replace existing H.264/HEVC export, rewrite
  the canonical timeline, duplicate the renderer, transcode originals in place,
  label Professional 12-bit as Main, advertise or emit AV1 alpha, silently make
  an HEVC proxy or substitute HEVC output, upload media, invent an AV1 hardware
  capability, or label the feature legally cleared before the exact release
  artifact and notices pass the approval gate.

  **Execution status (2026-09-02).** The P1 import slice is applied: the pinned
  `TaptionWebMCodecs 1.1.0` bridge accepts `V_AV1`, feeds the existing dav1d
  route, and the app owns an atomic AV1 proxy/cache with a licensed WebM/Opus
  fixture. The prior focused route result is `42/42 PASS`. The follow-up P1
  integration repair routes WebM/MKV AV1 through that bridge, admits `.mkv` in
  the file picker and keys compatibility derivatives by explicit source codec
  and container under cache schema v4. Cancellation now covers both MP4/MOV and
  WebM/MKV services, including late-publication and partial-output cleanup; the
  focused cache, route, cancellation and real-codec integration result is
  `58/58 PASS`. The new output policy is planning-only:
  no AV1 encoder, WebM AV1 muxer, export UI, output readback or physical-device
  parity exists, so this item remains open.

# Add a persistent Noise Filter and Clear Voice audio derivative

> Group ID: `GR28AUDIO8` · queue order: 03

- [ ] `NF8R4M2Q7V`, `NR8R4M2Q7V` Add a **Noise Filter** tab immediately after VAD in the
  merged Auto Caption popup. Let the owner reduce background noise and raise
  speech clarity, render a separate filtered audio derivative, and apply that
  derivative without altering or deleting the original media audio. This is
  the first narrow delivery slice of existing `FEAT-011`; do not create a
  competing general-purpose audio-lane implementation.

  **Current-state cause analysis.** Taption already links the pinned WebRTC
  Audio Processing Module and exposes `Noise Reduction (WebRTC APM)` inside the
  VAD tab, but `WebRTCAPMNoiseSuppressor` feeds only the VAD analysis input.
  The current C++ bridge enables noise suppression at one level while disabling
  high-pass filtering and both gain controllers, and it does not write a
  reusable project asset. Separately,
  `WhisperRecognitionAudioExtractor` creates temporary 16 kHz mono raw and
  processed CAF files using a simple amplitude noise gate, RMS gain and peak
  guard. That path is recognition-only, deleted on close, and explicitly does
  not change player or export audio. There is therefore no single project-owned
  filter state, offline enhancement job, durable derivative store or active
  original/filtered audio selection. Adding only a tab would expose a control
  that cannot satisfy playback, reopen and export truth.

  **Confirmed engine release decision.** Offer the already admitted and bundled
  `webrtc-audio-processing` v2.1 source pin
  `846fe90a289f58b7c9303a635142aa2c7caa93e5` and an independently admitted
  DeepFilterNet runtime, plus an independently authored **Taption Clear Voice**
  as a third visible engine. Add other benchmark candidates to the engine menu
  only after their exact source/model/license and device admission gates pass.
  Use an internal Clear Voice controller/preset layer across the feature without
  hiding the separate Taption Clear Voice engine identity.
  Extend the WebRTC bridge with a bounded offline profile combining its noise
  suppressor, full-band high-pass filter, AGC2 adaptive digital gain and
  limiter; echo cancellation remains disabled. DeepFilterNet is not admitted
  merely by this product decision: its reviewed source HEAD
  `d375b2d8309e0935d165700c91da9de862a99c31` is dual MIT/Apache-2.0, but the
  exact 48 kHz pretrained weight artifact, redistribution notice, Rust/iOS ABI,
  binary size and memory must each pass the separate dependency and
  model-artifact gate before it can ship. If that gate
  fails, stop and report the first-release conflict instead of silently
  substituting another model or weakening the approved engine contract.
  Standalone RNNoise remains excluded: its reviewed source is BSD-3-Clause, but the
  separately downloaded model artifact still lacks an independently named
  license in the current Taption audit.

  **Research basis.** The implementation must pin and retain these primary
  sources rather than copying remembered parameters:

  - [WebRTC AudioProcessing configuration](https://webrtc.googlesource.com/src/+/refs/heads/main/api/audio/audio_processing.h)
    documents 10 ms PCM processing, noise-suppression levels, high-pass
    filtering, AGC2 adaptive/fixed digital gain and limiting.
  - [ITU-T P.835](https://www.itu.int/rec/T-REC-P.835/en) requires speech,
    background-noise and overall quality to be judged separately; stronger
    suppression must not pass merely because the background became quieter.
  - [RNNoise hybrid DSP/DNN paper](https://arxiv.org/abs/1709.08243) and the
    [official Xiph source](https://gitlab.xiph.org/xiph/rnnoise) remain a
    research comparison, not release authorization.
  - [DeepFilterNet official repository](https://github.com/Rikorose/DeepFilterNet)
    and [INTERSPEECH 2023 paper](https://www.isca-archive.org/interspeech_2023/schroter23b_interspeech.html)
    define the optional full-band neural comparison. Code and model artifacts
    must still be admitted independently before any Taption target links them.

  **`NR8R4M2Q7V` systematic open-source expansion.** “Find every filter” must
  be implemented as a reproducible review rather than an unverifiable claim of
  completeness. At execution time, freeze the search date, queries and result
  manifest; search IEEE/ICASSP, ISCA/Interspeech, AOM/Xiph/WebRTC upstreams,
  arXiv author preprints and the cited/citing graph for single-channel and
  channel-preserving speech enhancement, noise-PSD estimation, spectral
  suppression, neural masks/deep filtering, dereverberation and perceptual
  evaluation. Record DOI, authors/year, causal/lookahead contract, sample rate,
  channels, algorithmic delay, parameters/MACs, training corpus, metrics,
  official code/revision, code license, model license, dataset terms, patent or
  IP grant, notice duties and iOS feasibility. Put the generated bibliography
  and candidate matrix under `ios/Reports/NR8R4M2Q7V/`, not `docs/`, and retain
  rejected as well as admitted rows so the same dependency is not re-proposed.

  The initial primary-source candidate classification is:

  1. **Existing/admission path:** WebRTC APM remains the already pinned BSD plus
     PATENTS classical path. DeepFilterNet remains the preferred full-band
     neural path because the official repository is dual MIT/Apache-2.0 and
     publishes pretrained weights, but the exact selected weight archive and
     every Rust/iOS binary dependency still require separate checksum, license
     and device admission.
  2. **Benchmark-only permissive candidates:** Xiph SpeexDSP (BSD-3-Clause,
     model-free preprocessor); `timsainb/noisereduce` (MIT stationary and
     non-stationary spectral gating); DTLN (MIT repository and included
     pretrained artifacts, sub-million-parameter STFT plus learned time-domain
     model); FullSubNet/Fast FullSubNet (MIT full-band/sub-band research),
     GTCRN (MIT ultra-light model and repository checkpoints), and
     ClearerVoice-Studio (Apache-2.0 framework). Do not ship their Python,
     PyTorch, TensorFlow, FFmpeg or training stacks. Each exact model/checkpoint
     remains blocked until its own license, training-data provenance,
     conversion, Core ML/Accelerate equivalence and iOS resource proof passes.
     DTLN's narrower-band path cannot become the default if it discards source
     bandwidth. ClearerVoice cannot bring its FFmpeg dependency into Taption.
  3. **Research-only/blocked:** standalone RNNoise remains blocked by its
     separately downloaded model archive with no independently named license;
     PercepNet lacks an admitted official iOS artifact/model contract;
     Microsoft DNS code is MIT but its mixed dataset terms do not automatically
     license a derived checkpoint. Facebook Denoiser is
     CC-BY-NC-4.0 and therefore incompatible with the paid app, while NoiseTorch
     is GPL and prohibited. A permissive wrapper never cures a restricted model,
     dataset, copied file or transitive runtime.

  Primary candidate sources include [WebRTC APM](https://webrtc.googlesource.com/src/+/refs/heads/main/api/audio/audio_processing.h),
  [SpeexDSP](https://github.com/xiph/speexdsp),
  [noisereduce](https://github.com/timsainb/noisereduce),
  [DTLN](https://github.com/breizhn/DTLN),
  [FullSubNet](https://github.com/Audio-WestlakeU/FullSubNet),
  [GTCRN](https://github.com/Xiaobin-Rong/gtcrn), and
  [ClearerVoice-Studio](https://github.com/modelscope/ClearerVoice-Studio).
  Explicit rejection evidence includes the
  [Facebook Denoiser noncommercial license](https://github.com/facebookresearch/denoiser/blob/main/LICENSE)
  and [NoiseTorch](https://github.com/noisetorch/NoiseTorch). Recheck every URL,
  revision and license at dependency action time; this queue snapshot is not a
  release approval.

  **`NR8R4M2Q7V` paper corpus and clean-room algorithm candidate.** The review
  must at minimum trace the classical line from Boll spectral subtraction
  ([DOI 10.1109/TASSP.1979.1163209](https://doi.org/10.1109/TASSP.1979.1163209)),
  Ephraim-Malah MMSE-STSA/log-MMSE
  ([DOI 10.1109/TASSP.1984.1164453](https://doi.org/10.1109/TASSP.1984.1164453)),
  minimum-statistics noise tracking, MCRA/IMCRA
  ([DOI 10.1109/TSA.2003.811544](https://doi.org/10.1109/TSA.2003.811544))
  and speech-presence/OM-LSA estimation; then the hybrid/neural line through
  RNNoise, PercepNet, DTLN, FullSubNet, DeepFilterNet 1/2/3, MetricGAN+, DPCRN,
  CMGAN and current ultra-light models such as GTCRN. Include the DNS Challenge
  and ITU-T P.835 evaluation work, but treat PESQ, DNSMOS, code, model weights
  and datasets as separate licensed tools rather than mathematical facts that
  may be copied into the app. A published paper is research evidence, not a
  copyright or patent license. Before implementing any paper-derived formula,
  perform an independent patent/claims screen and legal review; do not copy
  pseudocode, source, weights, tables or tuned constants from a restricted work.

  Build a first-party **Taption Clear Voice** candidate cleanly inside the new
  audio-enhancement runtime instead of combining third-party source snippets.
  Its bounded offline plan is:

  1. Analyze the unchanged source PCM with exact channel/time mapping, linked
     channel statistics, DC/high-pass safety and overlap-add reconstruction.
  2. Estimate time-varying per-band noise with minimum tracking and
     speech-presence-aware recursive averaging; combine the existing VAD with
     posterior/a-priori SNR, tonality, harmonicity, transient and music-likelihood
     evidence. Never learn a noise profile from speech merely because the first
     seconds are non-silent.
  3. Produce a smoothly bounded spectral gain from an independently derived
     decision-directed Wiener/log-amplitude estimator. Apply explicit gain
     floors, attack/release and time/frequency smoothing to prevent musical
     noise, pumping and consonant loss. Link gain decisions across source
     channels so stereo image and phase relationships do not wander.
  4. Protect voiced harmonics, unvoiced high-frequency consonants, onsets and
     foreground music before suppression. Blend dry and enhanced spectra using
     the measured speech probability and the user's strength controls rather
     than stacking every denoiser serially. Run AGC2 and the limiter only after
     suppression, with true-peak/clipping and loudness guards.
  5. Reconstruct the exact sample count, compensate declared algorithmic delay,
     preserve channel layout and validate the ALAC derivative before atomic
     publication. Every internal stage is bypassable and independently A/B
     measurable so a quality regression identifies the responsible operation.

  Do not claim the new algorithm is superior because it is quieter or because
  an objective score rose. Compare every candidate independently and in the
  same source/preset matrix; serial combinations are candidate experiments, not
  shipping defaults. Admission requires no sample/frame drift, no clipping or
  spatial collapse, improved or non-regressed Korean/English WER/CER, SI-SDR and
  intelligibility, and blinded P.835 SIG/BAK/OVRL improvement with denominators
  and confidence intervals. Include stationary fan/HVAC, traffic, keyboard,
  impulsive handling noise, wind, crowd/babble, music, reverberation, low-SNR
  speech, sibilants, children, elderly speakers and accented Korean/English.
  Keep an untouched holdout split by original recording, not chopped segment.
  A model/algorithm that wins only the tuning corpus, erases speech, changes
  timing or exceeds device memory/thermal bounds is rejected.

  **`NR8R4M2Q7V` scope firewall.** The approved menu may expose WebRTC APM,
  DeepFilterNet, Taption Clear Voice and later benchmark winners, but no
  permissively licensed candidate becomes visible merely because it was found.
  Every additional engine needs a disjoint pinned dependency allowlist, full
  notices, model lifecycle and a successful quality ladder before source
  integration. Taption may train a new weight artifact only from a documented,
  legally admitted dedicated corpus; this does not authorize training on
  scraped or ambiguously licensed internet audio, adding a server, replacing
  another engine or making a new engine silently effective.

  **Required feature boundary before source implementation.** First register
  an app-owned audio-enhancement boundary in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and route it in `CODEMAP.md`:
  immutable `AudioEnhancementSettings` and active-selection state; a coordinator
  owning draft, run, cancellation and generation/revision rejection; a runtime
  owning deterministic streaming PCM processing; and an asset store owning
  temporary output, checksum validation, atomic publication, project reopen,
  replacement and deletion. `ContentViewModel` may connect the menu, player,
  analysis and save owners but must not become the filter state machine or
  cache owner.

  **Proposed processing and persistence contract.** A run snapshots the exact
  source-asset identity, audio-track identity, project revision, engine pin and
  normalized settings. Decode through the existing audio extraction boundary,
  process bounded chunks off the main actor, preserve the source channel count
  and channel layout without a mono downmix, and write a temporary lossless
  ALAC `.m4a` derivative. Validate decoded sample equality, duration, start
  time, channel layout, ALAC readback, peak/clipping, checksum and cancellation
  before an atomic rename. An engine that cannot preserve the source channel
  contract is unsupported for that asset and must fail without publication.
  Only a fully validated result may become active. Failure, cancellation, app
  background expiration, memory pressure or stale source revision leaves the
  currently active audio unchanged and removes only the unfinished temporary
  file. Store the original reference and filtered derivative separately with a
  versioned manifest; never rewrite the video or original audio. Changing
  filter settings marks the previous derivative stale but keeps it active until
  the replacement succeeds. Bypass returns immediately to original audio
  without deleting the derivative.

  Preserve exact video/source FPS, clip ranges, audio start and end frames,
  transitions, subtitles, waveform alignment and project duration. A filtered
  derivative must not add encoder priming drift, change subtitle timing, alter
  canonical transcript text or upload media. Multi-clip projects require a
  stable per-source derivative identity and the same NLE trim/order mapping;
  concatenating the timeline into a second informal media authority is
  forbidden.

  After Apply, the selected derivative becomes the effective audio source for
  player playback, waveform generation, VAD, Auto Caption, speaker recognition
  and every video-output route. All consumers must resolve the same active
  audio identity and frame mapping; no consumer may retain a hidden original-
  audio fallback while the filter is active. Bypass restores the original to
  all consumers together. SRT and subtitle-only data remain text/timing assets
  and are not modified by the audio selection.

  **Proposed UI contract.** The tab order becomes Auto Caption, VAD, Noise
  Filter, Cut Analysis, Speaker Recognition and Auto Translation. Noise Filter
  defaults to Off and opening the tab never starts work. The engine selector
  defaults to DeepFilterNet, but selecting it does not download a model or run
  processing until the explicit user action. If its admitted model is absent or
  unsupported, keep DeepFilterNet visibly selected and show the exact install
  or availability requirement; never silently execute WebRTC APM as a fallback.
  The tab owns only a draft until the user explicitly runs processing and then
  applies the fully validated result. Offer Weak, Balanced and Strong presets,
  independent noise-reduction and speech-enhancement sliders, an original-
  versus-filtered A/B listening control, and an extensible admitted-engine
  selector containing WebRTC APM, DeepFilterNet, Taption Clear Voice and any
  later benchmark winner that passes the full admission gate. Show progress,
  cancellation, requested and effective engine/version, measured input/output
  level and remove/bypass actions through existing Settings popup components
  and semantic tokens. Do
  not move the existing VAD sensitivity controls or silently run filtering
  when media is opened. Author every visible and accessibility string in
  `Language/screens/video_analysis.json`, then regenerate the catalog and
  shipping localizations.

  **Expected owner/allowlist after decisions.** P0 documentation is limited to
  `FEATURE_BOUNDARIES.md` and `CODEMAP.md`. The likely source set is one narrow
  new feature directory under `Core/Release/AudioEnhancement/`, the existing
  `ios/ThirdParty/WebRTCAPM/Bridge/` and `SOURCE.md`,
  `WebRTCAPMNoiseSuppressor.swift` only if retained as the compatibility
  adapter, `WaveformVADRunPopupView.swift`, the current Auto Caption menu host,
  a dedicated project asset store plus the narrow AISS/FCPXML save/open fields,
  and only the playback/NLE/export audio-source adapters required by the
  approved application scope. Reuse the current Whisper extraction and shared
  clip-audio cache as inputs; do not leave persistent ownership inside
  `ContentViewModel+WhisperRecognitionExecution.swift`. Stop for owner approval
  if the final route crosses an unlisted composition or export owner.

  **Focused evidence gates.** Use deterministic clean-speech plus stationary,
  impulsive, fan, traffic, keyboard and music/background fixtures across Korean
  and English voices. Prove original immutability; atomic derivative creation;
  input/output sample-count and frame-duration equality; no clipping/NaN/DC
  drift; cancellation/stale revision/low-space/interruption cleanup; manifest
  checksum and backward-compatible save/reopen; bypass/reactivation; multiclip
  trim/order; waveform/VAD/STT/speaker/player/export routing selected by the
  approved scope; and one save transaction per completed Apply. Compare Off,
  current VAD-only APM, each production profile and the hidden DeepFilterNet
  candidate using level/clipping, recognition WER/CER, runtime factor, peak RSS,
  energy and thermal data plus blinded P.835 SIG/BAK/OVRL ratings. A quieter
  output with worse speech or frame drift is FAIL. Run focused tests, generic
  build and regular-iPad/compact-iPhone Simulator layout.

  **Confirmed owner decisions.** Apply one active derivative consistently to
  player, waveform, VAD, Auto Caption, speaker recognition and video output.
  Preserve the original channel count/layout, save the derivative as lossless
  ALAC `.m4a`, provide Weak/Balanced/Strong presets plus noise and speech
  sliders and A/B listening, default the feature to Off, and require explicit
  Run and Apply. Ship WebRTC APM, DeepFilterNet and Taption Clear Voice as
  user-selectable engines, with DeepFilterNet selected by default while the
  overall feature remains Off. The exact admitted DeepFilterNet weight is
  downloaded on demand over Wi-Fi after checksum, license and device-resource
  validation instead of being bundled in the app. Add benchmark winners to the
  visible engine menu only after full admission. Keep Clear Voice's shared
  control/preset layer internal while exposing Taption Clear Voice as a third
  independent engine. Taption-owned weight training is allowed only with a
  documented, legally admitted dedicated dataset and separate artifact
  admission. Do not edit dependencies, training inputs or binary artifacts
  until those gates are closed.

  **Execution status (2026-09-03).** The UI-free WebRTC/ALAC slice now binds
  immutable media/track/revision/hash, exact settings, channel layout and delay
  to each validated derivative. A project-store foundation keys the full source
  identity, publishes one run-generation payload and manifest atomically,
  restores only after live source-SHA validation, supports bypass/reactivation,
  replacement and scoped removal, and rejects stale/cancelled runs, source
  mutation, destination collision, payload tampering and symlink escape without
  changing the original media. Old partials are reaped only when their exact
  destination scope, PID, age and UUID prove a dead owner. Focused XCTest is
  `54 PASS / 1 SKIP / 0 FAIL` in
  `ios/Reports/MG260903A1/audio-review-fixes-r12.xcresult`; the 12-candidate/
  49-primary-source research manifest remains sealed separately. The store is
  not yet connected to real project save/open, player, waveform, VAD, STT,
  speaker or export owners. Engine-selection UI, DeepFilterNet/Clear Voice
  admission, A/B listening, background/low-space behavior, quality benchmarks
  and physical-device evidence remain unimplemented, so this item stays open.

# Evaluate AI translation routes available on iPad

> Group ID: `GR28AI0003` · queue order: 05

- [ ] `AI8R4M2Q7V` Evaluate and stage an AI-assisted Auto Translation provider
  path for iPad across four distinct routes: a supported remote API, a
  downloaded on-device LLM, user-driven ChatGPT side-by-side copy/paste, and
  optional Shortcuts automation of that interchange. This item records the
  2026-08-28 feasibility review and owner decisions only. It does not authorize
  provider enablement, model download, external subtitle transfer, a server,
  source edits, a build or Git operations.

  **Current cause and integration boundary.** Taption already owns canonical
  source-revision-bound translation tracks, stable cue IDs, exact timing and
  metadata validation, atomic sidecar persistence, SRT export and an Apple
  Translation coordinator. `SubtitleTranslationProviderID.openAI` exists but
  is deliberately disabled; the current coordinator is coupled to a SwiftUI
  `TranslationSession`, and `FEATURE_BOUNDARIES.md` explicitly forbids a remote
  fallback, credential or subtitle upload until a separate boundary is
  approved. The missing layer is therefore a provider-neutral immutable
  request/proposal adapter, not another translation-track store or a direct
  mutation path. Reuse `TL8R4M2Q7V`, `TX8R4M2Q7V` and `MT8R4M2Q7V` for live
  presentation, export projection and ordered multi-language execution, and
  integrate the prior non-API companion review `CG8P4M2Q7V` instead of
  duplicating it.

  **Route comparison and recommended order.**

  1. **Supported API — reliable unattended route.** Use the OpenAI Responses
     API through a separately owned server/credential boundary and request
     Structured Outputs keyed by Taption cue IDs. Never embed an API key in the
     iPad binary or app storage. Each run requires explicit external-transfer
     consent and sends only the selected subtitle text, source/target language
     and opaque cue IDs; it never uploads video, audio, voice, project files or
     credentials. Freeze the source revision, split work into bounded batches,
     validate exact ID/count/order and merge only a complete proposal. Set the
     narrowest supported retention controls, keep subtitle text out of logs,
     and expose cost, network, quota, timeout, retry, cancellation and provider
     failure without partial publication. This is the only currently documented
     route suitable for fully automatic ChatGPT/OpenAI inference from Taption.

  2. **On-device Edge LLM — private but device-constrained route.** Keep the
     existing Apple Translation framework as the shipping local baseline. The
     first LLM candidate is Apple's Foundation Models framework on an Apple
     Intelligence-capable iPad, guarded by runtime availability and supported-
     locale checks; it must beat the baseline on a sealed multilingual subtitle
     corpus before it can be selected. Its context window and OS/model behavior
     are version-dependent, so translate bounded cue batches and preserve cue
     identity outside the prompt. A later optional MLX Swift provider may
     download one pinned, checksummed and separately licensed quantized model
     such as a benchmark candidate from the official Qwen family or
     TranslateGemma. Exact model, weights, quantization and redistribution terms
     require separate approval; add Wi-Fi/on-demand download, size display,
     deletion, integrity, free-space, memory, thermal and cancellation policy.
     Do not bundle a multi-gigabyte model or use a noncommercial/research-only
     artifact in the paid app without explicit legal admission.

  3. **ChatGPT side-by-side copy/paste — recommended no-API first slice.** Add
     a provider-neutral `Prepare External AI Request` action that freezes a
     bounded stable-ID JSON request, includes an exact translation instruction
     and copies it through an explicit user action. The user opens ChatGPT and
     arranges it beside Taption with iPad multitasking, pastes the request,
     copies the result and returns it through a visible `UIPasteControl` or
     document importer. Taption cannot force ChatGPT into a chosen split-window
     position, read its result in the background or depend on an undocumented
     `chatgpt://` URL. The imported JSON must pass schema, cue ID/count/order,
     source revision and content-bound checks, then show a diff/proposal before
     one explicit Apply. Clipboard content should be local-only when supported,
     expire promptly and be clearable; no clipboard polling or surprise read.

  4. **Shortcuts/App Intents — optional assisted automation only.** Expose two
     Taption App Intents: one returns the frozen request text and one accepts a
     result for validation and preview. A user-authored Shortcut may place a
     compatible ChatGPT action between them only when the installed ChatGPT
     version publicly exposes an input-and-result action that can be inspected
     at runtime. No official developer contract for a ChatGPT iPad URL scheme,
     share result callback or App Intent was found in this review, so Taption
     must not ship a silent dependency on it. Without such an action, Shortcuts
     may prepare/copy/open instructions but the user must paste and return the
     answer. Do not use Accessibility/UI scripting, screen scraping, browser
     cookies, clipboard polling or private URL schemes. Fully unattended
     translation remains Route 1 or Route 2.

  **Shared clean result contract.** All four routes build the same immutable
  provider-neutral request from current non-gap source cues and return one
  `SubtitleTranslationProposal`. The proposal contains request/generation ID,
  source revision, provider/model provenance, source/target BCP-47 tags and
  translated text keyed by existing stable cue ID. It cannot carry altered
  timing, ordering, speaker, avatar, style or project metadata. Missing,
  duplicate, extra, reordered, malformed, stale or cancelled results reject
  with zero mutation. Preview and explicit Apply publish through the existing
  coordinator, track builder and store as one accepted translation track and
  one durability transaction; canonical subtitles remain unchanged.

  **Priority and expected owner/allowlist.** P0 defines provider-neutral state,
  coordinator/runtime, consent and persistence boundaries in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and registers the owner in
  `docs/project_reference/CODEMAP.md`. P1 implements the AI Settings/provider
  registry contract. P2 implements the Taption-managed backend/proxy adapter
  for OpenAI/Gemini without a client-held raw key. P3 admits and benchmarks a
  separately downloaded local Edge LLM, while keeping Apple Foundation Models
  as a distinct availability-gated provider. P4 may add manual interchange,
  App Intents and the `CG8P4M2Q7V` Mac-companion route as later transports;
  they are not the first execution path selected by `AI8T4M2Q7V`. Likely owners are the current
  `Core/Common/SubtitleTranslation/` contract/store, a new UI-free provider
  runtime under `Core/Release/Translation/`, the current Auto Translation
  coordinator/tab bridge, one dedicated consent/settings owner, localization
  catalog files and focused tests. `ContentViewModel` remains a composition
  bridge and must not own credentials, provider sessions, model downloads,
  prompt state, jobs or caches. Exact paths require a fresh CODEMAP allowlist
  before implementation.

  **Focused tests and evidence gates.** Use a shared conformance suite for
  exact cue identity/count/order, source-revision stale rejection, malformed or
  adversarial output, cancellation, batch limits, multi-language sequencing,
  no timing/metadata mutation, preview/apply parity, one accepted publication,
  save/reopen/SRT/video-presentation parity and privacy-safe diagnostics. API
  tests use a local fake transport and prove zero embedded key and zero upload
  before consent; live service, billing/retention and network failures remain
  separate opt-in evidence. Edge tests cover unsupported language/device,
  model absence/download/checksum/delete, memory warning, thermal state and a
  sealed quality/latency corpus. Manual/Shortcuts tests
  cover clipboard permission-safe controls, round-trip JSON, app interruption,
  no ChatGPT installation/action, explicit Apply and accessibility/Dynamic
  Type. Simulator, external-service and output-file evidence are reported
  separately.

  **Research sources.** OpenAI documents Responses/Structured Outputs and
  warns that API keys must not be exposed in client-side code; its API data
  controls describe default abuse-monitoring retention and opt-in training.
  Apple documents in-app Translation, Foundation Models availability/language
  checks, the model context boundary, user-managed iPad windowing,
  `UIApplication` URL opening, privacy-aware paste controls and App Intents.
  MLX Swift is an Apple `ml-explore` MIT project; every downloaded model remains
  subject to its own exact license and artifact audit. Sources:
  [OpenAI Responses](https://developers.openai.com/api/reference/cli/resources/beta/subresources/responses),
  [OpenAI API-key safety](https://platform.openai.com/docs/api-reference/backward-compatibility),
  [OpenAI API data controls](https://platform.openai.com/docs/models/default-usage-policies-by-endpoint),
  [Gemini API-key security](https://ai.google.dev/gemini-api/docs/api-key),
  [Firebase AI Logic for Apple clients](https://firebase.google.com/docs/ai-logic),
  [Apple Translation](https://developer.apple.com/documentation/translation),
  [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel),
  [Apple Foundation Models languages](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models),
  [Apple model context](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window),
  [Apple iPad windowing](https://support.apple.com/en-ie/125309),
  [Apple paste controls](https://developer.apple.com/documentation/uikit/uipastecontrol),
  [Apple App Intents](https://developer.apple.com/documentation/appintents/app-intents),
  [MLX Swift](https://github.com/ml-explore/mlx-swift),
  [Qwen3-1.7B artifact](https://huggingface.co/Qwen/Qwen3-1.7B), and
  [TranslateGemma overview](https://blog.google/innovation-and-ai/technology/developers-tools/translategemma/).

  **Confirmed owner decisions.** The first implementation must cover both
  on-device AI routes rather than selecting only one: Apple's Foundation
  Models runtime and a separately downloaded Edge LLM remain distinct,
  selectable providers. External subtitle transfer is approved once when each
  provider is connected, not silently per run. Manual ChatGPT interchange uses
  stable-cue-ID JSON, tries the system share surface first and falls back to
  side-by-side instructions when no compatible handoff exists. Taption App
  Intents may connect a compatible public ChatGPT Shortcut action when one is
  discoverable, with manual copy/paste as the required fallback. Every imported
  or generated translation is a proposal and reaches the document only after
  the user reviews a preview and taps Apply.

  The centralized connection and availability surface is tracked separately as
  `AI8S4M2Q7V` below. The credential transport is confirmed as a Taption-managed
  backend/proxy for OpenAI and Gemini: both providers' production guidance says
  not to expose raw provider keys in a mobile client. OpenAI requires the secret
  to remain in a server or key-management service; Google's supported Swift
  client route is Firebase AI Logic with its proxy, managed service identity
  and enforced App Check rather than a raw Gemini key stored in the app.
  Keychain storage protects a key at rest but cannot keep it secret while the
  client uses it. Model artifact, download size, cellular policy and the
  minimum device/OS matrix are
  selected during the Edge-model admission step, not inferred here.

  **Explicit exclusions under the confirmed transport.** No raw
  provider API key in the production app; no ChatGPT subscription or
  identity login presented as API entitlement; no forced split-window layout;
  no ChatGPT UI/WebView embedding, cookie/session scraping, private URL scheme,
  Accessibility automation or background clipboard reading; no automatic
  application of unvalidated model output; no media/audio/voice upload; no
  canonical subtitle mutation; no duplicated translation store/export system;
  and no unlicensed or unbenchmarked model artifact.

  **Execution status (2026-09-02).** A provider-neutral immutable
  `SubtitleTranslationProposal` and fail-closed validator now bind request,
  generation, source revision, stable cue IDs/order and target metadata.
  OpenAI/Gemini transport, backend credentials, downloaded local model,
  consent UI, preview/apply integration and external-service evidence do not
  exist, so no provider is advertised as connected and this item remains open.

- [ ] `AI8S4M2Q7V` Add a dedicated **AI Settings** category to the existing
  Settings popup as the single user-facing place to inspect and manage local
  LLM, ChatGPT/OpenAI, Gemini and future approved AI-service availability. This
  request fixes the UI placement only and joins `AI8R4M2Q7V` and
  `CG8P4M2Q7V`; it does not authorize a provider runtime, credential transport,
  model download, external subtitle transfer, build or Git operation.

  **Cause.** Taption currently exposes AI-dependent capabilities from their
  individual feature surfaces, while ChatGPT is shown as not configured and a
  local LLM remains unavailable pending admission. There is no centralized,
  capability-aware connection state where the user can distinguish an offline
  Apple runtime, a downloaded local model, a manual ChatGPT interchange, a Mac
  companion, or an approved OpenAI/Gemini remote transport. Treating those
  routes as one generic connected toggle would misrepresent availability,
  privacy, billing and device requirements.

  **Clean solution and priority.** P0 first defines the AI-settings state,
  coordinator, runtime and secret/model persistence owners in
  `FEATURE_BOUNDARIES.md` and registers them in `CODEMAP.md`. P1 adds a
  localized `AI` category immediately after `Voice` in
  `EditorSettingsPopupView`, using the existing Settings cards, section labels,
  controls and footer. The page presents an
  extensible provider registry with separate capability and state rows:
  Apple Foundation Models, downloaded local LLM, ChatGPT/OpenAI, Gemini, and
  later approved providers. Each row reports only truthful states such as
  available, model required, download in progress, connected, consent required,
  unavailable or error; it offers only actions supported by that provider,
  including model install/delete, connect/disconnect, consent review and a
  connection test. P2 wires an approved local runtime; P3 wires an approved
  remote or companion transport. Feature screens continue to select only
  providers that declare the required capability, rather than assuming one
  global provider can perform translation, proofreading and future tasks.

  **Expected owner and allowlist.** Start with
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift`, a
  narrowly owned AI-settings extension under the same Settings owner, the
  provider-neutral AI state/runtime owner admitted by P0,
  `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`,
  `Language/screens/settings.json` and generated localization resources.
  `ios/Taption/UI/Release/EditorCanvasView+Popups.swift` may only bridge the
  admitted coordinator. Reuse the existing translation/proofreading stores and
  providers; do not put provider jobs, credentials, model lifecycle or caches
  in `ContentViewModel`. Derive an exact path allowlist from the live CODEMAP
  before implementation.

  **Focused tests and evidence gates.** Lock exact category order and compact
  overflow behavior, stable accessibility IDs, Dynamic Type and VoiceOver
  order, truthful provider/capability states, connect/disconnect and model
  lifecycle transitions, cancellation and stale generation rejection, secret
  redaction, zero subtitle/media/audio/voice transfer before explicit consent,
  persistence migration, offline relaunch and no provider state leaking between
  projects or accounts. Use fake transports for source tests. Report Simulator
  layout, external-service connectivity and billing/privacy evidence as
  separate gates.

  **Confirmed owner decisions.** AI Settings is an independent top-level
  category placed immediately after Voice. It owns one global default provider
  plus explicit per-capability overrides, so translation, proofreading and
  training may resolve different providers. OpenAI and Gemini use a
  Taption-managed backend/proxy; the production app never accepts raw provider
  keys. A local LLM may therefore be ready for proofreading while unavailable
  for translation, and every row must expose that capability-specific truth
  instead of one misleading master switch.

  **Explicit exclusions.** No raw OpenAI or Gemini API-key field in the iOS
  production app; no ChatGPT subscription/login presented as inference access;
  no embedded provider WebView, cookie/session scraping or private URL scheme;
  no unapproved model artifact; no silent upload; no automatic application of
  AI output; and no duplicate translation, proofreading, model or persistence
  owner.

  **Execution status (2026-09-02).** Settings now includes the fixed top-level
  AI category with read-only provider/capability rows and the fixed inner tabs
  `Providers`, `Subtitle Learning`, `Correction Notes`. English/Korean copy is
  catalog-owned. Connection, credential, model download, provider selection,
  consent, billing and runtime state are still absent; the registry truthfully
  reports unavailable/not admitted and this item remains open.

# ChatGPT-plan Codex connection review for iPad

> Group ID: `GR28AI0003` · queue order: 05

- [ ] `CG8P4M2Q7V` Add a supported, privacy-explicit path for the currently
  inactive ChatGPT subtitle-translation provider without using a manually
  supplied OpenAI API key. This entry is review and design only. It does not
  authorize implementation, a branch, a commit, a push, transport deployment
  or enabling the current disabled provider.

  **Verified desktop reference.** The reviewed
  `/Users/u_mo_c/Downloads/ai_subtitle_studio` checkout does not embed the
  ChatGPT website, copy browser cookies or call its OpenAI API adapter for the
  subscription route. `core/llm/codex_provider.py` finds an installed official
  Codex executable and launches `codex exec` with `--ephemeral`, a read-only
  sandbox, an isolated temporary working directory and JSON output/schema
  controls. Prompt text is written to standard input, the result is parsed from
  a temporary JSON file and the directory is removed after the run. The empty
  API-key route in `core/llm/openai_provider.py` delegates to that provider.
  Authentication is inherited from a prior `codex login` on the Mac; the
  reviewed machine reports `Logged in using ChatGPT`. This is still an OpenAI
  cloud request and sends the supplied subtitle text to OpenAI.

  **Cause and iPad constraint.** Taption already has an inactive `.openAI`
  provider identity, immutable source-revision-bound translation requests,
  translated-track persistence and stale-result rejection, but no approved
  remote provider or credential/transport boundary. An iPad app cannot launch
  the Mac Codex CLI or read its locally stored login credentials. OpenAI's
  current public `Sign in with ChatGPT` contract gives participating third-party
  apps identity information only; it is not a model-inference entitlement.
  The Apple Intelligence ChatGPT extension is a user-facing Siri/Writing Tools
  integration and does not expose a public structured batch-translation API to
  Taption. Do not reverse-engineer either flow, copy Codex credentials, scrape
  ChatGPT in `WKWebView` or label an identity-only login as model access.

  **Recommended non-API architecture.** Treat the following as separately
  approved stages and integrate transport ownership with `PIRE827B02` P4
  instead of creating a second generic agent gateway:

  1. P0: obtain OpenAI terms/legal and App Review confirmation for using a
     user-owned, ChatGPT-authenticated Codex CLI as a local companion service.
     Define state, coordinator, runtime, pairing, transport and transient-data
     ownership in `FEATURE_BOUNDARIES.md` and register them in `CODEMAP.md`.
     The shipping iPad app must remain fully useful through Apple Translation
     when no Mac is paired.
  2. P1: ship a separately owned Mac companion. The owner signs into the
     official Codex client on that Mac; Taption never receives, copies or stores
     an OpenAI access token, refresh token, API key, browser cookie or Codex
     credential file. The iPad discovers only the user's companion over the
     local network with Bonjour, requests local-network permission, pairs by an
     explicit one-time code or QR challenge and pins mutually authenticated
     session keys. Pairing, revocation and companion availability must remain
     visible in Settings.
  3. P2: send one bounded immutable translation job containing request ID,
     source revision, stable cue IDs, source/target language tags, output style
     and only the subtitle text the user explicitly approves. The Mac runs one
     ephemeral, read-only Codex task in an empty temporary directory and
     returns strict schema-validated JSON keyed by the original cue IDs. It
     must not invent or alter timing, order, speaker, avatar, style or project
     metadata. The iPad rejects missing, duplicate, extra, stale or malformed
     results with zero partial publication.
  4. P3: feed an accepted result through the existing
     `AutoCaptionTranslationCoordinator`, `SubtitleTranslationTrackBuilder`
     and track-store/export owners. Canonical source subtitles remain
     unchanged; cancellation, save/reopen, preview and SRT export retain the
     existing contracts. Mac unavailable, CLI missing, not logged in, quota,
     timeout, local-network denial and pairing failure are explicit states with
     Apple Translation fallback.
  5. An iPad-only non-API fallback may export a bounded request document to the
     ChatGPT app/share sheet and import a strict result document after the user
     returns. Treat this as manual interchange, not a connected provider, and
     do not promise automatic response delivery or background completion.

  **Expected future owner/allowlist.** Before source edits, limit P0 to
  `docs/project_reference/FEATURE_BOUNDARIES.md` and
  `docs/project_reference/CODEMAP.md`. A later approved iOS implementation may
  add a UI-free translation transport/request protocol under the existing
  translation owner, a narrow app coordinator adapter, the current Translation
  provider/settings surfaces, localization catalog entries, app privacy/local
  network declarations and focused tests. The Mac companion is a separate
  target or repository with its own lifecycle, signing, distribution and test
  owner; it is not an executable bundled into the iPad app. Any general edit
  proposal or document mutation remains owned by the staged `PIRE827B02`
  command/proposal/receipt boundary.

  **Focused tests and evidence gates.** Prove zero API key, browser cookie,
  copied OpenAI token and copied Codex credential in source, app storage, logs
  and built artifacts; explicit pairing/revocation; rejection of unpaired,
  replayed, tampered and stale messages; protected local transport; exact cue
  count/ID/order and strict JSON schema; no timing/metadata mutation; per-run
  consent and zero media/audio/voice transfer; bounded text/job size, timeout,
  cancellation, memory and thermal behavior; temporary-file deletion; CLI
  missing/login/quota/offline fallback; source-revision cancellation; and
  translation-track save/reopen/preview/SRT parity. Keep source tests, OpenAI
  terms approval and App Review acceptance as separate evidence gates.

  **Explicit exclusions.** No direct OpenAI API integration; no embedded
  ChatGPT web UI, cookie/session scraping or private URL scheme; no copying or
  exporting Codex credentials to iPad; no public Internet relay or server; no
  media/audio upload; no automatic application of model output; no canonical
  subtitle mutation; no broad `PIRE827B02` implementation; and no provider
  enablement before the terms, privacy, pairing and failure-path gates pass.

# Rebuild Subtitle Learning as AI Settings tabs with truthful LoRA and DL training

> Group ID: `GR28AI0003` · queue order: 05

- [ ] `AL8R4M2Q7V` Move Subtitle Learning out of the standalone popup and into
  the top-level Settings `AI` category tracked by `AI8S4M2Q7V`. Present
  `Providers`, `Subtitle Learning` and `Correction Notes` as sibling tabs,
  embed Correction Notes in the tab surface instead of opening a separate
  navigation popup, add an explicit language-admission action and a per-language
  `Train` action, and replace the current one-document training action with a
  guided video/subtitle dataset picker that supports Photos albums. This is a
  queued architecture/UI/model request only. Do not edit source, package/model
  artifacts, localization, persistence, build, branch, commit or push until the
  owner approves the batch with `ㄱㄱ` or `전체 진행`.

  **Live cause analysis.** `EditorSettingsPopupView.SettingsCategory` currently
  exposes only Control, Display, Speech and System; Subtitle Learning is routed
  from System to its own `SubtitleLearningHostView`. That host owns a
  `NavigationStack`, toggles `showsCorrectionNote`, and opens
  `WordCorrectionNoteEditorView` through `navigationDestination`, so Learning
  and Correction Notes do not behave as peer tabs. The learning screen already
  renders a `Train` button for its automatically assembled language rows, but
  it has no `Add Language` action or dataset picker and can train only from the
  currently open project's captions when the language matches.

  The current name also overstates the implementation. `trainLora` calls
  `SubtitlePolicyValidation.fitAndValidate`, whose
  `SubtitlePackagingPolicyFitter` fits robust percentiles for caption length,
  duration, CPS and line count. Its source explicitly describes this as an
  on-device stand-in for neural distillation; it is useful deterministic style
  policy fitting, but it is not LoRA. The existing DL path is a bundled
  proprietary boundary/timing MLP used for inference. The user-facing training
  action does not update that model. A visual move alone would therefore keep a
  misleading learning contract and cannot satisfy this request.

  **Approved direction and replacement boundary.** A new versioned learning
  boundary may replace the old public behavior and persistence contract; no
  legacy artifact decode or behavioral compatibility is required. The app must
  still avoid silently deleting old user files during upgrade: archive or
  ignore them until an explicit Reset/Remove action, without loading them into
  the new runtime. Before source edits, define separate feature-owned state,
  coordinator, runtime, dataset store and artifact store contracts in
  `FEATURE_BOUNDARIES.md` and register them in `CODEMAP.md`. `ContentViewModel`
  may provide immutable current-project snapshots and apply a reviewed proposal,
  but must not own the training state machine, media import, jobs, caches or
  artifacts.

  **Truthful learning artifact model.** Do not expose one generic LoRA/DL
  switch. Give every admitted language independent, inspectable artifacts:

  1. `Correction Knowledge` owns authored correction-note rules plus accepted
     and rejected correction examples. Rules remain deterministic; an LLM may
     propose a correction or a structured rule, but the owner reviews it before
     the note or canonical subtitles change.
  2. `Subtitle Style Policy` is the current robust statistical fit for CPS,
     duration, characters and line preferences. Rename it instead of calling it
     LoRA, preserve its deterministic validation, and version its source-media
     IDs, language, sample count and fit metrics.
  3. `Boundary and Timing Model` is a supervised lightweight model over aligned
     video/audio/subtitle evidence. Candidate inputs include word timestamps,
     punctuation and syntax, VAD pauses, speaker changes, shot/cut proximity,
     caption length and frame-native duration. Its output remains a proposal;
     exact FPS/frame clamping, overlap rules and canonical timeline ownership
     stay in the existing deterministic engine.
  4. `LLM Adapter` is an optional real LoRA/PEFT artifact for text correction,
     rewrite and line-break proposals. It must name its exact base model, system
     model version, adapter revision, license, training environment and
     compatible runtime. It must not claim to learn video timing merely because
     its examples contain subtitle text.

  **Research findings and admissible use.** Keep the following primary sources
  and their access date/revision/license notes in a canonical research matrix
  under `.agents/skills/taption-speech-ai/references/` when this request is
  approved; `temp.md` remains the queue, not the long-term research archive.

  - [LoRA](https://arxiv.org/abs/2106.09685) freezes the base model and trains
    injected low-rank matrices. [QLoRA](https://arxiv.org/abs/2305.14314) adds
    4-bit quantization, double quantization and paged optimizers to reduce
    training memory. These terms may be used only when Taption actually trains
    compatible adapters rather than a percentile policy.
  - Apple's MIT-licensed
    [MLX LoRA/QLoRA example](https://github.com/ml-explore/mlx-examples/blob/main/lora/README.md)
    provides a Mac/Linux Python-style reference for adapter training and warns
    that model size, sequence length, batch size and trained-layer count drive
    memory. Do not vendor the example or infer that it is an iPad training API;
    audit the selected base model's separate license and redistribution terms.
  - Apple's
    [Foundation Models adapter toolkit](https://developer.apple.com/apple-intelligence/foundation-models-adapter/)
    uses LoRA but currently requires an Apple-silicon Mac with at least 32 GB
    memory or a Linux GPU machine, Python 3.11+, a model-version-specific
    adapter, toolkit terms and a deployment entitlement. The current 26.0.0
    toolkit is documented as incompatible with OS 27 and later. Treat it as a
    version-pinned Mac/build-pipeline option, not an on-iPad Train button, and
    recheck the official compatibility table at implementation time.
  - Apple's [Core ML model personalization](https://developer.apple.com/documentation/coreml/model-personalization)
    and [MLUpdateTask](https://developer.apple.com/documentation/coreml/mlupdatetask/)
    support updating an explicitly updatable compiled model with labeled data
    on device. This is the candidate for a small boundary classifier only after
    architecture support, energy/memory, cancellation, saved-model integrity
    and output parity are proven; it does not make arbitrary LLM LoRA training
    available on iPad.
  - Subtitle research supports keeping policy, segmentation and timing
    measurements distinct. [MuST-Cinema](https://aclanthology.org/2020.lrec-1.460/)
    preserves subtitle-break annotations; [multimodal automatic segmentation](https://aclanthology.org/2022.aacl-short.59/)
    uses audio and text together; [neural subtitle segmentation](https://aclanthology.org/2021.eacl-main.248/)
    treats break insertion as a tagging problem; and
    [Direct Speech Translation for Automatic Subtitling](https://aclanthology.org/2023.tacl-1.77/)
    shows that text, segmentation and timestamps form one evaluation problem
    even when a direct model predicts them jointly.
  - Evaluate text, segmentation and timing rather than reporting only training
    loss. [SubER](https://aclanthology.org/2022.iwslt-1.1/) measures all three,
    while [Sigma](https://aclanthology.org/2022.lrec-1.328/) isolates subtitle
    boundary quality. Taption-specific gates additionally need boundary F1,
    frame error, CPS/CPL violation rates, unchanged source FPS, and exact
    save/reopen/player/export frame truth.
  - Apple's [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker)
    supports user-selected image/video assets and multiple selection. Selection
    results are transferable placeholders and an iCloud asset load may fail
    offline. Use it for album video selection; select SRT/VTT/FCPXML or a
    Taption project through the Files importer because the Photos library is not
    a subtitle-file store.

  **Settings and popup redesign.** Extend the existing Settings category list
  with the localized top-level `AI` tab from `AI8S4M2Q7V`, and make that surface
  the single route for AI providers and learning. Inside it use one shared
  Settings segmented/tab control in the fixed order `Providers`, `Subtitle
  Learning`, `Correction Notes`. Remove the learning host's nested
  `NavigationStack`, correction-note chevron card, separate popup destination
  and redundant close/back path. Keep tab state local to the Settings session
  and preserve unsaved correction-note drafts across tab switches until the
  parent Cancel/Apply decision.

  Reuse `SettingsPopupCard`, `SettingsPopupSectionLabel`, shared value chrome,
  toggles and footer action buttons through TaptionThemeKit adapters. The title
  and tabs stay at the top, scrollable content owns the middle, and the common
  footer owns Cancel/Apply; language-row `Train`, provider Connect/Test and
  destructive Remove/Reset actions stay in their relevant cards. Do not add a
  second floating footer, system Form/List, raw palette literals or a standalone
  prominent button. Compact iPhone scrolls without clipping; regular iPad keeps
  stable card widths and action alignment. Dynamic Type, VoiceOver tab order,
  keyboard focus, Escape/scrim dismissal and light/dark/custom theme parity are
  part of this UI contract.

  **Language and training wizard.** `Add Language` opens the app's authored
  language catalog and creates a stable BCP-47 language entry only after
  confirmation. Every admitted language gets a localized `Train` button even
  when no current-project captions match. Tapping it opens an in-surface wizard:

  1. Explain what can be learned and select Style Policy, Boundary/Timing, or
     an available LLM Adapter capability. Unsupported choices explain the exact
     missing runtime instead of silently falling back.
  2. Choose `Current Project`, `Files`, or `Photos Album`. Photos selects one or
     more videos; Files selects video/subtitle pairs or Taption projects. For an
     album video, immediately request the matching subtitle/project file from
     Files unless a validated Taption project association already exists.
  3. Validate language, media readability, exact FPS/timebase, subtitle parse,
     cue order, start/end bounds, duplicate sources, ground-truth eligibility,
     sample count, available storage and iCloud download state before enabling
     Start. An auto-generated subtitle that has not been reviewed must be
     labeled weak data, not ground truth.
  4. Show a privacy/storage summary and obtain explicit consent before any
     external transfer. Default processing extracts bounded local features and
     does not retain an extra raw-media copy. Security-scoped access, temporary
     downloads and cancellation cleanup have feature-owned lifetimes.
  5. Split train/validation/test by source video or project, never random cue
     rows from the same video, then show sample counts, rejected-data reasons,
     progress, cancellation and thermal/memory pause states.
  6. Compare the candidate with the active artifact on a held-out set. Activate
     only after validation passes; keep one atomic artifact replacement and a
     reversible Remove/Reset action. Training never edits canonical subtitle
     text, timing, speaker, style or project data.

  **AI and LLM integration.** Reuse the provider/capability registry from
  `AI8S4M2Q7V`; do not create a second provider model. Providers declare
  correction proposal, structured-rule proposal, segmentation proposal,
  adapter training/import and local/remote execution capabilities separately.
  Apple Foundation Models, a downloaded local LLM, ChatGPT/OpenAI and Gemini
  may assist only through an approved capability and transport. A reviewed LLM
  result carries source revision and stable cue IDs and reaches the correction
  note or document through explicit Preview/Apply. No provider receives video,
  subtitle, voice or correction-note data without the provider-specific consent
  already required by AI Settings; raw OpenAI/Gemini keys remain forbidden in
  the production iOS app.

  **State, persistence and provenance.** Introduce versioned feature values
  equivalent to `SubtitleLearningFeatureState`, `SubtitleTrainingDataset`,
  `SubtitleTrainingJob`, `SubtitleLearningArtifactDescriptor` and
  `SubtitleLearningEvaluation`, with a coordinator enforcing generation,
  cancellation and stale-source rejection. Persist only admitted language IDs,
  correction rules/examples, bounded dataset provenance/bookmarks or extracted
  features, artifact hashes/signatures, base-model/toolkit/OS compatibility,
  metrics and activation state. Never persist provider secrets, raw model
  prompts containing hidden project data, or unbounded copied media. A failed,
  interrupted or incompatible job leaves the active artifact unchanged.

  **Initial owner and allowlist.** Phase 0 is documentation and research only:
  `docs/project_reference/FEATURE_BOUNDARIES.md`,
  `docs/project_reference/CODEMAP.md` and the speech-AI research matrix. Phase 1
  integrates `AI8S4M2Q7V` through
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift` and its
  existing Settings extensions, then narrowly edits
  `ios/Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift`,
  `SubtitleLearningView.swift`, `WordCorrectionNoteEditorView.swift` and their
  view models. Phase 2 admits a dedicated feature-owned dataset picker,
  coordinator/runtime and stores under the existing SubtitleLearning owners;
  ContentViewModel bridges current-project snapshots only. Phase 3 may replace
  `Core/Common/SubtitleLearning` policy artifacts and
  `Packages/TaptionSubtitlePolicy` model schemas only after a separate exact
  package allowlist and license/artifact review. Localization is limited to
  `Language/screens/settings.json`, `Language/screens/subtitles.json`,
  AppUIStrings owners and generated catalog outputs. Stop before adding an
  external training backend, Mac companion, new model artifact or package
  dependency without its own approval.

  **Focused tests and evidence.** Pin Settings category and inner-tab order,
  absence of the old correction-note navigation route, tab draft retention,
  shared component/button layout, compact/regular scroll, Dynamic Type,
  VoiceOver and localization. Test Add Language duplicate/unsupported/removal
  states and Train availability. Dataset tests cover current project, Files,
  album video plus Files subtitle pairing, iCloud unavailable/cancel/retry,
  malformed/out-of-range cues, mixed FPS, duplicate assets, weak-ground-truth
  labeling, security-scoped cleanup and zero external transfer without consent.
  Job tests cover stale generation, cancellation, memory/thermal interruption,
  atomic artifact activation, failed-update rollback, deletion and relaunch.
  Model tests use media-disjoint holdout sets and report style-policy parity,
  boundary F1, frame error, CPS/CPL, SubER/Sigma where applicable, package
  provenance and exact preview/save/reopen/export truth. Simulator layout,
  device training/runtime and external provider evidence remain separate gates;
  no XCUITest runs without separate approval.

  **Confirmed owner decisions.** Actual LLM LoRA training uses an
  Apple-silicon Mac companion/build pipeline; the iPad selects and validates
  data, submits or imports the bounded job/artifact, and runs only an admitted
  compatible result. The first releasable feature must include all three
  artifact families together: Style Policy, Boundary/Timing and LLM Adapter.
  Internal implementation may still proceed in dependency order, but do not
  ship a menu that presents the batch as complete while one family is absent.

  Training sources include Current Project, Files, and Photos Album video with
  its matching subtitle selected from Files. Processing remains local by
  default; every job that needs an approved external trainer requires explicit
  per-job consent and a precise transfer summary. On the first launch of the
  replacement feature, delete legacy learning policy/artifact files instead of
  decoding or migrating them. Resolve and test the exact legacy file allowlist
  before deletion; canonical projects, source video, source subtitles and
  unrelated user data are outside that deletion authority. The Settings `AI`
  surface uses the fixed inner-tab order `Providers`, `Subtitle Learning`,
  `Correction Notes`.

  **Execution status (2026-09-02).** The standalone route is removed and the
  three fixed AI tabs share one parent-owned Correction Notes draft across tab
  changes. Apply commits atomically, failed save keeps the draft open, Cancel
  restores the baseline, and blank correction input is rejected without
  clearing the entered fields. The existing per-language training surface is
  embedded, but language admission, dataset picker, Photos/Files pairing, Mac
  trainer, all three artifact families, artifact lifecycle and physical-device
  layout/VoiceOver remain open.

# Rebuild Touch Widget Help as 12fps Obsidian Gold gesture animations

> Group ID: `GR28UIUX05` · queue order: 06

- [ ] `WH8R4M2Q7V` Replace the text-only Touch Widget, Playback Menu and
  Special Buttons help with a complete, current UX guide built from actual
  Taption screens rendered in the **Obsidian Gold** theme. Add generated finger
  and hand contact illustrations through ChatGPT image generation so every tap,
  hold, drag, swipe, pinch and multi-finger action is visually unambiguous, and
  animate each action as a continuous `12 fps` sequence. This request updates
  help content, animation presentation and assets only; it does not authorize a
  widget behavior or layout change.

  **Current-state cause analysis.** The context-help owner already defines the
  `help-touch-widget` topic with ten ordered slides and stable image names for
  ordinary scrub, zoom controls, precise scrub, shuttle, two-finger gestures,
  tap chords, Subtitle Split, keyboard-preserving scrub, Playback Menu and
  Special Buttons. None of the ten declared `help_touch_widget_*` imagesets is
  currently present in `ios/Taption/Assets.xcassets`, so
  `HelpScreenView.resolvedSlideImageName` intentionally renders every card as
  text-only. The current Special Buttons slide explains placement generically
  but does not enumerate the behavior, precondition, disabled state or terminal
  result of all sixteen live `SpecialButtonCatalog` actions. Several Playback
  Menu and touch gestures are grouped into one paragraph even though tap,
  long-press, directional, detent, cancellation and release behavior differ.
  Therefore adding decorative screenshots alone would preserve incomplete or
  stale instructions.

  **UX inventory before capture.** Build one mechanical coverage matrix from
  the current interaction owners, not from the existing prose. For every Touch
  Widget gesture, Playback Menu control and all sixteen Special Buttons, record
  its visible icon/glyph, required editor state, finger count, tap/hold/drag
  sequence, direction or detent, immediate visual/haptic feedback, release or
  confirmation result, cancellation path, unavailable state, accessibility
  action and any iPad/iPhone difference. Read behavior from the packaged
  interaction policies, `TrackpadSpecialTouchAreaView.swift`, Playback Menu
  presentation/routing, `SpecialButtonCatalog.swift`,
  `SpecialButtonActionDispatcher.swift` and their focused tests. Do not infer
  an action from its icon or preserve outdated help copy when current runtime
  and tests disagree.

  **Capture and illustration workflow.** Use a dedicated non-private sample
  project with enough clips, subtitles, gaps and transitions to expose every
  state. Select Obsidian Gold explicitly, then capture each required state from
  the connected physical iPad in landscape orientation and record exact app
  version/build/SHA, device, OS and source screenshot path under
  `ios/Reports/WH8R4M2Q7V/`. Generate one consistent transparent, clean 3D-
  illustrated hand set with the built-in ChatGPT image-generation path: one-
  finger tap/hold, horizontal and vertical drag, two-finger pinch/spread/swipe/
  double-tap and three-finger tap. Use those as transparent overlay sprites,
  then deterministically render intermediate hand positions, contact rings and
  motion arrows at exactly `12 fps` over the untouched actual-app background.
  Capture real UI state keyframes when a control changes state; do not ask the
  image model to invent the pressed/result state. Do not ask the image model to
  redraw the full app screen, invent controls, generate labels or alter
  Obsidian Gold colors; a pixel-diff outside the declared overlay/state mask
  must remain zero.

  **Help authoring and animation contract.** Keep every animation frame free of
  localized prose so one visual can serve every language. Put action name,
  exact steps, feedback, result, cancellation and limitations in the normal
  Help slide text, with authored English source and reviewed Korean through
  `Language/screens/help.json` and the generated localization pipeline. Create
  one slide for every individual UX action, including each of the sixteen
  Special Button actions; do not group multiple actions into one replacement
  slide. Each slide owns one actual-app base/keyframe set plus a bounded 12fps
  hand/contact/motion sequence whose duration follows the real gesture and is
  clamped to `1...3 seconds`. With Reduce Motion disabled, the sequence starts
  when its slide becomes visible and repeats continuously while it remains
  visible; offscreen or background slides stop consuming animation resources.
  With Reduce Motion enabled, show the stable start/result presentation without
  autoplay and run one complete sequence only after the user taps it, ending on
  the result frame; another tap replays from the start. Retain stable frames for
  loading failure, backgrounding and accessibility snapshots. Retain
  stable slide IDs where one existing slide already maps one-to-one to the
  action, and add deterministic IDs/orders for every split or missing action.
  The same sequence must render in both the full Help screen and the `?`
  context popup without clipping, illegible fingers, hidden controls or more
  than one offscreen animation consuming resources.

  **Expected owner/allowlist.** Help content and final assets belong to
  `Language/screens/help.json`, generated
  `ios/Taption/Resources/LanguageCatalog.json` and shipping
  `Localizable.strings`, plus narrowly named static app-capture/keyframe and
  transparent hand/overlay assets under `ios/Taption/Assets.xcassets`. Animation
  metadata and rendering stay inside the existing Help owner: extend
  `Core/Common/Help/HelpContent.swift`,
  `UI/Release/Components/Help/HelpScreenView.swift` and, if the current shared
  renderer cannot remain narrow, add one dedicated
  `UI/Release/Components/Help/HelpGestureAnimationView.swift`. Reuse that view
  from `ContextHelpPopupView.swift`; do not add separate full-Help and popup
  playback engines. Choose a compact frame/transform representation that stores
  the actual app background once instead of shipping twelve duplicated full-
  screen screenshots per second. Touch Widget, Playback Menu, Special Button
  catalog/dispatcher, settings, project and timeline owners are inspection-only
  unless a separately numbered behavior defect is found and approved.

  **Focused tests and evidence.** Extend Help content tests so every matrix
  action maps to at least one stable slide and every declared screenshot asset
  exists in the built bundle. Pin unique slide IDs/orders, English/Korean text,
  no missing or orphan assets, all sixteen Special Button identities, and the
  absence of generated text inside visual assets. Add a deterministic clock
  test proving exactly twelve distinct presentation steps per second for every
  `1...3 second` action, terminal-frame reachability, continuous looping while
  visible, deterministic restart after visibility changes, offscreen/background
  pause, one active decoder and bounded decoded memory. With Reduce Motion on,
  prove zero autoplay, stable start/result frames, exactly one full sequence per
  tap and a final stopped result frame. Verify
  the full Help screen and context popup at regular iPad and compact iPhone
  sizes, Dynamic Type, VoiceOver order, Obsidian Gold contrast, scroll
  reachability and aspect fit. Separately inspect every final frame at full
  pixel resolution, prove the underlying app capture is unchanged outside the
  hand/arrow/UI-state mask. A source string, generated hand, animation or
  screenshot alone does not prove the live gesture.

  **Confirmed owner decisions.** Limit coverage to the existing Touch Widget,
  Playback Menu and Special Buttons help topic. Capture the connected physical
  iPad in landscape orientation, create one slide per UX action, use a clean 3D
  illustrated hand, and place no words inside the image. Animate every action
  at exactly `12 fps` for its natural `1...3 second` duration. While visible,
  continuously repeat the sequence. When Reduce Motion is enabled, present the
  start/result still state and play once only on tap, stopping on the result;
  another tap replays it. These decisions complete the WH interview.

  **Execution status (2026-09-02).** A deterministic `12 fps`, `1...3 second`
  TimelineView/Canvas baseline and three generated no-text hand assets are
  applied for the ten existing Touch Widget slides, including Reduce Motion
  one-shot behavior and visible/background pause. One-slide-per-every-action
  coverage, physical Obsidian Gold captures, full Help/context-popup layout,
  VoiceOver order, output-pixel inspection, decoder/memory proof and owner-
  finger observation remain open.

# Rebuild the theme gallery and save named user themes with a zoomable app preview

> Group ID: `GR28UIUX05` · queue order: 06

- [ ] `TH8R4M2Q7V` Give every built-in theme an evocative product name, add
  three original Dark, three White and three dark-upper Split palettes, lay out every
  theme tile at equal width across the Settings menu, add a zoomable full-app
  preview to the right side of the custom color editor, and let the owner name
  and save multiple custom palettes in a `My Themes` row at the bottom. The
  source-side catalog, localization, persistence, gallery-token and active-delete
  replacement work is now applied; this item remains open for full component
  preview reuse and physical interaction/rendering/VoiceOver evidence.

- [ ] `TH0309S001` Fix the severe slowdown after selecting Display > Custom
  Theme without changing the established theme UI or palette output.

  **Current source diagnosis.** The custom-only path reconstructs and fully
  validates a copied 37-theme catalog whenever `EditorInterfaceSettings.palette`
  creates `EditorChromePalette`: `addingCustomPalette` resolves the complete
  custom definition, appends it to all 36 bundled definitions, initializes a
  new catalog and runs whole-catalog validation. `palette` is a computed value
  consumed repeatedly across the SwiftUI editor tree, so ordinary body updates
  and palette property reads can repeat this custom-only O(catalog) work; built-in
  themes bypass it. This is the leading source-backed cause, while an Instruments
  comparison is still required before a final runtime verdict.

  **Proposed fix.** Resolve and validate the immutable custom definition once
  per custom-palette signature, then let `EditorChromePalette` read that stable
  resolved definition directly instead of rebuilding the bundled catalog on
  each palette construction. Keep the cache bounded to the active signature,
  thread-safe and invalidated synchronously when the selected/draft custom
  palette changes. Do not cache SwiftUI `Color`, change the 36-theme catalog,
  alter role resolution, persistence, preview behavior or any UI geometry.

  **Proof gates.** Add a focused construction-count/performance regression test
  showing repeated reads of one custom signature resolve once and a changed
  signature resolves again; retain ThemeKit validation, palette parity and
  settings round-trip suites. Compare built-in versus custom theme switching
  and idle editor updates with Instruments/signposts on the same revision, then
  verify physical iPad/iPhone touch, render p95, memory and thermal behavior.

  **Execution status (2026-09-03).** The app adapter now keeps one locked
  custom-definition cache, replaces it synchronously when the complete palette
  or its base definition changes, and stores the resolved definition directly
  in each `EditorChromePalette`. This removes both repeated 37-theme catalog
  reconstruction/validation while preserving
  the existing transport-mode color policy. A focused deterministic test covers
  same-palette reuse, changed-palette replacement and resolved accent parity.
  ThemeKit custom-palette tests pass `8 / 8`, the focused app tests pass `3 / 3`
  on the dedicated iOS 26.5 simulator, both changed Swift files parse and
  `git diff --check` passes. The passing result bundle is
  `ios/Reports/TH0309S001-custom-theme-r3.xcresult`; same-revision Instruments
  and physical-device performance evidence remain open.

  **Live state and cause analysis.** The bundled ThemeKit catalog now owns 36
  complete 108-role palettes: 12 Dark, 12 White and 12 Split. The nine added
  palettes use stable raw IDs and the approved English/Korean product names;
  every Split palette retains an explicit dark-upper/light-lower arrangement.
  The Settings picker now renders each family and `My Themes` as equal-cell
  responsive grids using ThemeKit spacing/card tokens and the shared 44-point
  touch floor, with localized names and appearance badges on every tile.

  Custom editing now persists the bounded versioned user-theme catalog with
  stable UUID/name/order entries, duplicate/rename/edit/delete operations and
  a read-only zoomable preview. Deleting the active personal theme opens an
  explicit built-in or remaining-user-theme replacement choice before the
  catalog delete is committed. The remaining preview gap is reuse of the real
  full app components instead of the representative scene.

  **Brand-reference boundary.** Use famous interfaces only to study general
  color relationships, hierarchy and restraint; independently author all
  Taption names, values and UI. Do not use a company name as a theme name, copy
  a logo/typeface/layout, advertise affiliation, or reproduce a protected
  signature color or exact brand palette.

  - Tiffany states that Tiffany Blue and the Tiffany Blue Box are trademarks
    and that its exclusive Pantone `1837 Blue` is not publicly available:
    [official history](https://press.tiffany.com/our-story/tiffany-blue/).
    Reference the general high-chroma cool accent plus clean neutral pairing,
    never the proprietary hue or Tiffany name.
  - McDonald's documents the red-and-white restaurant, yellow Golden Arches and
    later red field:
    [official history](https://corporate.mcdonalds.com/corpmcd/our-company/who-we-are/our-history.html).
    Reference only the warm red/gold energy and strong figure-ground contrast.
  - Chanel's current J12 material describes deliberately monochromatic black,
    white and blue expressions:
    [official product story](https://www.chanel.com/us/watches/the-j12-watch/).
    Reference restrained neutral hierarchy, not Chanel trade dress.
  - Microsoft's current Fluent guidance uses layered neutral surfaces and
    sparse, contrast-adjusted accent colors:
    [Color in Windows](https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/color).
    Reference semantic layering and multicolor balance rather than Microsoft
    logo values.
  - Every original combination must pass Apple's documented contrast guidance
    and be distinguishable without color alone:
    [Apple accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility/)
    and [WCAG 2.2 contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum).

  Record the official URLs, access date, reference relationship, forbidden
  exact assets/values and the final original palette hashes in a small
  `taption-localize-ui` skill reference when implementation is approved. This
  provenance is not permission to copy a branded color system.

  **Proposed final display-name set.** Keep every existing persisted enum/raw
  ID and project value unchanged; rename localized labels only. English remains
  the shipping source and Korean receives authored names. The proposed set is:

  1. `blue`: `Gilded Eclipse` / `황금 일식`
  2. `orange`: `Citrus Voltage` / `시트러스 전류`
  3. `green`: `Emerald Carnival` / `에메랄드 축제`
  4. `yellow`: `Glacier Sunrise` / `빙하의 일출`
  5. `violet-noir`: `Mint Foundry` / `민트 주조소`
  6. `arctic-blue`: `Ivory Compass` / `상아빛 나침반`
  7. `rose-paper`: `Orchid Letter` / `난초빛 편지`
  8. `sage-studio`: `Garden Atelier` / `정원의 작업실`
  9. `warm-sand`: `Navy Porcelain` / `남빛 도자기`
  10. `lavender-fog`: `Bluebell Parchment` / `초롱꽃 양피지`
  11. `aurora-contrast`: `Gilded Horizon` / `황금 지평선`
  12. `fluorescent-split`: `Lime Lantern` / `라임 등불`
  13. `neon-split`: `Ultraviolet Tide` / `자외선 파도`
  14. `mono-contrast`: `Mint Monolith` / `민트 기념비`
  15. `cobalt-split`: `Cobalt Bazaar` / `코발트 시장`
  16. `watercolor-split`: `Rainwashed Clay` / `비에 씻긴 흙빛`
  17. `amber-shield-light`: `Saffron Hearth` / `사프란 화롯불`
  18. `amber-shield-dark`: `Crimson Ember` / `진홍 불씨`
  19. `blueprint-dark`: `Architect's Night` / `건축가의 밤`
  20. `electric-lime-dark`: `Electric Grove` / `전류의 숲`
  21. `neon-pulse-dark`: `Neon Nebula` / `네온 성운`
  22. `pastel-mono-light`: `Silver Paper` / `은빛 종이`
  23. `hanji-warm-light`: `Hanji Afterglow` / `한지의 잔광`
  24. `forest-canopy-light`: `Canopy Morning` / `숲의 아침`
  25. `moonlit-sea-split`: `Moonlit Fjord` / `달빛 피오르`
  26. `pastel-sky-split`: `Glass Harbor` / `유리빛 항구`
  27. `desert-sun-split`: `Desert Sun` / `사막의 태양`
  28. new Dark: `Velvet Signal` / `벨벳 신호`
  29. new Dark: `Copper Nocturne` / `구리빛 야상곡`
  30. new Dark: `Evergreen Cinema` / `상록의 극장`
  31. new White: `Porcelain Arcade` / `도자기 회랑`
  32. new White: `Mint Ledger` / `민트 장부`
  33. new White: `Apricot Gallery` / `살구빛 화랑`
  34. new dark-upper Split: `Midnight Mosaic` / `자정의 모자이크`
  35. new dark-upper Split: `Eclipse Garden` / `일식의 정원`
  36. new dark-upper Split: `Graphite Lagoon` / `흑연빛 석호`

  Do not rename existing raw IDs merely to match these labels; cache identity,
  project decode and existing saved settings continue to resolve the same
  palette. New palettes receive stable neutral IDs such as
  `velvet-signal-dark`, `copper-nocturne-dark`, `evergreen-cinema-dark`,
  `porcelain-arcade-light`, `mint-ledger-light`, `apricot-gallery-light`,
  `midnight-mosaic-split`, `eclipse-garden-split` and
  `graphite-lagoon-split`.

  **Nine original palette directions.** The exact 108-role tables are authored
  and contrast-validated during implementation; these anchors define the
  intended relationships and are deliberately different from both the current
  catalog and the referenced brands:

  - `Velvet Signal` uses plum-black app/panel surfaces near `#161218` and
    `#211A22`, warm ivory ink, burnt-coral `#D86F45`, jade-mint `#78C9B9` and
    muted brass `#D8B45C`. It is the new Dark palette.
  - `Copper Nocturne` uses petrol-black surfaces near `#101820` and `#18242B`,
    pale ivory ink, copper `#C77949`, alpine blue `#6CA6C1` and pistachio
    `#A8C77B`. It is the second new Dark palette.
  - `Evergreen Cinema` uses near-black evergreen surfaces near `#0D1713` and
    `#15231D`, parchment ink, raspberry `#D95B7A`, amber `#D9A441` and powder
    blue `#7AAFC7`. It is the third new Dark palette.
  - `Porcelain Arcade` uses warm porcelain surfaces near `#F7F2E8` and
    `#FFF9EF`, charcoal-brown ink, berry lacquer `#A33E54`, deep jade `#2F7F78`
    and ochre `#C58A2B`. It is the new White palette.
  - `Mint Ledger` uses quiet mint-paper surfaces near `#EEF6F0` and `#F8FBF6`,
    deep gray-green ink, indigo `#5862A6`, persimmon `#C65E42` and moss
    `#678B54`. It is the second new White palette.
  - `Apricot Gallery` uses pale apricot surfaces near `#FBEEE2` and `#FFF7EF`,
    cocoa ink, ultramarine `#3559A8`, terracotta `#C96E4C` and plum `#8C4F7D`.
    It is the third new White palette.
  - `Midnight Mosaic` uses graphite-indigo upper surfaces near `#171A21` and
    `#222631`, a cloud-mint lower direct-control surface near `#E8EFEA`, and
    separate dark/light-safe lagoon, clay-coral and wisteria accents anchored
    near `#4FB7A7`, `#E47B54` and `#B59AD9`. Its explicit arrangement is
    `darkUpperLightLower`.
  - `Eclipse Garden` uses olive-black upper surfaces near `#171A14` and
    `#23261C`, a pale lilac lower surface near `#F1E9F3`, and dark/light-safe
    marigold `#D3A22D`, indigo `#6F79B8` and rose `#C4677F` anchors. Its
    explicit arrangement is `darkUpperLightLower`.
  - `Graphite Lagoon` uses graphite upper surfaces near `#161B1D` and
    `#232B2E`, a pale aqua lower surface near `#E4F1EE`, and dark/light-safe
    lagoon `#2E8F88`, tangerine `#D97745` and plum `#80639A` anchors. Its
    explicit arrangement is `darkUpperLightLower`.

  Generate every semantic leaf from an authored role matrix, not a blind hue
  rotation. Destructive, warning, information, waveform, speaker, playhead,
  clip/subtitle/silence and boundary states must retain their meanings and stay
  distinct. Reject any new theme whose full signature, preview triplet or
  functional-role signature collides with one of the existing 27 or another
  new palette.

  **Full-width theme gallery.** Replace the trailing fixed-swatch rows with a
  responsive equal-cell grid using ThemeKit semantic responsive tokens. Show
  localized `Dark`, `White`, `Split` and `My Themes` headings; every built-in
  tile shows its two-surface preview, signature accent, appearance badge and
  localized name. Regular iPad uses equal flexible columns across the entire
  card; compact iPhone reduces the column count and scrolls vertically. Pad an
  incomplete final row with non-accessible layout placeholders so visible tiles
  retain the same width and left/right edges instead of bunching to one side.
  Preserve a minimum 44-point hit target, selected outline, VoiceOver group/name
  and logical row-major order.

  `My Themes` is always the last gallery section. It contains saved user-theme
  tiles followed by one `New Theme` tile. Selecting a user theme behaves exactly
  like a built-in selection. Editing, duplicating, renaming and deleting are
  secondary tile actions; deleting the active theme requires confirmation and
  an explicit replacement. Do not mix user themes into the bundled catalog or
  mutate its signed definitions.

  **Custom editor and zoomable preview.** On regular iPad, make the custom
  editor a two-pane Settings surface: scrollable semantic color controls on the
  left and a pinned full-app preview on the right. The preview reuses real app
  components and semantic theme adapters over an immutable read-only editor
  snapshot; it must include the player chrome, subtitle editor, timeline,
  waveform, touch controls, selected/disabled/destructive/warning states and a
  representative popup. Do not duplicate those colors or build a second visual
  system in the preview.

  Route the draft palette only into the preview environment while editing.
  Every valid color input updates visible preview state synchronously, but does
  not mutate global settings, the project, Undo or the saved catalog. Support
  pinch zoom, two-finger pan, `Fit`, `100%`, zoom-in and zoom-out actions with a
  bounded transient scale; expose the current percentage to VoiceOver. Cancel
  restores the exact entry snapshot. Compact iPhone uses the same preview in a
  full-width upper card or dedicated preview sheet because a forced right pane
  would make the controls unusable.

  **Named user-theme persistence.** Replace the single-theme document with an
  atomic versioned user-theme catalog owned by the existing settings store.
  Each entry has a stable UUID, trimmed user-authored name, complete validated
  `EditorThemeCustomPalette`, created/modified metadata and deterministic order.
  `Save as Theme` presents a localized name field, validates blank/control/
  overlong input, writes one catalog transaction, selects the new theme and
  dismisses only after readback succeeds. Editing an existing theme updates
  that stable entry; `Save as New` creates another UUID.

  Migrate the current valid single custom palette once into the collection as
  `My Theme`; corrupt data remains fail-closed and archived evidence must not be
  overwritten during recovery. A project using a user theme persists the
  exact resolved palette snapshot as well as the optional user-theme ID so it
  renders identically on another device even when that personal catalog entry
  is absent. It may then offer `Save to My Themes`; it must not silently import
  the entire personal catalog into a project or iCloud. Theme names do not
  participate in render-cache identity; palette signatures do.

  **Owner and initial allowlist.** Extend the existing Editor theme boundary in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and `CODEMAP.md` before changing
  persistence. Package ownership begins with
  `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json`,
  `EditorThemePaletteCatalog.swift`, `EditorThemeCustomPalette.swift` and their
  package tests. App ownership begins with
  `ios/Taption/UX/Common/EditorChromePalette.swift`,
  `EditorInterfaceSettings.swift`, `EditorThemePaletteCatalog.swift`,
  `ios/Taption/Core/Common/Utilities/EditorInterfaceUserSettingsStore.swift`,
  `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift` and
  `EditorSettingsPopupView+Release.swift`, plus one app-owned read-only theme
  preview scene under the Settings owner. Project portability may require the
  existing `TaptionProjectUserSettingsAsset` owner; stop for an exact project
  allowlist before editing it. User-visible names/actions use `AppUIStrings`,
  `Language/screens/settings.json` and generated localization only.

  **Focused proof and evidence gates.** Expand package tests from 27 to 36
  stable palettes and pin all IDs, family counts, split polarity, 108-role
  completeness, unique signatures, semantic-role distance and text/graphic
  contrast in both relevant polarities. App tests pin all English/Korean names,
  unchanged old raw-ID decode, full-width equal tile geometry, stable row-major
  accessibility, My Themes last, preview component/token reuse, synchronous
  draft visibility, zoom/pan bounds and Cancel isolation. Persistence tests
  cover one-theme migration, multiple create/rename/edit/duplicate/delete,
  duplicate names, atomic-write failure, corrupt-entry isolation, selected-theme
  readback, factory reset, project embed/reopen and another-device fallback.
  Then run focused theme/settings tests, a serialized generic iOS build and
  regular-iPad/compact-iPhone Simulator checks for all 36 tiles, right-side
  preview fidelity, contrast, Dynamic Type and VoiceOver layout.

  **Confirmed owner decisions.** Add nine built-ins total: three Dark, three
  White and three Split palettes, with every new Split palette explicitly using
  a dark upper surface and light lower surface. Apply the complete 36-name
  English/Korean set above, while keeping all existing raw IDs stable. The
  custom editor previews an immutable read-only snapshot of the current editor
  and fills unavailable states with the complete representative demo fallback.
  The personal catalog stores at most 24 themes and reports the limit before a
  new draft begins. When a case-insensitive normalized name already exists,
  present `Replace` and `Save as Copy`; replacement preserves the existing
  theme UUID, while a copy receives a new UUID and deterministic suffix.

  **Current evidence state.** `TH32RUN06` passes the focused AppUI localization,
  editor palette and user-theme persistence suites at 42/42; `TH32RUN03` passes
  the 36-theme catalog suite at 13/13; and the ThemeKit package suite passes
  25/25. The installed `00.01.80 (182)` candidate predates these source changes,
  so no physical PASS is inferred from its earlier install/readback.

  The current source additionally reuses real editor components in the
  read-only preview and preserves an embedded custom-theme snapshot when the
  external catalog is corrupt, while hiding preview-only controls from
  VoiceOver. Physical zoom/pan/gallery interaction, visual fidelity, contrast,
  Dynamic Type and VoiceOver readback remain open.

# Clean-room Taption Agent Editing Command Layer review

> Group ID: `GR28ARCH07` · queue order: 07

- [ ] `PIRE827B02` Continue a staged, clean-room command layer through which
  Taption UI, keyboard actions, internal automation and a future agent can call
  the existing edit owners without mutating `ContentViewModel` state or model
  arrays directly. P0/P1 are now source-complete; P2-P4 remain separately
  gated and no external integration is authorized.

  **Source and license boundary.** The product reference is
  <https://github.com/pireel/pireel> at reviewed commit
  `55da90073b7c74bd53bcb94235bf358b71d916e1`. Its core
  editor/engine/frames/kit/UI repository is AGPL-3.0-only. Do not copy,
  translate, vendor, import, depend on or derive Taption source, types, schemas,
  prompts, tests or assets from that repository. Only general product behavior
  observed publicly may inform an independently authored Taption design. Keep
  an independent-design/provenance record, and require legal review plus
  separate owner approval before any direct AGPL adoption or server coupling.

  **Cause analysis.** Taption already owns frame-exact canonical timeline
  state, stable-ID editing, immutable snapshot/render plans, canonical
  Transcript plus derived caption tracks, one-release Undo/save transactions
  and preview/export parity. It does not yet define a separate typed
  command/proposal/receipt/revision boundary for AI or external automation.
  Direct mutation through `ContentViewModel` or internal arrays would bypass
  stale-state rejection, atomic application, bounded execution, honest change
  reporting and the existing Undo/save owners.

  **Clean-room staged solution and priority.** Treat the stages below as gated
  work, not one implementation batch:

  1. P0: define the feature's state, coordinator, runtime and persistence
     ownership in `FEATURE_BOUNDARIES.md` and register the owner/test map in
     `CODEMAP.md`. Define UI-free typed command, read-only snapshot,
     generation/document revision, dry-run proposal and change-receipt
     contracts before adding executable behavior.
  2. P1: expose a generation/revision-stamped read-only state snapshot and a
     zero-mutation dry-run that returns affected, created, removed and shifted
     stable IDs, exact frame ranges, no-op state and explicit rejection reason.
  3. P2: apply an accepted proposal only through the existing edit bridges as
     one bounded atomic transaction, one Undo entry and one save transaction.
     Reject stale, locked or unsupported work fail-closed with no partial
     mutation.
  4. P3: at the same resulting document revision, locally render or capture
     selected frames and a short sequence for visual verification without
     changing canonical project state.
  5. P4: consider MCP, App Intents or a Mac companion transport only after a
     separate owner approval. Do not begin with a Pireel-style HTTP or browser
     bridge inside the iOS app.

  **Execution status (2026-09-03).** `TaptionCoreEngine 01.24.01` now owns the
  UI-free generation/revision-stamped snapshot, bounded deterministic dry-run,
  proposal and receipt contracts. It rejects stale/cancelled work, operation/
  repetition/clip budgets, direct or indirect locked-clip changes, partial
  engine failure and tampered proposal/receipt identity. Cancellation is checked
  again after the final command, acceptance independently rechecks locked-clip
  immutability, and deleting the final clip yields a valid revision-stable empty
  follow-up. The focused Swift Testing run is `16/16 PASS` and the complete
  `TaptionCoreEngine 01.24.01` package run is `235/235 PASS`. App-side P2 atomic
  Apply, one
  Undo/save transaction, save/reopen/export parity, local visual proof and every
  P3/P4 transport remain unimplemented.

  Bound every proposal by operation count, vectorized batch size, repeated
  inspection of the same frame, elapsed time, memory, thermal state and
  cancellation. Media, subtitle and voice data remain local by default; no
  external provider or transport may receive them without explicit consent.

  **Expected future owner/allowlist.** P0 is documentation-only and is limited
  to `docs/project_reference/FEATURE_BOUNDARIES.md` and
  `docs/project_reference/CODEMAP.md`. After a separate implementation
  approval, the allowlist must name one new UI-free command-contract owner in
  `ios/Packages/TaptionCoreEngine/`, one app coordinator/runtime adapter under
  `ios/Taption/Core/Engine/`, and only the existing operation-specific edit
  bridges required by the first supported commands. `ContentViewModel` may
  compose those owners but must not own their state machine, cache, job
  lifecycle or persistence. Proposal and receipt state is transient by
  default; any persisted audit or transport is a separate owner expansion.
  Existing frame models, stable-ID NLE, render/export snapshots,
  `TranscriptSnapshotStore`, derived caption tracks, Undo/save and
  preview/export parity remain canonical and must be reused through adapters,
  not replaced or duplicated. P4 transport files are explicitly outside this
  initial allowlist.

  **Focused tests and evidence gates.** Add pure contract tests for exact-frame
  command validation, snapshot generation/revision identity, stale-revision
  zero mutation, locked/unsupported atomic rejection, deterministic dry-run,
  dry-run/apply receipt equality, stable-ID and frame-range receipts, no-op and
  failure reasons, operation/batch/repetition budgets, cancellation, memory and
  thermal termination. App integration tests must prove one Undo restores the
  complete proposal, one save transaction, save/reopen/export parity, and
  local visual proof bound to the resulting revision. Add repository and built
  artifact checks proving zero Pireel/AGPL source, artifact, import or
  dependency, plus privacy tests proving zero media/subtitle/voice upload
  without consent. Keep source, Simulator, physical-device and transport
  evidence as separate gates; move any future physical-only gate to `test.md`
  only when that implementation is separately approved.

  **Explicit exclusions for remaining stages.** No P2-P4 implementation in
  this batch; no new
  timeline, stable-ID, Transcript, render, export, Undo or save domain; no
  direct internal-array mutation; no persisted agent state by default; no
  Pireel code/schema/prompt/test/asset reuse; no AGPL dependency or server
  coupling; no in-app HTTP/browser bridge; no MCP, App Intents, Mac companion
  or remote-provider transport; and no upload without explicit consent and
  separate approval.

# Inventory every package and library, then modularize by feature ownership

> Group ID: `GR28ARCH07` · queue order: 07

- [ ] `PL8R4M2Q7V` Keep Detailed Version complete for both Packages and
  Libraries, and reorganize suitable app-owned logic into cohesive modules so
  features can be maintained as bounded units. This is an architecture/UI
  queue item only. Do not move source, create a package/library, change the
  Xcode project, build, branch, commit or push until the owner approves phased
  execution with `ㄱㄱ` or `전체 진행`.

  **Current state and cause analysis.** Detailed Version now renders the fixed
  hierarchy `App Information -> Packages -> Libraries -> Build/Test Only` from
  `HelpVersionCatalog`. After the Phase 3.1 extraction, the mechanically
  reconciled catalog contains `31` entries: `14` shipping packages, `10`
  libraries and `7` nonshipping
  build/test packages. Linked Xcode products, local manifests and binary/native
  runtime declarations are checked bidirectionally; missing, duplicate and
  stale rows fail the generator, and a source-only package such as
  `TaptionCutAnalysisKit` or `TaptionSpeechServerCore` is rejected if linked to
  the shipping app. This completes Detailed Version Phase 1. The larger
  feature-owned modularization and libfvad boundary remain unimplemented, so
  this architecture item stays open.

  The app already has useful package boundaries, but substantial pure logic is
  still spread across broad app folders. The largest safe opportunity is not
  one package per function: it is to group stable DTOs, algorithms and codecs
  that have one dependency direction and their own focused tests. SwiftUI,
  `ContentViewModel`, live player objects, localization, user interaction,
  security-scoped URLs and app persistence transactions must remain app-owned
  adapters. Excessively small packages would increase build time, API surface,
  version coordination and dependency cycles without creating a real feature
  boundary.

  **Detailed Version solution.** Keep exactly one canonical inventory entry for
  every component that ships in the app binary or its embedded resources.
  Generate Packages from Xcode-linked local/remote Swift package products, not
  merely every workspace pin. Generate Libraries from declared binary targets,
  bundled XCFrameworks/C targets and independently versioned native runtimes.
  Give each entry a stable component ID, display name, version, kind, source
  owner and shipping scope; reject missing, duplicate, unversioned and stale
  entries at build/check time. In particular, distinguish a SwiftPM wrapper
  from the binary library it carries without presenting the source-only and
  release-runtime Cut Analysis variants as duplicate products. Keep alphabetical
  child ordering, full selectable version values, compact scrolling, group
  accessibility and visible failure rows. Also show build/test-only tools in
  separately labelled nonshipping subsections so they cannot be mistaken for
  customer runtime dependencies. Do not expose file paths, hashes that are not
  already release metadata or licenses as version values.

  **Best new Swift package candidate — `TaptionProjectFormatKit`.** Extract only
  pure project/interchange schema, DTO, validation, deterministic migration and
  encoding/decoding logic from AISS sidecars, FCPXML and Luma interchange. Use
  internal targets such as ProjectSchema and Interchange under one package,
  with a small stable facade product. Keep filesystem coordination, autosave,
  security-scoped URLs, Photos, project-browser state, document publication and
  Undo/save transactions in the app. This gives project round-trip logic one
  independently testable owner without creating a second project model.

  **Second new package candidate — `TaptionMediaIngestKit`.** Group the pure
  codec capability model, route planner, compatibility inspection, metadata
  DTOs, transcode configuration and cache-key policy now split between
  `Core/Codecs` and `Core/Release/Media`. Keep `AVPlayer`, Photos delivery,
  security scopes, UI progress and project replacement in app adapters. Depend
  on the existing codec wrapper packages instead of copying dav1d/WebM code or
  combining independently licensed binaries into one artifact.

  **Conditional package candidate — `TaptionDiagnosticsKit`.** Package only the
  privacy mask, bounded trace/event schemas, clocks, ring-buffer policy and
  redacted bug-report manifest when at least two independent surfaces consume
  them. Leave MetricKit registration, OSLog wiring, MessageUI, device runners,
  current-session storage and UI consent in the app. Do not create this module
  merely to move files; first prove that it removes duplicated diagnostics
  contracts and does not add work to 240-Hz interaction paths.

  **Best new native/runtime library candidate — `TaptionVADRuntime`.** Move the
  vendored libfvad C sources and their narrow Swift/C bridge out of the app
  target into one versioned SwiftPM C target or sealed XCFramework with its
  license, source pin and contract tests. This creates a real ABI/license
  boundary and lets Detailed Version list the runtime from its own version
  owner. Choose source target versus sealed binary only after measuring build
  cost, symbols and device parity; do not maintain both as simultaneously
  shipping implementations.

  **Existing packages to expand before creating more packages.**

  1. `TaptionCoreEngine`: move additional UI-free frame math, timeline
     projection, NLE and subtitle-edit policies behind internal targets
     (`FrameCore`, `NLECore`, `SubtitleEditingCore`, `TimelinePresentationCore`)
     while retaining one compatibility facade. App model conversion and
     publication stay outside. Do not keep growing one 47-file target or break
     the frozen public/binary API without an explicit versioned migration.
  2. `TaptionSubtitlePolicy`: absorb pure learning/lint/resolution/fitting
     values and algorithms that depend only on Foundation and package DTOs.
     Keep Foundation Models, `UITextChecker`, filesystem stores, localization
     and main-actor training/runtime coordination in the app.
  3. `TaptionSpeechPolicy`: absorb deterministic VAD mapping, Whisper selection,
     diarization assembly and model-slot policies where they are runtime-free.
     Keep Apple Speech, AVFoundation capture, FluidAudio/CoreML execution,
     downloads and model lifecycle in app-owned runtimes.
  4. `TaptionVideoOutputKit`: move remaining app-independent export plans,
     codec/profile decisions, FCPXML transition DTOs and thermal scheduling
     into the existing package. Keep menus, localized errors, Photos/Files,
     project snapshot conversion, progress and cleanup in the app.
  5. `TaptionAvatarPolicy`: add pure prefix, sheet, border-shape and animation
     selection policies when they share the existing avatar DTOs. Keep image
     decoding, disk/cache access, picker UI and project asset transactions in
     the app.
  6. `TaptionThemeKit` and `TaptionBottomMenuKit`: keep their current focused
     boundaries. Add only reusable semantic tokens or menu policies actually
     consumed by more than one screen; never move exact timeline geometry,
     localized copy, SwiftUI popup state or feature execution into them.

  **Existing libraries/runtime wrappers to repair, not merge.** Keep dav1d,
  libvpx, libwebm, Opus, WebRTC APM, TaptionWaveformRuntime and codec/runtime
  XCFrameworks independently versioned because their ABI, license and update
  cadence differ. Wrap WebRTC APM and the proposed VAD runtime with explicit
  package products and lock/version validation. Make
  `TaptionCutAnalysisRuntime` the release wrapper and
  `TaptionCutAnalysisKit` the carried binary identity, while the source package
  remains a nonshipping build/evaluation owner; enforce one runtime route and
  one row per identity/kind. Do not form a large “all native libraries” binary,
  because one library update would then force unrelated rebuild, license and
  rollback boundaries.

  **Do not package.** Keep feature SwiftUI views/coordinators, popup routing,
  `ContentViewModel` bridges, player/layer ownership, device-resource managers,
  app localization, settings stores, project transaction coordinators and
  security-scoped delivery in their current app feature owners. Small helpers
  used by only one owner stay next to that owner. A new module must satisfy at
  least three of these tests: cohesive domain, one-way dependency graph,
  multiple consumers, independent test/version lifecycle, or native
  ABI/license boundary.

  **Phased implementation and initial allowlist.** Phase 0 is a read-only
  dependency graph and cycle report plus a component registry contract in
  `docs/project_reference/FEATURE_BOUNDARIES.md` and routing changes in
  `docs/project_reference/CODEMAP.md`; no source moves. Phase 1 makes Detailed
  Version inventory mechanically complete through
  `ios/Scripts/build_dependency_version_catalog.py`,
  `ios/Taption/Resources/DependencyVersions.json`,
  `ios/Taption/Core/Common/Help/HelpContent.swift`,
  `ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`, and focused
  Help/catalog tests. Phase 2 may restructure existing package targets without
  changing app behavior. Phase 3 creates at most one approved new package at a
  time, starting with ProjectFormatKit. Phase 4 considers a native VAD runtime
  only after source/binary and license decisions. Every phase gets its own
  closed path allowlist; do not combine this architecture program with an
  unrelated feature fix or release candidate.

  **Focused tests and gates.** Add a generator test that compares Xcode-linked
  shipping products, local manifests, binary targets, ThirdParty source pins
  and the emitted catalog bidirectionally. Pin exact group order, stable IDs,
  kind classification, unique rows, sorted names, version owners, failure
  placement and absence of build/test-only false advertising. Each package
  needs pure package tests, public/import-boundary tests, dependency-cycle and
  forbidden-framework checks, app adapter parity and save/reopen/export parity
  where applicable. Run package and focused app tests before a serialized
  generic iOS build.

  **Confirmed owner decisions.** Detailed Version shows customer-app shipping
  packages/libraries and build/test tools, with the latter isolated in clearly
  labelled nonshipping subsections. Modularize one reviewed module per phase,
  starting with `TaptionProjectFormatKit`. Move libfvad first into one SwiftPM
  C source target; consider a sealed XCFramework only after a later
  reproducible-build and ABI review.

  **Current Phase 1, Phase 3.1 and Phase 4 evidence (2026-09-02).** Generator tests pass
  `8 / 8`, catalog readback reports exactly `31` entries, Help/localization
  checks pass, and the focused Help suite passed all `23` tests in the prior
  changed-source admission. `TaptionProjectFormatKit 01.00.00` now owns the
  Foundation-only asset-manifest and project-browser metadata DTOs while app
  aliases preserve the existing names and file-I/O transaction owners. Its
  package suite passes `6 / 6`, including direct decode of the legacy persisted
  JSON contract; dependency catalog/graph suites pass `13 / 13`; and the app
  writer, rename/duplicate and package-boundary XCTest selection passes
  `18 / 18`. `TaptionVADRuntime 01.00.00` now owns the unchanged pinned
  libfvad payload and its narrow native detector facade; the app retains audio
  conversion, framing, segment assembly, project and UI ownership. The package
  suite passes `5 / 5`, the real libfvad trainer-compile suite passes `6 / 6`,
  dependency catalog/graph suites pass `13 / 13`, and the selected app VAD and
  speaker suites pass `55 / 55` (`xcresult`: 76 passed, 1 skipped, 0 failed).
  The final combined release-checkpoint, project-format, VAD/speaker and
  continued-analysis proof selection passes `82 / 82` (`xcresult`: 103 passed,
  1 environment skip, 0 failed).
  The generated graph contains `36` nodes and `55` edges with zero cycles or
  inventory issues. The rendered iPad hierarchy, future package extractions
  and physical accessibility/readability remain separate gates, so the parent
  architecture item stays open.

# Full-surface button and feature QE matrix

> Group ID: `GR28OPS006` · queue order: 08

- [ ] `QE8A4M2Q7V` Build and execute an exhaustive, mechanically tracked QE
  matrix for every shipping Taption button, menu action and user-reachable
  feature. Use the regular iPad as the complete execution surface and run only
  compact-layout, availability and behavior differences on iPhone. This is a
  test-and-repair program, not permission to redesign UI or change product
  behavior. `RG8R4M2Q7V` authorizes this existing matrix, exact-candidate
  device admission, safe cleanup and the already-defined TestFlight delivery
  sequence; it does not broaden any feature owner or convert manual visual,
  owner-finger, output-pixel, VoiceOver or thermal gates into XCUITest PASS.

  **Cause analysis and coverage contract**

  1. Existing XCUITest files cover important flows, but there is no single
     release-bound inventory proving that every currently reachable action was
     discovered, executed and matched to an expected state/output. A green
     smoke test therefore cannot establish full-app QE coverage.
  2. Generate the inventory from current app-owned menu/action catalogs,
     accessibility identifiers and conditional feature routes, then reconcile
     it against the rendered iPad hierarchy. Every inventory row must name the
     entry screen, control identifier, prerequisites, action, immediate visible
     result, durable/output result when applicable, cleanup and device scope.
     Hidden, disabled and unavailable controls require an explicit expected
     reason; they are not silently counted as PASS.
  3. Cover launch/home/project create-open-rename-duplicate-delete, media and
     subtitle import, player/fullscreen/canvas, timeline/clip/subtitle editing,
     Undo/Redo, waveform/VAD/Cut Analysis, Auto Caption/STT/speaker, style/font/
     avatar, translation/learning/proofreading, settings/theme/cache/help,
     save/reopen, SRT/FCPXML/video/subtitle-video export, Files/Photos/share/mail
     routes, cancellation, interruption, error recovery and accessibility
     reachability. Deterministic cases own acceptance; randomized interaction
     may supplement them but cannot replace a named case.

  **Implementation and repair workflow**

  1. Reuse and extend `ios/TaptionUITests/`; add one test-only QE catalog or
     suite only if the current named tests cannot provide a one-to-one case
     inventory. Reuse canonical device runners, disposable projects and
     fixtures. Add a production accessibility identifier only when a specific
     action is otherwise unreachable, through that control's existing owner;
     do not add test-only product behavior, hidden bypasses or arbitrary waits.
  2. Each case must fail closed on missing prerequisites, zero executed tests,
     stale app identity, unavailable UI, unexpected alert, timeout, crash,
     wrong frame/state/output, failed readback or cleanup failure. Capture the
     exact candidate version/build/SHA, device/OS, xcresult counts, screenshots
     or recording, app log, console log, crash report and created-output
     readback appropriate to that case.
  3. On failure, preserve the failing row, reproduce and classify it, identify
     the smallest CODEMAP owner/allowlist, add the nearest focused non-UI test,
     implement only that repair, then rerun the exact failed XCUITest and its
     affected category. Do not weaken an assertion, skip the action or accept a
     screenshot-only result to make the case green.
  4. Delete each passing case row from this `temp.md` item immediately after its
     exact-candidate evidence is stored under `ios/Reports/`. Keep failed,
     blocked and not-run rows with their first unproved gate. Delete this
     heading when no automated case remains.

  **Initial case groups**

  - [ ] App shell, Home, project lifecycle and destructive disposable-data flows.
  - [ ] Media/subtitle import, permission denial/recovery and missing-media relink.
  - [ ] Player, fullscreen, canvas, timeline, clip and subtitle edit controls.
  - [ ] Auto Caption, VAD, Cut Analysis, speaker, voice and AI/model lifecycle.
  - [ ] Subtitle style, fonts, avatars, translation, learning and proofreading.
  - [ ] Settings, custom theme, cache/storage, Help and accessibility actions.
  - [ ] Save/reopen, Undo/Redo and exact project/frame persistence.
  - [ ] SRT/FCPXML/video exports plus real Files, Photos, share and mail effects.
  - [ ] Compact-iPhone differences, cancellation, interruption and recovery.

  **Current source-manifest evidence (2026-09-02).** The fail-closed generator
  reads `484` rows, classifies `234` actionable rows and maps `53` rows to
  named XCUITest selectors after the standalone Subtitle Learning route was
  removed. Its 12 deterministic Python tests pass and manifest validation is
  `PASS`; overall/group reconciliation remain `OPEN`, rendered iPad hierarchy
  is `UNVERIFIED`, and physical execution is `NOT_RUN`. No case group is
  deleted from this queue.

# Clean main and device delivery

> Group ID: `GR28OPS006` · queue order: 08

- [ ] `ALL92RUN01` Finish clean-main delivery and the remaining physical-device
  Release gates after the active source queue reaches one admitted candidate.
  Keep source/build, archive/upload, App Store Connect processing/internal-group
  visibility, device install/readback, launch/log and actual touch proof as
  separate gates.

  **Prior delivered-candidate truth (2026-09-03).** Before the current
  `00.01.91 (193)` candidate was cut, AppVersion, Xcode settings, checkpoint
  literals and the then-active release note agreed on `00.01.90 (192)`.
  Candidate app source `81963a4e3fe98de001a966d1b0ca70c34565751c`
  is pushed to `upstream/main`. Its signed Release embeds that exact source
  provenance and passes strict code-sign verification. The executable SHA-256
  is `9ebe27fa1768757aa68246cf2a151b0a23488b1b82ab699d208ebe9345c580af`.
  iPad and iPhone install, independent `00.01.90 (192)` readback and launch
  pass; evidence is under
  `handoff/00.01.90-192-20260902T172444Z-MG260903A1-IPAD/` and
  `handoff/00.01.90-192-20260902T173441Z-MG260903A1-IPHONE/`. Focused audio
  coverage is `54 PASS / 1 SKIP / 0 FAIL`; the edit-planner suites are
  `16 / 16` focused and `235 / 235` complete. Actual owner-finger,
  rendered/output, current-session log, sustained/thermal and cross-device
  behavior gates remain open; the generic current-session app JSONL capture is
  recorded separately and does not close feature-run console or physical proof.

  The focused architecture boundary result
  `ios/Reports/NCP32REL02/architecture-r4.xcresult` is `5 / 5 PASS`.
  Its source audit explicitly records the four existing NLE conversion,
  materialization and project-cache seams; no new direct engine consumer was
  admitted. The preceding candidate run remains `229 / 230 PASS` only because
  that allowlist omission was the sole failure; the app-source archive and
  Release executable are unchanged by this test-only correction.

  **`DF26FTIP01` distribution request (2026-09-03).** The owner authorized one
  TestFlight cycle for the unchanged `00.01.90 (192)` candidate from source
  `81963a4e3fe98de001a966d1b0ca70c34565751c`. Archive/export, upload acceptance,
  processing, `Internal` group attachment, tester/build visibility and direct
  iPhone/iPad install/readback/launch remain separate gates and are recorded
  under `ios/Reports/DF26FTIP01/` and the matching `handoff/` summaries. Apple
  returned `VALID`, `INTERNAL_ONLY` and `IS-ON-APP-STORE-CONNECT=true` for
  Delivery UUID `a251f33b-ad31-4a3b-b6b1-e629a51adfa0`, Apple ID `6797375445`,
  `00.01.90 (192)`. The build is present in the `Internal` group, which has one
  tester and `hasAccessToAllBuilds=true`. Direct archive-app installation,
  version/build readback and launch passed on both devices. The iPhone
  TestFlight client displayed the build but remained at `설치` after the
  confirmation because the developer-signed app was already installed; the
  iPad client was not UI-automated, so TestFlight-client installation remains
  unverified.

  **Remaining gates.** Keep actual background continuation, current-session
  app and console logs, owner-finger touch, keyboard, VoiceOver, output-pixel,
  sustained performance and thermal checks open until directly observed on
  each device. Installed-app metadata does not expose the embedded source SHA
  or executable hash independently, so the successful artifact-to-install
  chain is not a device-side SHA readback. TestFlight-client download remains
  separate and unverified; do not treat the direct-device PASS as a
  TestFlight-client install.

  **Current candidate iPad delivery (2026-09-03).** Source commit
  `1d04c8da745bb90728c5f85ae4346d7455a25baf` produced the developer-signed
  Release `00.01.91 (193)`. Direct iPad installation, independent bundle
  readback and launch pass under
  `handoff/00.01.91-193-20260903T005037Z-AC193IPD01-IPAD/`; physical touch,
  render, performance, thermal, VoiceOver and TestFlight-client installation
  remain separate open gates.
