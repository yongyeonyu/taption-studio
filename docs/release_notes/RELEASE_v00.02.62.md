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
- Queue three-card simulator and actual 266 landscape iPad screenshots passed; one-row controls/transport separation and byte-identical queue preservation were observed. Error-popover interaction, short viewport and large-font combinations remain OPEN.
- Static version/document validation passed. Exact TaptionTests/versionMatchesCurrentReleaseCheckpoint() executed1/passed1/failed0/skipped0 in release-checkpoint-r2.xcresult with exit0; first omitted-parentheses filter executed0 and is excluded by the zero-execution gate.
- Candidate441cf490c8c84b18656f2a20e7a326b3821cc536 was built from clean main, signed and installed as00.02.62(266). Installed bundle metadata and actual UI full SHA readback passed. Reused260 command host is separate from266 AUT. Both physical xcresults execute the exact RemoteControlUITests/testRemoteControlSession() once, passed1/failed0/skipped0/exit0; these are command-host verdicts, not audio assertions.
- Actual Downloads0085 LRF9:20 whole/three-cut reorder exports pass independent frame/sample/timestamp/waveform checks.155 audio checkpoints show0-sample offset/drift. Original compressed video copy ratios100%/97.97%; render-only times11.800s/7.532s. Original media bytes were acquired through normal app media-bundle access after the earlier CoreDevice lookup precondition failed.
- AAC reference:independent CoreAudio packet table reports2112 priming samples for this LRF. Initial raw FFmpeg comparison failed; original presentation-PCM reference honors that declared value, matching Apple AAC timing documentation. Corrected independent decoder agreement is within4.77e-7. Trial failures are retained and no export was shifted to fit a measurement.
- Normalized real-LRF oracle calibration at five source times:unmodified output0 samples; deliberate50ms/2400-sample in-memory delay rejected at all five. Media bytes remain unmodified. Final physical-verdict/result-table/artifact-manifest records3/3 independently measured outputs, explicit PCM tolerance and nine unchanged source/test hashes.
- Physical generated30-minute48kHz input:30 arbitrary minute cuts joined and saved to Photos in31.728s,51780/53406 original video packets copied. Actual album selection preserved filename and identified the PHAsset. A Photos-only re-export to controlled Files fallback independently verifies every53406 frame,85535050 samples and888 audio pulses with0-sample offset/drift. Float32 PCM maximum waveform difference2.68e-5. Render-only re-export19.810s; no4K or thermal speed claim. Existing-camera Photos media is a separate gate.
- Prior stopped queue20 LRF records remain byte-identical before/after all observations:visible6/archived14,17 completed/3 app-reported noSpeech/0 failed. Source media and completed artifacts were retained. Final normal launch reopened original0085 and read back the same266/full SHA.
- OPEN:original camera MP4 and pre-existing Photos identity/bytes, external Files saved-byte readback, Photos original-container SHA, physical cancel/failure preservation, AUDI_A6/reference SRT, human listening/touch, memory/thermal/background expiration, Debug/Release240Hz input/120Hz display and prior20min Photos/filter/0085 language gates. Arbitrary-cut boundaries remain lossy; source AAC packets and DJI supplementary tracks are not copied. Parent collection21-child design remains pending answers; this candidate does not implement it. Evidence-only commits after441cf490c do not change the app candidate.
- Reuse unchanged prior queue-owner proof only within its original source/candidate scope; do not promote simulator or numerical evidence into physical/listening completion. See temp.md/test.md and ios/Reports/LLC003S297/summary.md.
- App Store state:266 not uploaded. Help,iPhone,push and TestFlight remain deferred.
