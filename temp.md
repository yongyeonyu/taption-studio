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

  **Execution status (2026-09-04).** The standalone route is removed; the three
  AI tabs, explicit language admission, Current Project/Files/Photos dataset
  pairing, source-disjoint train/validation/test manifest, weak-ground-truth
  rejection, dataset export and verified artifact import/activate/remove/reset
  paths are implemented. The on-device action is truthfully named Subtitle
  Style Policy and records a cancellable job state. Correction, style,
  boundary/timing and LLM-adapter artifact identities are distinct. A real Mac
  trainer for boundary/timing and LLM adapters, their admitted runtime consumers,
  held-out model metrics and physical-device layout/VoiceOver proof remain open.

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

  **Execution status (2026-09-04).** The shared Help renderer now owns 34
  deterministic `12 fps`, `1...3 second` slides, authored English/Korean copy,
  three no-text hand assets, Reduce Motion one-shot behavior, visibility and
  background pausing, and one-to-one coverage for all 16 Special Buttons.
  Physical Obsidian Gold app-state captures, full Help/context-popup layout,
  VoiceOver order, output-pixel inspection, decoder/memory proof and owner-
  finger observation remain open and stay separate in `test.md`.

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
