# CTR1208A03 — FluidAudio 0.18.6 and Cohere Transcribe as an optional engine

Bridge directive: `pickle-bridge/inbox/20261208-2139-cohere-transcribe-2-finalier-stt.md`.
Branch `claude/project-thread-sqnm3w`, based on `origin/main` `6c357caa3`.
Evidence is from 2026-12-09, iPad Pro 13-inch (M5) simulator, iOS 27.0, Debug,
Xcode 27.2. Nothing here ran on a physical device.

## Stage 1 — FluidAudio 0.15.5 → 0.18.6

### Cause

The Cohere Transcribe pipeline exists only in FluidAudio 0.18.x. The app
pinned 0.15.5 for the optional Neural Speaker Model.

### Solution

- `ios/taption.xcodeproj/project.pbxproj`: `exactVersion` 0.18.6 and
  `traits = (Diarizer,)` on the package reference. `Package.resolved` was
  rewritten by `xcodebuild -resolvePackageDependencies`; the only pin that
  changed is `fluidaudio` (`19600a48…` → `c95fd7a2…`, plus `originHash`).
- Why the trait: 0.18.x has three default traits. `TTS` bundles
  `LuxTtsG2pResources` (espeak-ng derived data, GPL-3.0-or-later) and
  `NemoTextProcessing` links a prebuilt Rust library. The app uses neither.
  With `Diarizer` only, ASR, VAD and diarization remain.
- Pin text updated where it is recorded: `SpeakerDiarizationEngineCatalog`,
  comments in `FluidAudioSpeakerDiarizer.swift` and
  `SpeakerDiarizationEngineArtifactManifest.swift`, Help open-source text
  (`HelpContent.swift`, `Language/screens/help.json` and generated catalogs),
  the three FluidAudio notice files and the notice index,
  `DependencyVersions.json`, the codec-gate audit tokens, the speech-ai
  reference records, and the two tests that pin the version.
- No app call site needed a change: the app already passes
  `exclusiveSegments` explicitly, and the new `constrainedAssignment` /
  `batchSize` defaults are taken as shipped (`constrainedAssignment` turns
  itself off when a speaker count is forced, which the app does with
  `minSpeakers`).

### Acceptance criteria and evidence

| Criterion | Result |
|---|---|
| Only the FluidAudio pin changes in `Package.resolved` | Met: `git diff` shows `fluidaudio` revision/version and `originHash` only |
| App builds on 0.18.6 | Met: `bump.log` `** TEST SUCCEEDED **` |
| Focused speaker suites ran and passed | Met: `bump.xcresult` 110 tests, 110 passed, 0 failed, 0 skipped, in 10 suites: `FluidAudioEngineDownloadProofTests`, `SpeakerDiarizationTests`, `SpeakerDiarizationEngineSelectionTests`, `SpeakerDiarizationOverlapAndRerunTests`, `SpeakerDiarizationSpeakerCapTests`, `SpeakerDiarizationProjectAssetStoreTests`, `SpeakerRecognitionSettingGateTests`, `HelpContentTests`, `TaptionArchitectureBoundaryTests`, `TaptionVADRuntimeBoundaryTests` |
| The installed model set still loads | Met: the proof test downloaded the pinned 21,599,417-byte set, verified it and ran inference on 0.18.6 |
| Speaker labels unchanged on the proof clip | Met: `assigned=00,01,00,01,00,01,01,01`, 2 speakers, `confident`, on both versions |
| GPL-derived TTS data is not shipped | Met: no `LuxTtsG2pResources` bundle in `Taption.app`, no `TtsBackend` symbol in `FluidAudio.o`, `LuxTtsG2pResources` and `NemoTextProcessing` never appear in `bump.log` |

Same clip, same simulator, 0.15.5 (`baseline.log`) against 0.18.6 (`bump.log`):

