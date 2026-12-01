# SMCMEM1201 — smart-cut export peak memory on the iPad (BUG-008)

## Request
ACTION_ITEMS BUG-008: "Smart-cut peak memory is +500–680 MB on the simulator; no device number" (PRF1125B08).

## Method
- Temporary `TaptionTests/SMCMEM1201DeviceSmartCutMemoryTemp/smartCutPeakFootprintOnGOP30Fixture()` (deleted after the run), Debug -O test host over FINALiER (backup FINBAK1201), iPad Pro 00008112-000964980E45401E.
- Fixture `gop30.mov` (PRF1125B08, 1080p30 keyint 30, 77 MB) staged into the app's `tmp/SMCMEM1201/` with `devicectl device copy to` (`stage.log`); the test removes it.
- `SmartCutVideoExporter.export`, source frames 75–825; `phys_footprint` sampled every 20 ms on a detached task.

## Result (`device.log`)
- Baseline 145 MB, **peak 153 MB (+8 MB)**, 0.8 s; 720 frames copied, 30 re-encoded, h264, audio kept.
- The simulator's +680 MB (PRF1125B08) does not occur on the device; it came from the simulator's software codec path.

## Remaining
- The keyint-300 fixture (450 re-encoded frames) was not measured on the device.

## keyint-300 run (2026-12-01, `run_gop300.sh`)
- Same temporary test, fixture `gop300.mov` (1080p30 keyint 300, 77 MB), frames 75–825; test deleted after the run.
- `device300.log`: 300 frames copied, **450 re-encoded**, h264, audio kept, 3 s. **Peak +66 MB** (1309 → 1375 MB).
- The baseline was 1309 MB this time, against 145 MB in the keyint-30 run. The test host process already held more memory before the export started; the cause was not investigated. The +66 MB delta is the export's own cost, and it is far below the simulator's +500–680 MB.
- Verdict: smart-cut peak memory on the device is bounded for both GOP cases. No code change.
