# CTR1208A03 — Cohere Transcribe measured with the real models (Mac)

Measured 2026-12-09 on the owner's MacBook (Apple silicon, 16 GB), macOS 27.2,
approved by the owner the same day (Nano and 2.0 together; FLEURS and the
default WhisperKit model as well). **These are Mac numbers. They are not iPad
numbers**: speed, memory and heat on an iPad are still unmeasured.

## What was run

| | |
|---|---|
| Cohere 2.0 Nano | `FluidInference/cohere-transcribe-2.0-nano-coreml` at the revision pinned in `CohereTranscribeEngineCatalog.swift`, folder `q8`, 529,794,507 bytes |
| Cohere 2.0 | `FluidInference/cohere-transcribe-2.0-coreml` at the pinned revision, folder `f16`, 4,255,175,806 bytes |
| WhisperKit (comparison) | `argmaxinc/whisperkit-coreml`, `openai_whisper-large-v3-v20240930_turbo_632MB` (the app's default model), MIT |
| Code path | The app's own files compiled into a command-line tool: `CohereTranscribeRecognitionRuntime` (35 s window, 5 s overlap, repetition and token-limit checks), `CohereTranscribeTextPolicies`, `FluidAudioCohereWindowDecoder`, and the installer's per-file SHA-256 check before each run. FluidAudio 0.18.6 with the `Diarizer` trait only, as in the app. |
| Compute units | Encoder and decoder on CPU + Neural Engine, as in the app |

All 22 Cohere files matched the pinned sizes and SHA-256 digests. The first
download of the 3.9 GB 2.0 encoder was damaged in transit (same size, different
digest, 177,376 bytes differing); the digest check rejected it and a second
download matched. The size-only check the settings screen uses would have
called that file installed; the digest check that runs before every decode is
what caught it.

## Clips

| Set | Language | Clips | Audio | Source |
|---|---|---|---|---|
| FLEURS dev | Korean | 50 | 616.6 s | Google FLEURS (`google/fleurs`, `ko_kr`), CC-BY 4.0 |
| FLEURS dev | English | 50 | 466.3 s | Google FLEURS (`en_us`), CC-BY 4.0 |
| FLEURS dev | Japanese | 50 | 667.7 s | Google FLEURS (`ja_jp`), CC-BY 4.0 |
| Help sample | Korean | 1 | 76.3 s | `ios/Taption/Resources/HelpSample/finalier_sample_ko_16x9.mp4` + its reference SRT (18 lines) |
| Help sample | English | 1 | 71.2 s | `finalier_sample_en_16x9.mp4` + its reference SRT (18 lines) |

FLEURS: Conneau et al., "FLEURS: Few-shot Learning Evaluation of Universal
Representations of Speech", Google, CC-BY 4.0. The first 50 distinct sentences
of each dev split by file name. The data stays on the work volume and is not in
the repository.

Limits of these clips:

- FLEURS is read speech, one sentence per clip (about 9 to 13 s), recorded
  indoors. It is not what users shoot: no music, no distance, no overlap.
- The help samples are ElevenLabs synthetic narration, cleaner than real speech.
- No Japanese clip with a reference exists in the repository; Japanese is
  FLEURS only.
- The Korean FLEURS references print unspoken Latin spellings in brackets
  ("마키 크레젤(Maciej Krezel)"), which raises every engine's Korean error by
  the same amount. Read the Korean numbers against each other, not as absolutes.
- No real video with background sound, several speakers or long continuous
  speech was measured.

## Accuracy

CER: character error rate, punctuation and spaces removed, NFKC, lower case.
WER: word error rate, same normalisation. Lower is better. Japanese has no
word spacing, so only CER is given.

| Set | Metric | Cohere Nano | Cohere 2.0 | WhisperKit turbo |
|---|---|---|---|---|
| FLEURS Korean (50) | CER | 6.68 % | **5.86 %** | 7.42 % |
| FLEURS Korean (50) | WER | 12.32 % | **10.65 %** | 15.53 % |
| FLEURS English (50) | WER | 4.65 % | **3.70 %** | 5.79 % |
| FLEURS English (50) | CER | 2.48 % | **1.75 %** | 3.05 % |
| FLEURS Japanese (50) | CER | 3.00 % | **1.72 %** | 9.99 % |
| Help sample Korean, speech sections | CER | **5.19 %** | **5.19 %** | 9.09 % |
| Help sample Korean, one 76 s section | CER | 7.14 % | 7.47 % | 9.09 % |
| Help sample English, speech sections | WER | 5.19 % | **1.48 %** | 2.96 % |
| Help sample English, one 71 s section | WER | 5.19 % | **1.48 %** | 2.96 % |

Sentences with no error at all, FLEURS, out of 50: Korean 25 / 31 / 27,
Japanese 22 / 30 / 16 (Nano / 2.0 / WhisperKit).

The WhisperKit column is the engine with its default decoding and the language
pinned, **not the app's full Whisper pipeline**. The app adds speech detection
and its own filters before and after the model. That matters here: WhisperKit
added a closing phrase nobody said ("ありがとうございました", "감사합니다") in 16 of
the 154 clips, which is a large part of its Japanese error. The app's pipeline is built
to remove exactly that, so the app's real gap to Cohere is smaller than this
table shows, and how much smaller was not measured.

"Speech sections" for the help samples are silence-split ranges
(`ffmpeg silencedetect`, -35 dB, 0.35 s), standing in for the app's speech
detection, which was not run. "One section" hands the whole clip over as a
single range so that the 35 s / 5 s window stitching is exercised.

## Speed and memory (Mac)

| | Cohere Nano | Cohere 2.0 | WhisperKit turbo |
|---|---|---|---|
| Model load, first time on this Mac | 50.0 s | 50.0 s | 151.7 s |
| Model load, later runs | 0.3 to 0.5 s | not measured | not measured |
| Processing time / audio length, FLEURS | 0.024 (about 40x real time) | 0.99 to 1.41 (slower than real time) | 0.071 to 0.087 |
| 2,046 s of audio, all clips | 53 s | 3,307 s | 154 s |
| Peak memory footprint of the process | 0.59 GB | 4.28 GB | 0.30 GB |
| Peak resident size | 0.49 GB | 3.53 GB | 0.69 GB |

- Process figures from `/usr/bin/time -l`. Memory the Neural Engine holds
  outside the process is not in them, for any engine.
- The Mac was not idle. Nano started at load average 47 (falling), 2.0 ran with
  17 to 22 GB of swap already in use by other projects, WhisperKit at load 13.
- **The 2.0 speed is a memory-starved number.** The run made 49 million page
  faults and spent more system time than user time; a 2 s section cost about
  24 s, the same as a 30 s one, which is the cost of paging 4 GB of weights
  back in for each decode. On a machine with free memory 2.0 should be much
  faster; that was not measured. What is measured is that 2.0 needs 4.28 GB
  and that a 16 GB Mac busy with other work cannot give it that. Free memory
  on the Mac fell to 26 % at the lowest and the watchdog (stop below 8 %) did
  not fire.

## Repetition, cut-off and subtitle lines

| | Cohere Nano | Cohere 2.0 | WhisperKit turbo |
|---|---|---|---|
| Model windows decoded | 201 | 201 | n/a |
| Windows decoded again for a repetition loop | 0 | 0 | n/a |
| Windows that ran out of token budget | 0 | 0 | n/a |
| Repeats collapsed by the guard | 0 | 0 | n/a |
| Window seams with no shared text | 0 of 4 | 0 of 4 | n/a |
| Clips ending early (text under 75 % of reference, checked by hand) | 0 | 0 | 0 |
| Clips with a closing phrase nobody said | 0 | 0 | 16 |
| Subtitle lines, FLEURS (150 reference sentences) | 172 | 171 | 241 |
| Subtitle lines, help sample Korean (18 reference lines) | 25 | 25 | 20 |
| Subtitle lines, help sample English (18 reference lines) | 21 | 21 | 13 |

Three clips were listed as "under 75 % of the reference" and all three are the
bracketed Latin spellings in the Korean references, not lost speech.

Seen in the text, not counted by any guard:

- A single doubled word that is not a loop: Nano "자동 자동 자막", "With, with",
  2.0 "단어 단어를". The guard leaves one repeat alone on purpose (people do
  repeat a word); these came from the model.
- The product name is not known to either model: "Final Year", "Final Ear",
  "파이널리어" for FINALiER. WhisperKit misses it too. The app's word-fix
  learning is the existing answer.
- Cohere writes "S S R T" for "SRT" in Korean.

## A defect found and fixed: the full stop at a window seam

With one section longer than 35 s, the earlier window's audio stops inside a
sentence and both models close that sentence with a full stop the speaker never
made: "Every line snaps to an exact frame so." / "nothing drifts.",
"모든 줄이 정확한 프레임에." / "맞아서 싱크가 밀리지 않아요.". The stitcher kept
the earlier window's copy of the last shared word, full stop included.

Fix (`CohereTranscribeTextStitcher.stitch`): when the later window's copy of
the last shared word does not end a sentence, that copy is kept instead. A
sentence that really ends at the seam is left as it was. After the fix the same
clips read "Every line snaps to an exact frame" / "so nothing drifts." and
"모든 줄이 정확한" / "프레임에 맞아서 싱크가 밀리지 않아요.".

What the fix does not change: a sentence that crosses a seam is still shown as
two subtitle lines, split at the middle of the overlap. Joining it into one
line needs a time for the join that the engine does not give; this is recorded
as an open item, not solved. It only arises when one speech section is longer
than 35 s without a pause.

## Reading

- On these clips both Cohere models are at least as accurate as the WhisperKit
  engine in all three languages, and clearly better in Japanese. The
  comparison is against the bare engine, so it overstates the gap to the app.
- Nano is the practical one: 0.59 GB, about 40x real time on the Mac, and it
  already beats the comparison engine on these sets.
- 2.0 is more accurate than Nano by 0.7 to 1.3 points of CER, and costs
  4.28 GB. On a 16 GB Mac under load it ran slower than real time. The 12 GB
  gate in the app is not confirmed by this; it has to be measured on an iPad
  with 12 GB or more before 2.0 is offered there.
- No repetition loop and no token-limit cut-off occurred in 402 windows, so the
  retry and split paths were not exercised by a real model. They remain covered
  by mock tests only.

## Files

Work volume (not in the repository): `/Volumes/CTR1208A03/measure/` holds the
tool (`tool/`), the scripts (`fetch_cohere.py`, `prep.py`, `score.py`), the
models, the FLEURS data, per-clip outputs (`out/*.json`) and logs (`logs/`).
`measure_scores.json` beside this file is the scored table as data.
