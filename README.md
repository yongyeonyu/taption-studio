# FINALiER

**A local-first spoken-content editor and mobile subtitle production studio for iPad and iPhone.**

FINALiER turns one video into finished captioned content without sending the media anywhere:
Auto Caption and speaker analysis run on the device, captions and cuts are edited at exact
project frames, and the result leaves as captioned video, subtitle files, or a project that
opens in a professional editor.

The public product name is **FINALiER**. `taption-studio`, `Taption` and the `Taption*` module
names are the internal codename kept for bundle identifiers, iCloud container, targets and
paths.

## What it does

- **Auto Caption on device.** Speech recognition with word timing, using Apple Speech, Whisper,
  or an optional on-device Cohere Transcribe checkpoint downloaded by the user. Optional cloud
  engines (Deepgram, ElevenLabs Scribe, Cartesia Ink) run only when the user enters their own
  key.
- **Speaker analysis.** Speaker diarization, speaker names and colours, and speaker avatars on
  the caption layer.
- **Cut analysis and text-driven cleanup.** Silence and segment analysis drives non-destructive
  cut decisions, so a spoken-content video can be tightened from the transcript side instead of
  by scrubbing.
- **Frame-exact editing.** Subtitle segmentation, clip trimming, trackpad and touch input on one
  interaction contract, clip transitions with one exact frame plan, and undo/redo that survives
  save and reopen.
- **Caption presentation.** Subtitle styles, word-level emphasis (bold, italic, underline,
  colour), a per-character typing effect, and text stickers (decoration) on the video.
- **Batch Caption Queue.** One frozen set of Auto Caption settings applied to a sequential list
  of videos from Files or Photos, including nested folders; pausable, resumable, and completed
  items stay editable while the queue keeps running.
- **Projects that stay editable.** A FINALiER project package with its own format
  (`FinalierProjectFormatKit`), visible in Files and iCloud Drive, autosave and crash recovery.
  iPad and iPhone share the same project schema, frame meaning and export meaning.
- **Export and handoff.** Captioned video, subtitle-only output, transparent video, SRT
  (with or without speaker colour tags and emphasis tags), and Final Cut Pro project files.

FINALiER is deliberately a single-video-track, subtitle-focused editor. It is not a multicam,
colour-grading or cloud-publishing NLE.

## Design principles

These are enforced in source, not only documented:

- **Local first** — speech, speaker and timing analysis run on device by default; a
  network-backed feature must be optional, explicit and isolated from project truth.
- **Frame truth** — source FPS, frame boundaries, subtitle timing and original media stay exact
  across preview, timeline, save and export.
- **Professional handoff** — exports are editable and attributable; compatibility claims need
  evidence from the receiving tool.
- **Evidence backed** — source/build, install/readback, test results, physical-device behaviour
  and distribution state are reported as separate facts.

## Requirements

| Item | Value |
|---|---|
| Platform | iOS / iPadOS 18.0 or later (iPad and iPhone) |
| Toolchain | Xcode 27, Swift 5 language mode |
| Language | Swift (app and 19 local Swift packages), plus C/C++ bridges for codecs and audio |
| CI | Xcode Cloud pre-build checks (`ios/ci_scripts`) and GitHub Actions sensitive-content check |

## Build and run

```bash
git clone https://github.com/yongyeonyu/taption-studio.git
cd taption-studio
open ios/taption.xcodeproj
```

Select the **Taption** scheme and an iOS/iPadOS simulator, then run. A simulator build from the
command line, with the repository's build lock and log:

```bash
cd ios
./Scripts/build_simulator.sh
```

Notes:

- Device builds need your own signing team. The project carries the owner's `DEVELOPMENT_TEAM`;
  set yours in the target settings before running on hardware.
- The checkout is large: prebuilt `xcframework` slices for the native codecs and audio
  processing, plus their sources, are committed.
- `ios/Scripts` also contains the owner's release and verification tooling (TestFlight upload,
  physical-device install, benchmark and latency analysis). That tooling expects an external
  scratch volume and the owner's Apple account, and none of it is required to build or run the
  app.
- After cloning, `scripts/install_git_hooks.sh` installs the committed hooks (one of them blocks
  secrets and account identifiers from being committed).

## Repository layout

