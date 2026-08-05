# Taption 00.00.37 (38)

- Release app version: `00.00.37`
- Document version: `00.00.37-ios`
- App build number: `38`
- Engine contract: `01.04.00`

A small candidate on top of build 37. It answers the owner's AV1 report —
an AV1 file that the device can decode was still being sent to the
conversion prompt — makes the 영상 정보 codec and container rows reachable
on iPhone, and pins the window-tap ownership contract that the silence-gap
fix depends on. Source FPS, frame boundaries, subtitle timing, project data
and export output are unchanged.

## Fixed

- AV1 ingest is capability-first. The old gate refused every `av01`
  source on sight, so hardware that decodes AV1 natively was still told
  to convert. Ingest now asks the device
  (`VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)`) plus a real
  playability probe, and only a genuinely incapable route reaches the
  conversion prompt. AV1 is hardware-only on Apple platforms — there is
  no VideoToolbox software AV1 decoder — so that single answer is what
  decides direct edit versus the dav1d compatibility route.
- WebM/MKV say what is wrong instead of failing quietly. AVFoundation
  cannot demux Matroska whatever the codec, so those containers are
  refused up front with a named codec and container. An AV1-in-WebM used
  to reach that message as "Unknown", because the bundled libwebm bridge
  only recognizes `V_VP8`/`V_VP9`; a bounded Matroska `CodecID` prefix
  read, run off the main actor only when nothing better is known, names
  it. The refusal is presented on both idioms — the phone Home screen has
  no status footer, so a silent return there read as the app ignoring the
  file.
- iPhone 영상 정보 shows the codec and container. The card always owned a
  Video Codec row; it was unreachable. The detail list lays out two cells
  per line, so on a compact phone column nearly every value wraps to two
  lines and the 영상 파일 + 재생 시간 sections alone filled the fixed 280 pt
  viewport, leaving 영상 트랙 below the fold with no affordance saying more
  existed. Compact width now gets a proportional budget
  (62% of available height, 280–560 pt); the iPad's 280 pt budget is
  untouched, which is why the identical card already read correctly
  there. Container and codec also publish with stage‑1 metadata instead
  of only with the deferred supplement, so a card opened early no longer
  reads "Information unknown"; the supplement re-applies identical
  values.

## Changed

- One shared codec naming table (`MediaVideoCodecNaming`) feeds both the
  영상 정보 popup and the ingest probe, so the two surfaces cannot disagree
  about what a source is called, and an unmapped code renders its
  four-character code rather than an empty row.
- New `media_ingest_codec_probe` diagnostics row records container,
  codec, four-character code, playability, video-track presence,
  hardware-decode answer and the chosen ingest path for every opened
  source. This is the row that will prove the AV1 direct-edit decision on
  a physical device.
- Window-tap ownership is pinned, not changed. The window tap
  recognizer's `cancelsTouchesInView` now reads the same
  `VideoSurfaceDragOwnershipPolicy.cancelsTouchesInView` constant the pan
  recognizer already used — the value is `true` both before and after, so
  there is no behavior change. What the tests now pin is the pairing:
  cancellation is only safe because `shouldReceive(touch:)` refuses every
  touch that no live enabled stage claims, so widening one rule without
  the other re-opens window-wide cancellation.

## Evidence status

- Static version, diff and localization validation: required for this
  candidate.
- AV1 ingest and codec-route focused battery: `av1-r10.xcresult`
  executed 198 tests — 198 passed, 0 failed, 0 skipped — on iPad Pro
  13-inch (M4) simulator, iOS 26.5. Covers
  `MediaIngestCodecPolicyTests`, `MediaCodecRouteOwnerTests`,
  `VideoPlaybackCodecRegistrationTests`, `AV1EncodedMediaCacheTests`,
  `AV1HEVCTranscodingServiceArtifact*Tests`,
  `PermissiveCodecIntegrationTests`, `CodecRouteDiagnosticsTests`,
  `VideoInfoPopupFocusPolicyTests` and `AppUIStringsTests`.
- Window-tap and drag-ownership focused battery: `wintap-r1.xcresult`
  executed 267 tests — 266 passed, 1 failed, 0 skipped — on the same
  simulator. The single failure is
  `TrackpadShuttleAudioAndKnobShapeTests.theStoreResolvesTheShapeThroughThePolicyOnly()`
  (`store.knobShape → .square` expected `.circle`). It is carried as a
  known issue: its owner (`PlayheadKnobShapePolicy.swift` and the
  playhead knob stores) is untouched by this candidate and has not
  changed since build 29, so it is not produced by this diff — but it has
  NOT been compared against a same-revision green baseline, so it is not
  classified as pre-existing on evidence either.
- Window-tap simulator UI proof: `wintap-r3.xcresult` executed 4 tests —
  4 passed, 0 failed, 0 skipped — covering
  `TimelineLaneGapInertInteractionUITests` and
  `VideoSurfaceDragOwnershipUITests`.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- AV1 direct-edit pixels are UNPROVED. The simulator has no AV1 hardware
  decoder, so no simulator run can show an AV1 source playing directly;
  the tests above prove the decision logic and the refusal messages, not
  decoded frames. This awaits the owner's device pass, read back from the
  `media_ingest_codec_probe` row on a device that reports
  `hardwareDecodeSupported=true`.
- Physical observation of the iPhone 영상 정보 codec/container rows and of
  the WebM/MKV refusal alert also awaits the owner's device pass.
