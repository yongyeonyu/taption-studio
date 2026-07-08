# NLE C21 Device Proof Unavailable Checkpoint - 2026-06-26

## Summary

After C20, Dex attempted the required connected-device proof gate.

Physical devices are visible but unavailable, and no current iCloud Taption log
was found from the local Mac. Therefore the complete NLE transition cannot be
claimed yet.

## Device Check

Command:

`cd ios && Scripts/list_test_devices.sh`

Result:

- iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`: `unavailable`
- iPhone 14 Pro `C44AF739-127D-572D-AD83-417C7E879045`: `unavailable`
- available simulator fallback exists, but simulator proof cannot replace real
  iPad 120Hz/CPU/blur/keyboard proof.

## iCloud Log Check

Command:

`find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -3`

Result:

- no latest Taption iCloud log path was returned.

## Proof Boundary

C0-C20 non-device gates and simulator/generic-build checks are useful, but the
goal remains open until connected-iPad logs/screenshots prove:

- display FPS remains device-max, especially 120Hz on iPad Pro;
- AVPlayer observer FPS stays source-bound;
- playback CPU and frame drops improve;
- frame-X cache rebuilds do not happen every playback tick;
- timeline blur/jitter and keyboard/focus behavior preserve the v01.00.15 UX.
