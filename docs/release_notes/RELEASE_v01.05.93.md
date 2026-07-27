# Taption 01.05.93 (625)

- Release app version: `01.05.93`
- Document version: `01.05.93-ios`
- App build number: `625`

## Exact scrub-release diagnosis and completed-frame reuse

- Reuses the final completed intermediate AVPlayer seek when finger-up requests
  the same exact frame with the same zero tolerance.
- Avoids submitting a duplicate long-GOP random-access decode after the player
  has already completed that exact frame.
- A different target, a different tolerance or any newer in-flight seek still
  follows the existing exact preemption and decoder-completion path.
- DEBUG physical-device evidence records whether release reused a completed
  seek, preempted an active seek, waited for it or issued a new seek.
- The release probe separates synchronous request-return time, the AVPlayer
  decoder callback latency and the total main-actor continuation interval.
- A diagnostic runtime override can isolate AVPlayer forward-buffer policy
  without changing exact seek tolerance or timeline synchronization.

## Validation

- On the physical 120 Hz iPad and the 643-subtitle, two-clip
  `How-to-Filter...` project, all five default-path lanes kept exact immediate
  release commits, subtitle text, clip coverage and retained playback
  synchronization. Repeated 50% lanes stayed at or below 7.98 ms; 100% stayed
  at 7.90 ms.
- The 0% lane recorded p95 4.46 ms with one 14.28 ms display interval, so that
  first-exposure check remains open.
- Release request work took 1.58–1.99 ms, while the corresponding AVPlayer
  exact-seek decoder callback took 199–209 ms. All five decoder-settle lanes
  remain over the separate 100 ms gate.
- Fast-startup and zero-forward-buffer A/B runs remained at 201–216 ms. The
  next optimization therefore requires a seek-optimized NLE per-clip preview
  asset; original source and export timing remain authoritative.