| | 0.15.5 | 0.18.6 |
|---|---|---|
| speakers / confidence | 2 / confident | 2 / confident |
| row assignment | 00,01,00,01,00,01,01,01 | 00,01,00,01,00,01,01,01 |
| app-side cluster score, chosen k | 0.8836, k=3 | 0.7506, k=2 |
| minority share | 0.10 | 0.30 |
| speech windows | 8 | 7 |
| inference, 32 s clip | 39.95 s | 27.39 s |
| RSS after | 200 MB | 202 MB |

Verdict: no regression in the result the user sees (labels and speaker
count identical). The engine's internal segmentation did change: one fewer
speech window and a different chosen k, so the score is not comparable
number for number. Timings were taken under heavy Mac load and are not a
performance claim. One clip is not a quality measurement; the similar-voice
A/B on a device stays open (`BUG-002`).

App size, Debug simulator `Taption.app`: 809,160 KB → 811,712 KB
(+2,552 KB, +0.3 %). Release device size was not built.

### Notes

- SwiftPM still downloads the `NemoTextProcessing.xcframework` archive into
  DerivedData `SourcePackages/artifacts` (208 MB on disk) because binary
  targets are fetched regardless of traits. It is not linked or copied.
- `build_dependency_version_catalog.py check` reports `DependencyVersions.json`
  stale on `origin/main` as well (a `posthog-ios` entry is missing). Only the
  FluidAudio line was changed here.
- `test_audit_software_codec_release_gate.py` fails 2 of 10 here and the
  audit reports the same open gates (`framework_hashes_match`, …) in the main
  checkout: not caused by this change.
- The worktree resolves `ios/Packages/FinalierProjectFormatKit` through the
  shared `~/Documents/finalier-kit` checkout, which had another session's
  uncommitted edits during both runs.
- Hugging Face metadata and the small text files of the Cohere repositories
  were read to pin sizes and digests. No model weight file was downloaded.

### Remaining gates (stage 1)

1. Release device build: app size and the main-stack gate on the final tree.
2. Neural Speaker Model on a physical iPad with 0.18.6: download, verify,
   run, delete; similar-voice A/B (`BUG-002`).
3. An existing install made with 0.15.5 keeps its model directory: same
   pinned repository revision and manifest, checked in source and by the
   simulator proof, not on a device that upgraded.

## Stage 2 — Cohere Transcribe as an optional engine

Owner decisions (2026-12-08): a feature the user can choose; both Nano and
2.0, with 2.0 limited to devices with enough memory; subtitle times from
speech sections with the limit stated on the choice screen. Plan and the
options that were put to the owner: [`plan.md`](plan.md).

### Cause

FINALiER had no way to use Cohere Transcribe 2.0. The Core ML conversions
return text only (no word timestamps), so the engine could not simply
replace the default one.

### Solution

- **Optional, beta, off by default.** Settings > AI > Providers gets a
  "Cohere Transcribe (Beta)" section with one row per model: size, status,
  Download / Cancel / Delete, and "Use … for Auto Caption". The default
  engine is unchanged and still runs whenever no model is chosen, the model
  is missing, or the device is refused. Caption queue runs always use the
  default engine.
- **Models are not bundled and the app owns them.** Two pinned sets:
  Nano `q8` (529,794,507 bytes) and 2.0 `f16` (4,255,175,806 bytes), each
  11 files with size and SHA-256 per file, pinned to a repository revision.
  Free space is checked against the chosen model's own size before the first
  byte; files are verified in a staging folder before they are published;
  the digests are checked again before every run. FluidAudio's own download
  is never called: it only receives the verified directory.
- **2.0 is gated.** It can be chosen on devices sold with 12 GB of memory or
  more (check: 10 GiB reported, because devices report less than their
  nominal size). Other devices see the reason and no download button.
  Rationale: 4.2 GB resident is documented for a Mac run; no iPad
  measurement exists yet, so the threshold is provisional.
- **Times come from the app's speech sections.** One decode per section; a
  section longer than 35 s uses 35 s windows with 5 s overlap, joined at the
  longest shared run (a seam with no shared run keeps both texts and is
  counted). Sentence edges inside one section are placed by character share
  and marked estimated. The chunks enter the existing chunk-to-subtitle
  path as an engine without word timestamps, so word-level features take
  their existing "no word evidence" branch. The choice screen says so.