| Path | Contents |
|---|---|
| `ios/Taption/` | The app: SwiftUI/UIKit surfaces, the UI-free engine (`Core/Engine`), release features, codecs, resources |
| `ios/Packages/` | 19 local Swift packages — engine and editing policies, project format, cut analysis, speech policies, theme tokens, codecs, test support |
| `ios/ThirdParty/` | Native dependencies with their sources, build scripts and license texts: WebRTC APM + RNNoise, libaom (AV1), dav1d, libvpx/libwebm, Opus |
| `ios/TaptionTests/`, `ios/TaptionUITests/` | Unit, snapshot and UI tests |
| `Language/screens/` | The shipping UI copy catalog (English source, authored Korean copy) |
| `docs/` | Product definition, behaviour contracts, project reference, release notes |
| `.agents/skills/` | Repository procedures (editing timeline, speech/AI, validation, release, docs) |
| `scripts/` | Git hooks and repository checks |

## Technologies

- **Swift and Apple frameworks** — SwiftUI with UIKit where the interaction needs it,
  AVFoundation for media, Core ML and MLX-Swift for on-device model execution.
- **Speech** — WhisperKit (`argmax-oss-swift`), FluidAudio for speaker diarization, `libfvad` for
  voice activity detection, WebRTC Audio Processing with RNNoise for audio cleanup.
- **Codecs** — libaom (AV1 encode), dav1d (AV1 decode, with native Apple decode preferred),
  libvpx/libwebm (VP9/WebM), Opus. Encoded media and preview proxies are cache artifacts; the
  original media and canonical timing never switch to a proxy.
- **Testing** — Swift Testing and XCTest, `swift-snapshot-testing` for UI snapshots, and Python
  scripts that produce and analyse measurement reports.
- **Analytics** — PostHog iOS SDK for usage and crash diagnostics with an event/property
  allowlist and no tracking, no advertising identifier and no cross-app data (see
  `ios/Taption/PrivacyInfo.xcprivacy`).

## Privacy

Media and speech analysis stay on the device by default. The app has no sign-in, no ads, no
subscription and no in-app purchases; the first public release is sold paid-upfront with every
feature open. The privacy manifest declares no tracking and no tracking domains, and the usage
diagnostics it lists are collected without an identity.

## Status

In development. The first public release is iPad-only; iPhone support shares the same project
and export semantics. The product contract is
[`docs/product_behavior/PRODUCT_DEFINITION.md`](docs/product_behavior/PRODUCT_DEFINITION.md),
and the current release note is in [`docs/release_notes/`](docs/release_notes/).

## Documentation

- [`docs/README.md`](docs/README.md) — index of the current product facts, contracts and
  procedures.
- [`docs/product_behavior/PRODUCT_DEFINITION.md`](docs/product_behavior/PRODUCT_DEFINITION.md) —
  scope, principles and non-goals.
- [`docs/project_reference/CODEMAP.md`](docs/project_reference/CODEMAP.md) — where each area's
  source and focused tests live.
- [`AGENTS.md`](AGENTS.md) — the invariants any contributor (human or AI) must hold.

## License

The project's own source is released under the [MIT License](LICENSE).
Copyright (c) 2026 Yu Yong-yeon (yongyeonyu).

Bundled third-party components keep their own licenses. Their texts ship with the app in
[`ios/Taption/Resources/ThirdPartyNotices/`](ios/Taption/Resources/ThirdPartyNotices/) and
beside their sources under `ios/ThirdParty/*/Licenses/`.

---

## 한국어 요약

FINALiER는 iPad·iPhone용 자막·영상 편집 앱입니다. 자동 자막과 화자 분석을 기기 안에서 처리하고,
프레임 단위로 자막과 컷을 편집한 뒤 자막 입힌 영상, SRT, Final Cut Pro 프로젝트로 내보냅니다.
배치 자막 대기열, 화자 아바타, 자막 강조·연출, 스티커까지 포함합니다.

- 최소 지원: iOS·iPadOS 18.0, Xcode 27
- 빌드: `ios/taption.xcodeproj`를 열고 `Taption` 스킴 실행 (시뮬레이터는 `ios/Scripts/build_simulator.sh`)
- 라이선스: MIT (자체 코드), 서드파티는 각 라이선스 표기 (앱 내 `ThirdPartyNotices`)
