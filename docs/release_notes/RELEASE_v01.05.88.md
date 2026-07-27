# Taption 01.05.88 (620)

- Release app version: `01.05.88`
- Document version: `01.05.88-ios`
- App build number: `620`

## Overview scrub decoder-completion diagnostics

- Preserves the shipping AVPlayer scrub queue and every exact preview seek
  after the 619 queue-priority experiment did not reproduce consistently.
- Retains the 618 display-phase diagnostics and correlates slow input ticks
  with actual AVPlayer seek issue/completion counts and completion latency.
- Keeps the measurement outside the charged input-to-presentation interval so
  the remaining 0% overview stall can be distinguished from retained timeline,
  subtitle-boundary, and decoder-output work on the physical iPad.