- **Repetition and token limit.** A looping or cut-short window is decoded
  again with a repetition penalty and a no-repeat rule; if still cut short it
  is split at its quietest point; anything still incomplete is counted and
  reported to the user after the run ("Cohere stopped early in N sections").
- **Failure.** Missing or unverifiable model, refused device, unknown speech
  sections or a model error give one line and the same run starts again on
  the default engine. A user stop does not fall back.
- **Owners** are in `docs/project_reference/CODEMAP.md` (row `CTR1208A03`)
  with a worked example in `FEATURE_BOUNDARIES.md`. Nothing is written to
  the project format. `ContentViewModel` gained one stored `let` (the run
  gate) and no `@Published` property.
- **Copy**: 25 strings in `Language/screens/settings.json`, English source
  with authored Korean. Help text is queued in `docs/help_backlog.md` only.
- **Notice**: `Cohere-Transcribe-Apache-2.0.txt`, the notice index and one
  entry in `HelpNoticeCatalog` (the bundled notice files must equal that
  list; its count test moved from 14 to 15).

### Acceptance criteria and evidence

| Criterion | Result |
|---|---|
| App builds with the engine | Met: `s2a.log` build succeeded |
| Mock tests cover plan, seam, repetition, times, run, retry/split, fallback, catalog pins, device gate, storage preflight, installer, selection, run gate | Met: `CohereTranscribeTests` 29 tests passed (`s2a.xcresult`) |
| A test fails without its fix | Met: with the precision folder removed from the download URL, `downloadURLsArePinnedToTheRevisionAndThePrecisionFolder` and `theInstallerRefusesFiles…` failed (`s2-mutation.log`); the fix was restored byte for byte |
| Suites that pin the edited files still pass | Met: 14 suites, 287 tests, 286 passed in `s2a`; the one failure, `NLEClipStripTimelineLayoutTests/denseClipInteractionWindowsStayInside240HzBudget()` (a 4.167 ms timing budget, Mac load average 114), passed when run again in `s2-mutation` |
| Default engine unchanged when nothing is chosen | Met in tests: a fresh install has no choice and the gate never arms |
| No model downloaded, no device, no upload | Met |

`ContentViewModelTests` (45 files) was not run; its pins on the two
recognition files are in functions this change does not touch.

Debug simulator `Taption.app` after stage 2: 812,536 KB (+824 KB over
stage 1).

### Remaining gates (stage 2)

1. Real-model runs, after telling the owner first: Korean, English and
   Japanese clips (CER, time, peak memory, heat, repetition, token-limit
   sections, subtitle count). Nothing here says how accurate the engine is.
2. The 2.0 memory gate measured on an iPad, and what `physicalMemory`
   actually reports on 8 GB and 12 GB devices.
3. Download, verify, cancel, delete and one run on a physical iPad; the
   4.3 GB download has no resume.
4. The settings section was compiled but never seen on screen: a UI test
   and a look on a device.
5. The combined run with a real model end to end (gate → VAD → decode →
   subtitles → fallback restart) is covered only piece by piece by mocks.
6. Help text, App Store description review, and the full unit suite and
   Release stack gate before any upload.

## Stage 3 — real-model measurement on the Mac (2026-12-09)

Owner approval 2026-12-09: Nano and 2.0 together (about 4.8 GB), plus the
FLEURS dev sets for Korean, English and Japanese (about 477 MB, CC-BY 4.0) and
the app's default WhisperKit model (about 646 MB, MIT) for comparison. All of
it on the external work volume; no device, no upload, no merge to main.

Full tables, clip sources, limits and method: `measurement.md`. Scores as
data: `measure_scores.json`.

### Result

