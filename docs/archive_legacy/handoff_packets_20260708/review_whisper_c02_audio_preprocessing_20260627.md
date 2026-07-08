# Whisper C02 Audio Preprocessing & Verification Review (QA/False-Confidence)

- **Date**: 2026-06-27
- **Reviewer Role**: 서린 (QA / False-Confidence / Fixture Truth)
- **Target Files**:
  - [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
  - [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
  - [WhisperDeviceProofRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift)
  - [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
  - [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
  - [ContentViewModel+WhisperDeviceProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperDeviceProof.swift)
  - [WhisperRecognitionSkeletonTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift)

---

## 1. Denoise & Clear-Voice Preprocessing Mechanism Analysis

The newly introduced preprocessing mode `preprocessingMode == .denoisePlusClearVoice` operates via CPU-bound buffer manipulation:
- **Noise Gate**: Compares absolute sample value against `denoiseThreshold` (calculated as `min(noiseGateMaximumAmplitude(0.018), max(0.001, rms * noiseGateRMSRatio(0.35)))`). Samples below this threshold are scaled by `noiseGateAttenuation(0.55)`.
- **Gain (Clear Voice)**: Adjusts gain scale using a target speech RMS (`targetSpeechRMSDBFS = -21`). Gain scale is bounded by `maxGainDB(9)`.
- **Limiter Guard**: Clamps sample value between `-peakCeiling` and `peakCeiling` (calculated from `peakCeilingDBFS = -1`).

### Performance & GPU Path Mismatch:
The code iterates sequentially through raw Float arrays on the CPU:
```swift
for frameIndex in 0..<frameLength {
    var sample = Double(samples[frameIndex])
    if mode.appliesDenoise, abs(sample) < denoiseThreshold {
        sample *= settings.noiseGateAttenuation
    }
    sample *= gain
    sample = min(max(sample, -peakCeiling), peakCeiling)
    samples[frameIndex] = Float(sample)
}
```
This sequential loop on floating point elements runs for the entire duration of the extracted clip (default up to 180 seconds at 16kHz).
- **Issue**: Running sequential CPU loops in the audio pipeline under high-refresh 120Hz display modes blocks main threads or causes scheduling hiccups.
- **Remediation**: Transition these loops into vectorized Accelerate vDSP primitives (`vDSP_vsmul`, `vDSP_vclip`, etc.) to utilize SIMD cores.

---

## 2. Metric Logging & False Confidence Risk in Metrics Propagation

- **Metrics Collection**: Metrics (RMS, Peak, Gain, Limiter application) are parsed into `WhisperRecognitionAudioProcessingMetrics` and logged via `AutomationLogger`.
- **Negative DBFS Infinity Hazard**:
  The DBFS calculation is written as:
  ```swift
  private func dbfs(from amplitude: Double) -> Double {
      guard amplitude > 0 else { return -120 }
      return max(-120, 20 * log10(amplitude))
  }
  ```
  While there is a safe guard for `amplitude <= 0` returning `-120`, if noise gate attenuation repeatedly squashes silent segments close to zero, arithmetic precision drops. This can generate sudden fluctuating DBFS drops that pollute the average `outputRMSDBFS` metrics during streaming window packages.
- **Progressive Stream UI Loss**:
  During progressive recognition, `ContentViewModel` uses `applyWhisperProgressiveSnapshot` to update `statusMessage`. However, if the stream terminates with cancellation, `statusMessage` remains stuck at its last progressive value (e.g. `Recognition 78% · 24 draft rows`). The cancel catch path under `performWhisperMenuRecognition` updates `statusMessage` to `"Recognition stopped."` but fails to update internal `whisperRecognitionMenuState` properties back to a consistent idle state synchronously, causing a temporary UI state lock.

---

## 3. Source & Playback Mutation Risk

- **Is Source Media Protected?**
  Yes. The pipeline reads the original asset `AVURLAsset(url: request.sourceMediaURL)` and outputs to a temporary directoryCAF file (`WhisperRecognition-UUID.caf`). It does NOT modify the underlying source video file (`modifiesSourceMedia = false`) or original playback lane audio track directly.
- **Storage Leak (Explicit GC Failure)**:
  `TaptionTemporaryWorkspace` accumulates `.caf` files on every STT run. Although `deletesTemporaryAudioOnClose` is true in the plan, there is **no explicit cleanup seam** inside `WhisperKitRecognitionRuntime` or `WhisperDeviceProofRunner` that purges `WhisperRecognition-*.caf` and `WhisperRecognitionProcessed-*.caf` if the transcription fails, cancels, or when `ContentViewModel` is deallocated.
  - **QA Warning**: Heavy storage build-up of raw/processed CAF buffers inside sandbox folders will occur on device.

---

## 4. Verification & Test Gaps

- **Synthetics vs. Real-World Proof**:
  `WhisperRecognitionSkeletonTests.swift` uses a mock synthesis voice block (`writeSyntheticVoiceFixture`) at 44.1kHz. This is robust for unit tests, but does not capture high-background-noise dynamics, codec extraction errors (e.g., audio track missing metadata on compressed HEVC containers), or low-power state behavior under real device conditions.
- **Missing Integration Assertion**:
  There are no automated assertions verification checks validating that `AutomationLogger` fields like `audio_preprocessing_input_rms_dbfs` and `audio_preprocessing_gain_db` actually fall within expected normal ranges during the progressive run tests.

---

## 5. Architectural & QA Recommendations for Dex

1. **vDSP Conversion**: Replace manual CPU floats iteration with `vDSP` vectorized arithmetic inside `processSamples` to resolve main-thread processing bottlenecks during 120Hz display sweeps.
2. **In-Memory Buffer Path**: Feed processed buffers directly to WhisperKit decoding runtime from memory, eliminating disk I/O latency for temporary CAF writes.
3. **Explicit Cleanup Sentinel**: Add a lifecycle hook that guarantees file deletions inside `TaptionTemporaryWorkspace` during tasks cancellation/failures.
4. **Interactive Metrics Guard**: Add assert validations checking that DBFS scaling metrics do not decay into `-120` noise limits under silent media inputs.
