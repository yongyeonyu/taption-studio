# STT3PC1206 — auto caption sits at 3 % on the iPad (recurrence)

Owner report 2026-12-06 23:05 KST: "자막 생성시 3%에서 멈추는 이슈 또 있네"
(iPad, build and model not stated).

## What 3 % is

`WhisperMenuContinuedPreparationStage.modelPreparationStarted` publishes 0.03
as the auto caption progress of the continued-analysis task. The next value
(0.06) comes only when the speech model is loaded. So "3 %" means the run is
waiting for the model.

## Earlier occurrences

- 2026-07-14, iPhone (`docs/validation_evidence/iphone_background_autocaption_prewarm_20260714.md`,
  commit `44abcc643`): recognition awaited a passive `.background` prewarm
  forever. Fix then: no passive prewarm on Phone; the Pad kept awaiting the
  prewarm task.
- 2026-11-29, iPad, 378 (`ios/Reports/PLYSTT1129/20261129-224902-ipad-latest.jsonl`,
  read for another bug and not recorded as this one): Large v3
  (`openai_whisper-large-v3-v20240930_626MB`), `whisperkit_cache_hit=false`,
  `whisperkit_prepare_elapsed_sec=288.76`. Run 1 logged
  `whisper_menu_model_prewarm_await_started` at 13:39:31Z and nothing else
  until the owner stopped it at 13:41:45Z; `continued_analysis_expired` at
  13:40:38Z (67 s without progress, app active). Run 2 waited another 119 s on
  the same load and then completed. Not a hang: a 289 s cold load with the
  value fixed at 3 %.

## Cause

Confirmed from the November log (mechanism 1) and from reading the source
(mechanism 2). Today's occurrence is not confirmed: the iPad log pull failed
(`pull.log`: CoreDevice error 4000, connection reset; the iPad was paired but
not reachable).

Owner, 2026-12-07 00:04 KST: waited more than five minutes and it stayed at
3 %. That is longer than the 289 s load of November, so mechanism 2 (or a
load restarted by a memory-pressure release, not examined) is more likely
than mechanism 1 for this occurrence. Still unconfirmed without the log; the
iPad stayed "available (paired)", not connected, at 00:05 KST.

1. A cold model load takes minutes (289 s for Large v3) and publishes no
   progress. The value stays at 3 %, the status line says only "Auto Caption
   running", and the system expires the continued-processing task. A cold
   load follows a fresh install, which is why it comes back with each new
   build.
2. On the Pad the run awaits the passive prewarm task. That task waits in a
   loop until `whisperMenuPassivePrewarmIsEnabled` allows optional work: no
   critical interaction, no open timeline drag session, thermal below
   `.critical`. While any of these holds, the user's run waits with it, with
   no bound and no log line.

Not addressed: `BackgroundAnalysisCheckpointPolicy.checkpoint()` at the start
of `prepareSmallModel` waits for the touch gate. A source that never clears
the gate would stall every analysis; no evidence of that yet, and the new
diagnostic reports the gate.

## Change

- `ContentViewModel+WhisperMenuRecognition.swift`
  - `whisperMenuPassivePrewarmIsEnabled(... recognitionWaiting:)`: a waiting
    recognition run opens the gates (Pad only). The run sets
    `whisperModelPrewarmRecognitionDemand` while it awaits the task; a stop or
    a prewarm cancel clears it.
  - `WhisperMenuContinuedPreparationStage.modelPreparationProgress(elapsed:)`:
    progress rises from 0.03 towards, never reaching, 0.06 during the load. A
    2 s heartbeat publishes it.
  - `whisper_menu_model_prepare_waiting` every 15 s: elapsed, prewarm task
    present, awaited by recognition, touch gate, interaction critical, edit
    active, thermal state.
- `ContentViewModel+WhisperRecognitionExecution.swift`: the status line shows
  the existing string "Loading speech model" (음성 인식 모델 불러오기) during
  the load and returns to its previous text after it.
- `ContentViewModel.swift`: `whisperModelPrewarmRecognitionDemand`.
- Tests in `ContentViewModelTests+WhisperMenu.swift`:
  `whisperPassivePrewarmRunsForAWaitingRecognitionDespiteItsGates`,
  `whisperModelPreparationProgressRisesWithTheWaitBelowPrepared`.

The load itself is not shorter: Core ML specializes the model on first load.

## Acceptance

- Unit: the two tests pass, and fail with the fix disabled.
- Source-pinned suites still pass (`ContentViewModelTests`,
  `ThermalWorkloadPolicyTests`, `AutoCaption*`).
- iPad: on a fresh install with Large v3, the percentage moves during the
  load, the status line reads 음성 인식 모델 불러오기, the run completes, and
  the log has `whisper_menu_model_prepare_waiting` rows.

## Evidence

- `unit1.log`, `unit1.xcresult` (worktree at `origin/main` 0d0db4c60 plus this
  change, iPad simulator): 878 tests in 6 suites passed
  (`ContentViewModelTests`, `ThermalWorkloadPolicyTests`,
  `AutoCaptionMergedMenuTests`, `AutoCaptionPanelUnifiedModelListSourceTests`,
  `AutoCaptionMenuOwnerBatchTests`, `AutoCaptionMenuOwnerBuild38Tests`),
  including both new tests.
- `disabled1.log`: with the gate bypass and the progress curve disabled, both
  new tests fail (4 and 2 issues).
- `unit1-resolve-fail.log`: first attempt, the worktree lacked the
  `finalier-kit` link; no test ran.
- `pull.log`: failed iPad log pull.

## Remaining gates

- Today's iPad log, to confirm which mechanism the owner hit (iPad
  unavailable on 2026-12-08 09:30 KST).
- iPad observation on the next installed build (`ACTION_ITEMS.md`, BUG-016).
- No device or Release build was made for this change.
