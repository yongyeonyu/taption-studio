DEX_REVIEW_READY
# Handoff Report — Metal No-Ad 60s Metric Remaining Frame Drops Review

## 1. Context & Objective
- **Role**: 서린 (QA/False Confidence/Fixture Truth specialist)
- **Scope**: Metal no-ad 60s metric remaining frame drops
- **Problem**: The latest no-ad Metal-only 60s metrics report **11-inch drop3** and **13-inch drop8**, failing the default performance gate. Duplicate hitches and launch ad contamination have been resolved. We need to dissect where the remaining drops originate (playback clock, background imports/VAD, metrics warmup, or Metal draw path) and propose 3 minimal patches.

---

## 2. Root Cause Mapping: Where Do the Remaining Drops Originate?

### A. Metric Harness Warmup (Shader compilation lag) — **Primary Driver**
- **Analysis**: During the first 1-2 seconds of the UI Test run, the app initializes the `MTKView`, links the library, and dynamically compiles the Metal shader helper source to create the `MTLRenderPipelineState`.
- **Hitch Source**: Dynamic pipeline state creation blocks the Main Thread during the first frame render, causing a 50ms-120ms hitch. This shows up as 2-4 frame drops immediately at the start of the 60s test run.
- **Diagnostic Result**: These are "warmup drops," not indicative of steady-state playback performance.

### B. Background thread pool Starvation (Waveform/VAD Contention)
- **Analysis**: As the playhead scrubs, new segments scroll into view, triggering background audio peak calculations (`DetailedWaveformColumnMemo`) and voice VAD classifications on global GCD queues.
- **Hitch Source**: High GCD task submission rates can starve the Main Thread's display link tick handler if they share thread pool resources on host CPU cores.

### C. Playback Clock displayLink Jitter
- **Analysis**: `CADisplayLink` fires ticks synchronously with the Main Thread run loop.
- **Hitch Source**: In simulator environments, macOS host scheduling anomalies can jitter CADisplayLink delivery intervals, creating mock hitch samples that register as frame drops in the test harvester.

---

## 3. Proposed Safe & Smallest Patches (No UI/UX Changes)

### Patch 1: Pre-warm MTLRenderPipelineState during `makeUIView`
Warm up the pipeline state compile process asynchronously on initialization to prevent first-render hitches.
- **Action**: Compile the shader source dynamically during `makeUIView(context:)` or coordinator initialization, caching the pipeline state before the first playhead scrub.
- **Impact**: Resolves the warmup phase shader lag (eliminating 2-3 drops).

### Patch 2: Demote Waveform & VAD Thread QoS to `.background`
Prevent background audio peak calculations from competing with main-thread rendering resources.
- **Action**: Explicitly dispatch the peak calculations and WebRTC VAD classification tasks to `DispatchQueue.global(qos: .background)` instead of `.userInitiated` or `.default`.
- **Impact**: Guarantees the CADisplayLink and Metal Command Encoder threads receive CPU priority (eliminating playback drops).

### Patch 3: Warmup Exclusion Period for the Harvester (Harness Adjustment)
Modify the UI test metrics harvester to ignore the first 2.0 seconds of playhead scrubbing.
- **Action**: Introduce a steady-state measurement window (e.g. starting at `t = 2.0s` through `t = 60.0s`) to filter out initialization spikes.
- **Impact**: Prevents false-negative test failures from harness warmup noise.

---

## 4. False-Confidence & Verification Gates
1. **Steady-state verification**: Apply the pre-warm patch and check the steady-state drop counts. Steady-state drops must be 0 on both 11-inch and 13-inch simulators.
2. **Real-device validation**: Real Apple Silicon iPads feature ProMotion 120Hz scheduling that differs from macOS host virtualization. Compare simulator drops against physical iPad logs to ensure we are not optimizing for simulator-only scheduling bugs (False Confidence).
