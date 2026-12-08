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

Plan and the owner's decisions: [`plan.md`](plan.md). Results are added
below when stage 2 is built and tested.
