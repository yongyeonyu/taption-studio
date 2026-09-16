# Taption 00.02.14 (216)

- Release app version: `00.02.14`
- Document version: `00.02.14-ios`
- App build number: `216`
- Request: distribution candidate for the export progress heartbeat fix, so the owner can re-run the same long export on a physical iPad and read the new stage timings.
- Candidate source: the final 00.02.14/216 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.3; separate 1.3.4 artifacts and user projects remain untouched.

## Changes

- Keep the export progress indicator moving while the writer/encoder cannot accept a frame. On a measured 1250s 4K10 HEVC export the render loop spent 495.7s of 1003.4s in the backpressure branch, which submits no frame and previously published no progress at all.
- Tighten the progress report gate from 0.005 to 0.001. The old gate quantized a 1250s source to one report per 6.25s of video, which reads as a stalled bar even while frames are being produced.
- Make the backpressure wait adaptive instead of a flat 0.1ms poll: 0.1ms under 8 spins, 1ms to 63, 4ms beyond. A flat long wait would add latency on every frame while the encoder is saturated, which is the common case.
- Bound a single idle run by elapsed time as well as by spins, so the sixty second stall ceiling still holds now that the wait can grow.
- Add a `first_encoded_sample` stage timing so an encoder warm-up stall can be told apart from a queue-saturation stall in a device log.

## Verification before archive

- Export/encoder regression, simulator: 6 suites / 97 tests / 0 failures.
  `SubtitleVideoExportRendererTests` 65 (4 new), `VideoPlayerSubtitleExportParityTests` 12,
  `BurnedSubtitleVideoEncodingPolicyTests` 10, `BurnedSubtitleVideoExportCueFrameLookupTests` 5,
  `TaptionVideoOutputKitBoundaryTests` 3, `BurnedSubtitleBottomPlacementParityTests` 2.
- New tests cover the backoff curve (short waits stay at the base poll, growth starts only after
  8 spins, the curve never shrinks) and the sixty second stall ceiling.
- Static version agreement: `Scripts/validate_version.sh` run at the candidate cut.
- `git diff --check`: passed before the release cut.

## Evidence status

- This is a distribution checkpoint. It is not proof of physical-device export behavior, TestFlight-client installation, or completion of the gates listed in `temp.md`.
- Archive/signing: **PENDING**.
- IPA export: **PENDING**.
- App Store Connect upload: **PENDING**.
- Processing state: **PENDING**.
- Internal-group association: **PENDING**.
- Device re-export of the same 1250s 4K10 source under the same encoding settings: **PENDING**, owner-run on the iPad after build 216 is installed.
