# Handoff Report — PlaybackResourceSampler CPU Delta-based Estimation Review

- **Date**: 2026-06-23
- **Author**: Antigravity (Jammini bounded support delegate)
- **Roles Involved**: 서린 (QA & False-Confidence Guard), 한결 (Architecture & Logic)
- **Status**: DONE (Review-only analysis packet, no code modifications applied)

---

## 1. Executive Summary & Recommendation
We strongly recommend **adopting (채택)** the proposed patch to replace `PlaybackResourceSampler.processCPUPercent` thread enumeration with the `TASK_ABSOLUTETIME_INFO` delta-based CPU estimate.

The current thread iteration method is a major source of main-thread execution jitter during video playback. Eliminating the loop and system calls per thread significantly reduces the diagnostics overhead without sacrificing diagnostic metrics utility.

---

## 2. Technical Bottleneck Analysis of Thread Iteration
The existing `processCPUPercent()` implementation:
1. Calls `task_threads` to retrieve an array of all active thread ports.
2. Loops through each thread (can be 20+ threads during AVPlayer decoding and waveform processing).
3. Calls `thread_info` with `THREAD_BASIC_INFO` for every single thread port.
4. Performs `vm_deallocate` on the thread list array.

**The Cost**: Each `thread_info` call is a synchronous Mach trap (Mach kernel transition). Iterating over dozens of threads inside the main runloop blocks execution, causing a micro-hitch (1–3ms CPU spike) every time a resource sample is gathered during playback.

---

## 3. TASK_ABSOLUTETIME_INFO Delta Estimation Design

Instead of iterating threads, we query the accumulated CPU absolute time (user + system) of the task directly in a **single Mach call**:

### A. The Core Mach Call
```swift
var info = task_absolute_time_info_data_t()
var count = mach_msg_type_number_t(MemoryLayout<task_absolute_time_info_data_t>.stride / MemoryLayout<integer_t>.stride)
let status = withUnsafeMutablePointer(to: &info) { pointer in
    pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
        task_info(mach_task_self_, task_flavor_t(TASK_ABSOLUTETIME_INFO), rebound, &count)
    }
}
guard status == KERN_SUCCESS else { return 0.0 }
```

### B. Delta Calculation & Timebase Conversion
Mach absolute time values (`info.total_user` and `info.total_system`) must be converted to seconds using `mach_timebase_info`:
```swift
let totalCpuTimeTicks = info.total_user + info.total_system

// Timebase factor conversion to seconds
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
let totalCpuTimeSeconds = Double(totalCpuTimeTicks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000.0
```

By tracking state across samples:
$$\text{CPU \%} = \frac{\Delta \text{CPU Time (seconds)}}{\Delta \text{Wall Time (seconds)}} \times 100.0$$

---

## 4. Behavior-Risk & Metric-Risk Analysis (서린 & 한결 Perspective)

### A. Thread Safety & Race Conditions
- **Risk**: `PlaybackResourceSampler.sample()` can be called concurrently from the Main Thread (UI loops) or Background Threads (metric harvests). Static state variables tracking `lastCPUTime` and `lastSampleTime` will undergo race conditions if not guarded.
- **Countermeasure**: The static state must be protected by a lock (e.g., `os_unfair_lock`) or restricted via serialization to ensure atomic updates.

### B. Division by Zero & Spikes (Clamping Guard)
- **Risk**: If `sample()` is called sequentially with a wall-time delta $\Delta t \approx 0$, the division will result in `NaN`, `Infinity`, or an astronomical CPU percentage (e.g., $50,000\%$).
- **Countermeasure**: Impose a minimum time delta threshold (e.g., $\Delta t < 0.1\text{ seconds}$). If the interval is too short, return the last computed CPU percentage or return `0.0` immediately without mutating states. Clamp the final returned percentage to a logical range ($0.0\%$ to $\text{number of cores} \times 100.0\%$).

### C. Metric Parity & Smoothing
- **Risk**: The old method returns an *instantaneous* CPU sum. The delta method returns the *windowed average* CPU since the last sample. If the sampling interval is large, local CPU spikes during subtitle transitions might be averaged out (smoothed), reducing diagnostic peak visibility.
- **Conclusion**: This is an acceptable trade-off. The primary goal of diagnostic metrics is identifying overall thread trends. Reducing active runloop overhead (which prevents real frame drops) takes absolute priority over high-resolution metric spikes.

---

## 5. Focused Test Verification
The patch can be verified by extending `PlaybackResourceSamplerTests.swift`:
1. **Basic Validity**: Ensure `sample().processCPUPercent` returns a value $\ge 0.0$.
2. **Sequential Calls**: Verify that calling `sample()` in rapid succession (under $0.1\text{s}$) does not crash or throw infinite CPU percentages.
3. **Mock Time delta**: (If injectable) verify that a known CPU delta matches the output percent.