| FLEURS dev, 50 sentences each | Cohere Nano | Cohere 2.0 | WhisperKit turbo (bare engine) |
|---|---|---|---|
| Korean CER | 6.68 % | 5.86 % | 7.42 % |
| English WER | 4.65 % | 3.70 % | 5.79 % |
| Japanese CER | 3.00 % | 1.72 % | 9.99 % |
| Time / audio length (Mac, under load) | 0.024 | 0.99 to 1.41 | 0.071 to 0.087 |
| Peak process memory | 0.59 GB | 4.28 GB | 0.30 GB |

- Mac numbers, not iPad numbers.
- The WhisperKit column is the engine alone, not the app's Whisper pipeline;
  16 of its 154 clips end with a phrase nobody said, which the app's own
  filters target. The real gap is smaller and was not measured.
- 2.0 ran slower than real time because the Mac had no free memory for a
  4.28 GB model (49 million page faults). Its speed with free memory is
  unmeasured.
- 402 Cohere windows: no repetition loop, no token-limit cut-off, no seam
  without shared text. The retry and split paths were therefore not exercised
  by a real model.
- Both pinned artifact sets verified by SHA-256 (22 files). A damaged 3.9 GB
  download with the right size was rejected by the digest check.

### Defect found and fixed

Cause: a window whose audio stops inside a sentence ends its text with a full
stop the speaker never made, and the stitcher kept that copy of the last
shared word ("…exact frame so." / "nothing drifts.").

Solution: `CohereTranscribeTextStitcher.stitch` keeps the later window's copy
of the last shared word unless that copy ends a sentence.
`CohereTranscribeChunkMapper.sentenceEnders` is no longer private so the
stitcher shares the one list.

Acceptance and evidence:

- `CohereTranscribeTests/aSentenceCutByTheWindowEdgeKeepsNoFullStopAtTheSeam()`
  fails with the rule disabled and passes with it: `s3-mutation` 30 tests, 29 passed, that one failed on both expectations; `s3-fixed` 30 tests, 30 passed (`run_stage3.sh`, iPad Air 11-inch (M4) simulator, iOS 27.0).
- Real model, Nano, both help samples as one section, after the fix:
  "Every line snaps to an exact frame" / "so nothing drifts." and
  "…your video editor." / "Finally, edit, export, and finish." (a real
  sentence end is left alone).

### Remaining gates (after stage 3)

1. Everything on an iPad: speed, peak memory, heat, the 2.0 memory gate on
   8 GB and 12 GB devices, download / verify / cancel / delete, one run.
2. Real footage: background sound, several speakers, long continuous speech.
   FLEURS is read speech and the help samples are synthetic.
3. The app's full Whisper pipeline against Cohere on the same clips, so the
   comparison is like for like.
4. A sentence that crosses a 35 s window seam is still shown as two subtitle
   lines. Only arises when one speech section runs past 35 s without a pause.
5. 2.0 speed on a machine with free memory.
6. Unchanged from stage 2: settings-section UI test, Help text, App Store
   description review, full unit suite and Release stack gate before upload.

## Stage 4 — iPad simulator check (2026-12-09)

Owner 2026-12-09: "iPad에서 Nano 확인 후 병합", then "아이패드 회사임.
시뮬레이터 가능하면 진행". Simulator evidence only: nothing here closes a
physical-device gate.

Simulator: iPad Air 11-inch (M4), iOS 27.0, Debug build of the branch merged
with `origin/main`. Driven by `ios/TaptionUITests/CohereTranscribeSettingsUITests.swift`
through `run_ui.sh`; screenshots are attachments in the `.xcresult` bundles.

| Check | Result | Evidence |
|---|---|---|
| Settings > AI > Providers shows the Cohere section, the limits text, the Nano and 2.0 rows | Passed | `ui-section6.xcresult` |
| Nano through the app's own download path: start, cancel, start again, verify, choose for Auto Caption | Passed; installed files total 529,794,507 bytes, the pinned size | `ui-download.xcresult` |
| One Korean Auto Caption run with Nano chosen | **Not run**: the Auto Caption stage ended `unavailable` before recognition started (see finding 2) | `ui-caption-cohere.xcresult`, `ui-cohere-cohere.jsonl` |
| Fallback to the default engine when the model is missing | **Not run**, same cause | |
| 2.0 row restriction text | Not observable: the simulator reports the Mac's 16 GB | unit tests only |

