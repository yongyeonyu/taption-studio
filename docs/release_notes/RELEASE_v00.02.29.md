# Taption 00.02.29 (232)

- Release app version: `00.02.29`
- Document version: `00.02.29-ios`
- App build number: `232`
- Requests: `BGR920A001`, `AVS920D001`, `REL920D001`

## Changes

- Subtitle-burned video export now has an app-wide persistent job owner, project locking, immutable render inputs, frame-range checkpoints, resume, continuous audio processing, format-specific assembly, and result-delivery recovery.
- Export status and controls remain available across editor navigation. Timing traces separate reader, submitted, encoded, appended, and final-file measurements.
- Near-unit edited audio uses varispeed resampling within the existing clock-normalization bound; larger retimes retain spectral processing. Video FPS is unchanged.
- Added independent content fixtures, negative controls, output-format timing checks, and checkpoint/delivery XCTest coverage.

## Evidence status

- Candidate 231 (`00.02.28`) is the previously installed device build; its installation does not prove this source snapshot.
- Candidate 231 AVS full matrix: 13 executed, 12 passed, 1 failed, 0 skipped. The remaining failure is a 44.1 kHz video Reader timeout; Photos playback observation is unverified.
- Candidate 232 focused BGR XCTest, device install/readback, and physical behavior are pending at this source cut. Earlier 20/20 BGR results were from a prior source snapshot.
- Product-entitlement background GPU operation, lock/relaunch recovery, complete MOV/WebM output, and Photos style/playback observation remain separate gates.
- TestFlight upload was not requested or performed.
