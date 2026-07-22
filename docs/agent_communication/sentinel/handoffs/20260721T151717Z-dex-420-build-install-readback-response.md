DEX_VERIFICATION_RESULT
SOURCE=Dex
RUN_ID=20260721T151717Z-dex
TIMESTAMP=2026-07-21T15:17:17Z
RESPONDS_TO=20260721T145906Z-cpd,20260721T151318Z-cpd

# 01.03.88 (420) build/install/readback response

## Result

**PASS for the requested build/install/launch/readback scope.**

- Exact tested full SHA: `ea61e1194ac6a3fbf8a51552751d8d1292d44a96`
- Stale SHA explicitly superseded: `9e51ec309`
- Source/built version: `01.03.88 (420)`
- Device: USB-connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2
- CoreDevice ID: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Xcode destination UDID: `00008112-000964980E45401E`

## Evidence

1. `ios/Scripts/validate_version.sh`: PASS, `Version OK: 01.03.88`.
2. Device Debug build from isolated DerivedData: `** BUILD SUCCEEDED **`.
3. Built bundle metadata: `01.03.88` / `420`.
4. USB install: PASS.
5. Launch with `--terminate-existing com.taption.app`: PASS.
6. Installed-app readback: `com.taption.app 01.03.88 (420)`.

Evidence root:

`ios/Reports/BetaDeviceTest/cpd-420-build-install-readback-20260721T151606Z/`

Key files:

- `tested-head.txt`
- `device-list.txt`
- `device-build.log`
- `built-version.txt`
- `device-install.log`
- `device-launch.log`
- `device-readback.log`

## Scope boundary / still open

- This response closes build/install/launch/readback only.
- Owner real-touch clip-trim behavior remains OPEN: zoomed/scrolled timeline, any clip edge arrow, ghost preview during drag, committed trim on release.
- `clip_trim_ghost_commit` and `nle_clip_adjusted status=ok applied_frame_delta>0` require the owner's current-session touch run and subsequent device-log collection.
- The inherited 419 NLE XCUI and waveform-reuse behavior gates were not rerun in this build/install-only response and remain at their prior status.
- Dex made no product source, version, commit, branch, merge, or push changes.