### Findings

1. **The AI settings category is closed in Release builds** (first paid
   release, 2026-11-16: `EditorSettingsPopupView.visibleCategories`). The
   Cohere section lives under AI > Providers, so users cannot reach it today;
   it opens only in a Debug build started with
   `-FinalierExternalAIConnectionPreview`. The stage 2 record did not say
   this. Reopening the category is an owner decision.
2. **Cohere cannot start while the default engine's model is not installed.**
   On a fresh install (no Whisper model), Auto Caption with Nano chosen logs
   `auto_caption_menu_stage_failed`, `reason: unavailable`, because the start
   guard asks whether the selected default model is ready before the Cohere
   branch is reached. A user who has the default model is not affected. The
   fallback design needs the default engine, so the requirement is
   defensible, but the screen does not say it.
3. No crash and no memory warning in any of the runs.

### UI test added

`CohereTranscribeSettingsUITests`: the section test always runs on the
simulator; the download, Auto Caption and delete tests download and run the
real 530 MB model and run only with `TEST_RUNNER_TAPTION_COHERE_REAL_MODEL=1`.

### Speaker diarization on FluidAudio 0.18.6 (simulator)

`diar-sim.xcresult`, `FluidAudioEngineDownloadProofTests` with the proof flag:
downloaded the pinned 21,599,417-byte set, verified it, ran inference and
deleted it. `speakers=2 confidence=confident score=0.7506 k=2`,
`assigned=00,01,00,01,00,01,01,01`: the same rows as stage 1. 32 s clip in
23.94 s.

### Merge gate

| Gate | Result |
|---|---|
| Whole `TaptionTests` target, serial, branch merged with `origin/main` | `full-merged2.xcresult`: 8,779 Swift Testing tests in 699 suites, 1 failed; 673 XCTest cases, 27 skipped, 0 failed |
| The one failure | `CustomFontLibraryStoreTests/storeImportsRegistersAndReloadsOTFFace()`: its fixture `/System/Library/Fonts/Supplemental/NotoSansCanadianAboriginal-Regular.otf` does not exist on this Mac. Not touched by this request |
| The two timing failures of the interrupted first run (`TimelineSegmentSurfaceHostTests`, `NLESubtitleTrimSyncTests`, 4.167 ms budgets) | Passed in this run; the first run shared the Mac with other builds |
| `scripts/hooks/check_sensitive.sh` | Passed at commit |

### Remaining gates (after stage 4)

Physical iPad only, none closed by the simulator:

