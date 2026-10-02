# Taption 00.02.62 (266)

- Release app version: `00.02.62`
- Document version: `00.02.62-ios`
- App build number: `266`
- Delivery request: `LLC003S297` / `QUE003U296`; local main commit and iPad development install under existing `ALL002E290` approval. Help, iPhone, push and TestFlight are deferred.
- Source: frozen candidate SHA and clean admission recorded before device build in `ios/Reports/LLC003S297/candidate-source.json`.

## Changes

- Smart cut distinguishes compressed media time from presentation time, uses keyframe decoder delay and previous-GOP preroll, and feeds ready writer tracks to avoid interleaving stalls.
- Copy whole closed GOPs byte for byte and encode only unsupported or cut boundary regions. Create the boundary encoder only when needed. Arbitrary-cut video boundaries remain lossy.
- Preserve original audio sample rate and channel count in Float32 PCM instead of another AAC encode. Absolute sample boundaries preserve sync; bounded silence preserves delayed or short tracks. Mixed audio formats, nonlinear edit mappings and real reader failures are rejected explicitly. PCM uses more storage than AAC.
- Reserve `<video>_cut_01.mov` and following ordinals persistently. Existing exports are never deleted to make room for a new output.
- Queue cards use two compact information lines and retain 44pt touch targets. A 154pt minimum list shows three cards; detailed errors remain available in a popover. Existing processing, native projects, queue results and source media are preserved.

## Evidence status

- Synthetic output:76/76 PASS using actual app-owned engine on macOS and independent FFmpeg decoding. Includes 48kHz/44.1kHz30-minute sources cut at every minute, joined/reordered cuts, H264/HEVC Main10 B-frames, stereo, delayed/short audio and silent sources.68 pulse cases show0-sample offset/drift; stereo corner PCM is exact. Not physical iPad/Files/Photos proof.
- Lossless copy:48kHz joined export copies51780/53406 video packets byte for byte, re-encodes1626 boundary frames and retains copied timestamps within1µs. Audio is decoded Float32 PCM, not source AAC packet passthrough.
- Discriminating negative control:50ms audio delay correctly fails at2205 samples/44.1kHz. Equal frame/sample counts alone cannot pass sync.
- Exact SmartCutVideoExporterTests selectors5 executed/passed,0 failed/skipped/missing in focused-simulator-r5.xcresult, exit0. Prior fixture/timebase/audio-timescale failures are preserved and excluded; final source hashes are in source-freeze-final.json.
- Small320×180 Mac single-run timing:readiness-only corrected old engine24.479s/full video encode+AAC versus current3.609s/copy+PCM. Both pass independent sync. This is not an untouched baseline, equal audio compression, iPad/4K or thermal benchmark.
- Queue three-card simulator source build and landscape screenshot passed; queue JSON stayed byte-identical. New error-popover interaction, short viewport, large-font and physical layout remain OPEN.
- Static version/document validation passed. Exact TaptionTests/versionMatchesCurrentReleaseCheckpoint() executed1/passed1/failed0/skipped0 in release-checkpoint-r2.xcresult with exit0; first omitted-parentheses filter executed0 and is excluded by the zero-execution gate.
- New candidate device build/sign/install/version and full SHA readback:OPEN. Installed265 still identifies273276da7d3101a136da1d3e405f5a573bbd5dda and does not contain these smart-cut changes.
- Prior stopped queue20 LRF records backed up:17 completed/3 app-reported noSpeech/0 failed. These results belong to prior processing; new candidate must preserve them. CoreDevice direct FileProvider container lookup failed before original bytes could be acquired; normal in-app access is required.
- OPEN:actual LRF/Files/Photos export bytes, original MP4 and selected Photos identity, original preservation, output names/save/reopen/cancel/failure, AUDI_A6/reference SRT, human listening/touch, memory/thermal/background expiration, Debug/Release240Hz input/120Hz display and prior20min Photos/filter/0085 language gates. Parent collection21-child design remains pending answers; this candidate does not implement it.
- Reuse unchanged prior queue-owner proof only within its original source/candidate scope; do not promote simulator or numerical evidence into physical/listening completion. See temp.md/test.md and ios/Reports/LLC003S297/summary.md.
- App Store state:266 not uploaded. Help,iPhone,push and TestFlight remain deferred.
