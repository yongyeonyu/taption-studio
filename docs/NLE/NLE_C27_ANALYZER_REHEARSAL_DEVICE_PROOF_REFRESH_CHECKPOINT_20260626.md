# NLE C27 Analyzer Rehearsal And Device Proof Refresh Checkpoint

Date: 2026-06-26

## Purpose

Re-run the current device-log analyzer fixture suite after C22-C26 and refresh
physical-device/iCloud availability. This checkpoint prepares for the next
real-device log review but does not replace it.

## Validation

- Analyzer fixture rehearsal:
  - command: `cd ios && python3 Scripts/test_analyze_device_timeline_log.py`
  - log: `ios/Reports/Logs/nle-c27-device-analyzer-fixture-rehearsal.log`
  - result: `10` tests passed

The rehearsal covers the current C10/C12/C14/C20 proof guards, including stale
or under-sampled log rejection, display/observer cadence separation, SwiftUI
publish churn, static cache rebuild churn, and frame-X cache rebuild budget
checks.

## Device Availability Refresh

`cd ios && Scripts/list_test_devices.sh` reported:

- iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`: `unavailable`
- iPhone 14 Pro `C44AF739-127D-572D-AD83-417C7E879045`: `unavailable`

Latest iCloud Taption log lookup returned no path:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

## Still Open

- Apply the analyzer to a current real iPad log.
- Prove source FPS, observer FPS, and display cadence separation on device.
- Prove CPU p95/frame-drop improvement versus the broken build 73 range.
- Prove playhead tail/top-border blur and keyboard/focus behavior on hardware.
- Prove AV1/software-codec route behavior on representative real-device media.

## Verdict

C27 closes the non-device analyzer rehearsal. It keeps NLE completion open
because the required real-device/iCloud evidence is still unavailable.