1. Speed, peak memory and heat of a Nano run on an iPad (the simulator has no
   Neural Engine and reports the Mac's memory).
2. Download, verify, cancel and delete on device storage and a real network.
3. One Auto Caption run on real footage with Nano, and the fallback line when
   the model is missing. Not shown on the simulator either (finding 2).
4. The 2.0 row on an 8 GB and on a 12 GB or larger iPad.
5. Upgrade of an install that already holds the 0.15.5 speaker model.
6. Main-stack budget: the simulator has an 8 MB main stack, the device 1 MB;
   Release stack gate before any upload.

Not device-bound, still open at the end of stage 4 (see stage 5 for what
changed): stage 3 items 2 to 5; Help text; App Store description review.

## Stage 5 — shown in Release, start without the default model (2026-12-10)

Owner 2026-12-09, decision cards: "기본 모델 받아 끝까지 확인" and "음성인식
설정으로 옮겨 공개".

### Cause

Stage 4 found two things: the section sat inside the AI settings category,
which is closed in Release, and Auto Caption with Cohere chosen did not start
on an install without the default engine's model.

### Solution

- **Where it is now:** the Auto Caption menu, Auto Caption tab, directly
  under the speech recognition model list (`WaveformVADRunPopupView`, case
  `.autoCaption`). That is where models are already picked and downloaded,
  and it has no Debug or Release gate. Removed from Settings > AI >
  Providers; the AI category itself stays closed. Copy, limits text, the
  12 GB reason on the 2.0 row, identifiers, localization and accessibility
  labels are the section's own and did not change.
- **Start without the default model (judged a defect, fixed):** two guards
  ran before the Cohere branch and both asked for the default engine. The
  Auto Caption stage (`ContentViewModel+AutoCaptionMenuRun.swift`) and
  `startWhisperRecognition` now let the run pass when
  `CohereTranscribeRunGate.hasArmedRun(forGeneration:)` is true for that run.
  Only the run Cohere is armed for is affected; queue runs, the tab's own
  start and the fallback run are unchanged.
- Merged `origin/main` twice; the only conflict was the generated signature
  in `LanguageCatalog.json`, regenerated with `build_localization.py write`
  and verified with `check`.

### Acceptance criteria and evidence

Simulator iPad Air 11-inch (M4), iOS 27.0, no debug launch argument.

| Criterion | Result | Evidence |
|---|---|---|
| The section is reachable the way a user reaches it | Passed | `ui-menu-section.xcresult` |
| A Cohere run starts with no default model installed | Failed before the fix (`unavailable`, then `No recognition model selected` after the first guard alone), passed after | `ui-caption-cohere.xcresult`, `ui-caption-cohere4.xcresult`, `ui-caption-cohere5.xcresult` |
| One Korean Auto Caption run with Nano | Passed: `effective_engine=cohere_transcribe`, 26 windows, 26 units, 0 retried, 0 token-limit, 0 collapsed repeats; 76 s help sample in 77 s; 29 subtitle rows; app resident memory peaked at 1.28 GB; no memory warning | `ui-caption-cohere5.xcresult`, `ui-cohere-cohere.jsonl` |
| Default engine model through the menu's own Download | Passed | `ui-default-model2.xcresult` |
| Fallback when the installed files fail verification (8 bytes of one file overwritten, size kept) | Passed: `cohere_transcribe_fallback_default_engine`, `reason=model_verification_failed`, then the same run started again on the default engine. The test stops there; it does not wait for that run to finish | `ui-caption-fallback.xcresult`, `ui-cohere-fallback.jsonl` |
| Delete returns the row to Download | Passed | `ui-delete.xcresult` |
| Gate unit test | `onlyTheRunCohereIsArmedForMayStartWithoutTheDefaultModel()`; suite 31 of 31 | `s4-cohere-unit.xcresult` |
| Whole `TaptionTests` target on the final source | 8,794 Swift Testing tests in 701 suites, 1 failed (the same font fixture missing on this Mac); 673 XCTest cases, 27 skipped, 0 failed | `full-merged3.xcresult` |
| The same after merging the `main` of 2026-12-10 evening (11 more commits) | 8,809 Swift Testing tests in 702 suites, the same 1 failed; 673 XCTest cases, 27 skipped, 0 failed | `full-merged4.xcresult` |
| Merge | PR 52 merged to `main` as `1f8f1e3ca`; bridge directive answered and moved to `pickle-bridge/done/` | |

Release configuration: the mount point has no `#if DEBUG` and no launch flag,
and the UI tests pass without `-FinalierExternalAIConnectionPreview`. No
Release build was run on the simulator or a device, so that stays a device
gate together with the main-stack check.

### Effect outside the app (owner's to decide and enter)

- App Store description / What's New: an optional on-device recognition
  engine (beta) is now selectable.
- Review note: the models are downloaded from outside the app only when the
  user taps Download (Nano about 530 MB, 2.0 about 4.3 GB).
- Privacy label: no change expected; no audio leaves the device and the
  download only fetches model files.
- Help: `docs/help_backlog.md`.

### Remaining gates (after stage 5)

The physical iPad list of stage 4 is unchanged and none of it is closed.
Also open: a Cohere run that fails with no default model installed ends in a
failed fallback run that states its reason but does not offer the download;
stage 3 items 2 to 5.

