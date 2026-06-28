DEX_REVIEW_READY
# Handoff Report — Post-Fastpath Full Backend Rebaseline Interpretation Review

## 1. Context & Objective
- **Role**: 서린 (QA/False Confidence/Fixture Truth specialist)
- **Scope**: post-fastpath full backend rebaseline interpretation
- **Goal**: Analyze the recent 60s simulator playback performance metrics, expose potential false-confidence pitfalls, and provide a recommendation on whether to flip the default rendering backend to Metal or retain the feature flag.

## 2. Core Performance Metric Analysis

| Device / Metric | SwiftUI Backend | Layer Backend | Metal Backend |
| :--- | :--- | :--- | :--- |
| **11-inch CPU** | 52.4% | 55.4% | **50.2%** (Lowest) |
| **11-inch Frame Rate (drops)** | 0.00 FPS (0 drops) | 17.92 FPS (3 drops) | 16.67 FPS (1 drop) |
| **13-inch CPU** | **51.7%** (Lowest) | 56.8% | 60.5% |
| **13-inch Frame Rate (drops)** | 0.00 FPS (0 drops) | 23.69 FPS (3 drops) | 16.84 FPS (2 drops) |

## 3. False-Confidence & Technical Pitfalls

### A. SwiftUI "0.00 FPS / 0 drops" Anomalous Metric (Measurement Trap)
- **Symptom**: In both 11-inch and 13-inch simulations, SwiftUI reports `frame 0/drop0` while having a high CPU usage (~52%).
- **Pitfall**: A frame rate of exactly `0` during a 60-second playhead scrubbing run is mathematically impossible unless either:
  1. The playhead did not move (static UI), OR
  2. **[Highly Likely]** The metric harvester failed to capture SwiftUI layer invalidation loops, recording a false-negative frame count that translates into "0 drops" (perfect stability) on paper.
- **Risk**: Relying on the `0 drops` metric to claim SwiftUI is "stutter-free" is a false-confidence trap. The CPU usage remains high at ~52%, indicating heavy background layout/render calculations.

### B. 13-inch Metal CPU Regress & Cadence Drop
- **Symptom**: On the 13-inch simulator, the Metal backend consumes **60.5% CPU** (higher than Layer's 56.8%) and yields only **16.84 FPS** (worse than Layer's 23.69 FPS).
- **Pitfall**: Metal Fast Path and Diagnostics unmounting resolved SwiftUI view invalidation loop churn, but 13-inch canvas simulation introduces high CPU-GPU synchronization overhead (e.g., waiting on Metal Command Buffers or redundant vertex/texture copying).
- **Risk**: Switching the default backend to Metal globally now would regress performance for larger screens (13-inch) in simulator environments, leading to higher battery drain and lower frame rates.

## 4. Recommendation & Deferral Decisions
- **Decision**: **Metal default switch 아직 보류, feature-flag 유지** (Hold Metal default switch, retain feature-flag control).
- **Rationale**:
  1. Metal is not yet performing consistently across screen aspect ratios in simulated environments (13-inch CPU regression & lower FPS).
  2. Simulator Metal emulation (via ANGLE/OpenGL translation layers on macOS host) may skew results compared to ProMotion 120Hz physical hardware.
  3. We must preserve safety gates and continue validating with the feature flag disabled by default, allowing internal testing teams to opt-in before production ship.

## 5. Next Validation Gates (Dex Action Points)
1. **Physical Device Proof**: Run the same 60s scrubbing test on a physical iPad (ProMotion 120Hz) under both Layer and Metal backends to see if the 13-inch CPU degradation replicates on real silicon.
2. **Harvester Audit**: Verify why SwiftUI frame tracking yields 0 FPS in the test suite and fix the `AutomationLogger` hook.
