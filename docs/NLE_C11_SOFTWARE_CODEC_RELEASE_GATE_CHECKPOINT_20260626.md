# NLE C11 Software Codec Release Gate Checkpoint - 2026-06-26

## Summary

This checkpoint adds an evidence guard for the AV1 software-codec lane.
Taption currently has executable SwiftVLC/libVLC wiring for AV1-to-HEVC
compatibility transcoding, but that does not make the lane release-ready by
itself.

The release gate remains open until product/legal/device evidence is complete.

## Local Evidence

- `Package.resolved` pins `swiftvlc` version `0.10.0`, revision
  `9065ad6338ddd2d689bf6220b45e90ab4695b3a8`.
- `taption.xcodeproj` references the `SwiftVLC` package product.
- `AV1VLCVideoOnlyHEVCTranscoder.swift` imports `CLibVLC` and calls `libvlc_*`.
- The SwiftVLC checkout license file is MIT for the Swift package wrapper.
- The package fetches a binary `libvlc.xcframework` artifact. On this machine,
  the local Xcode artifact cache was observed at about `1.0G` before any
  app-thinning/App Store size claim.
- Taption's in-app `Open Source Notices` Help topic currently mentions
  `libfvad` only, not SwiftVLC/libVLC.

## Gate Status

- `software_codec_license_notice_status=open`
- `software_codec_binary_size_review_status=open`
- `software_codec_app_store_review_status=open`
- `software_codec_real_device_status=open`

Do not replace these with `approved` / `pass` markers until the evidence exists.

Required before release-ready:

- app-visible open-source notice for bundled SwiftVLC/libVLC dependencies;
- binary-size review from an actual archive/export, not only DerivedData cache;
- App Store review-risk note for bundled software codec runtime dependencies;
- connected-iPad AV1 route proof with long-enough media, thermal/performance
  observations, cancellation/retry behavior, and output artifact inspection.

## Guard

Added:

- `ios/Scripts/audit_software_codec_release_gate.py`
- `ios/Scripts/test_audit_software_codec_release_gate.py`

The audit prints JSON evidence. It exits successfully by default so it can be
used during investigation, and exits non-zero with `--require-release-ready`
while any release gate is open.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/audit_software_codec_release_gate.py ios/Scripts/test_audit_software_codec_release_gate.py`
- Focused tests:
  `python3 ios/Scripts/test_audit_software_codec_release_gate.py`
- Live audit:
  `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --artifact-root "$HOME/Library/Developer/Xcode/DerivedData/taption-ehbhzljkoqrgujagtdvmiwwwbwhn/SourcePackages/artifacts/swiftvlc"`

## Proof Boundary

This checkpoint does not approve SwiftVLC/libVLC for release. It prevents that
claim from being made accidentally. AV1 simulator artifact proof remains useful,
but software-codec release readiness still needs explicit app notice, archive
size, App Store review-risk, and real-device proof.
