# Continued analysis background gate — 2026-07-13

## Result

- Latest runtime artifact: iCloud `TaptionLogs-20260713-124940.txt.gz`, iPadOS 26.5 build `01.02.17 (249)`.
- `BGContinuedProcessingTaskRequest` registration, submission and system start: PASS.
- User-visible failure root cause: Auto Caption's Whisper mel model submitted GPU work after Home and Core ML returned `kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted` at `2026-07-13T03:23:48.208Z`.
- Clip Analysis is independent: the later scan completed `317` splits with status `ok`.
- Current source fix: every WhisperKit stage uses CPU + Neural Engine from model construction onward; no stage requests GPU.
- Source proof: focused compute-policy/start-log tests `2/2 PASS`; generic iOS build PASS.
- Final Home/lock/app-switch completion proof: OPEN until the candidate is installed on a physical iPad or iPhone.

## Causal evidence

- The failing session registered, submitted and started continued processing before recognition failed, rejecting scheduler registration as the cause.
- The failure appeared immediately after the scene entered the background and names GPU background permission explicitly.
- Switching compute only after background entry would be too late for an already-running Core ML window. `WhisperKitRecognitionComputeMode.continuedAnalysisSafe` therefore fixes mel, audio encoder and text decoder to `.cpuAndNeuralEngine` when the model is created.
- The shipping provisioning profile does not include Background GPU Access. This no longer blocks correctness; it remains an optional future acceleration capability.

## Artifacts

- iCloud: `TaptionLogs-20260713-124940.txt.gz`
- Focused result: `ios/Reports/XCResult/background-auto-caption-compute-current.xcresult`
- Focused log: `ios/Reports/Logs/background-auto-caption-compute-focused-tests-current.log`
- Generic build: `ios/Reports/Logs/background-auto-caption-compute-generic-build.log`
- Historical cut-continuation reference: `ios/Reports/XCResult/continued-analysis-background-detached-220.xcresult`

## Acceptance boundary

Install the bumped candidate and run combined Auto Caption + Clip Analysis through Home, lock and app switching. Close the gate only when both components continue reporting progress, finish without a GPU-permission error and retain the expected subtitle/cut results after foreground recovery. User force-quit remains outside the iOS guarantee.
