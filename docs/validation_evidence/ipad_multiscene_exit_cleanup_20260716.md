# iPad multiscene Exit cleanup — 2026-07-16

## Result

- Candidate: `01.02.70 (302)` on `phase1`.
- Status: `PASS` for the requested physical iPad S gate.
- TestFlight: not uploaded; retained latest TestFlight remains separate.

## Failure and fix

`UIApplication.connectedScenes` did not include every persisted window. The
SpringBoard hierarchy exposed one Taption card plus a hidden-windows pill while
the app reported one connected scene and two open sessions. Direct destruction
of that disconnected session failed because no live scene handle existed.

The final implementation snapshots `UIApplication.openSessions`, retains the
foreground hosting session, and processes every secondary sequentially. A
secondary is activated through `requestSceneSessionActivation`, destroyed only
after it becomes foreground-active, and observed until its open session is
gone. The retained hosting session is then reactivated. All operations use
public scene APIs; `Darwin.exit` and private suspend selectors remain absent.

The iPad target also drops the full-screen-only declaration and supports every
iPad orientation so the declared SwiftUI multiwindow surface can be exercised.
The Phone orientation mask remains unchanged.

## Automated proof

- `git diff --check`: PASS.
- `ios/Scripts/validate_version.sh`: `Version OK: 01.02.70`.
- Focused AppExit and Pad/Phone orientation unit tests: `14/14 PASS`:
  `ios/Reports/TestResults/phase1-s-v302-focused-units.xcresult`.
- Generic iOS build-for-testing: PASS:
  `ios/Reports/Logs/phase1-s-v302-generic-build-for-testing.log`.
- M5 simulator real two-session UI gate: `1/1 PASS`:
  `ios/Reports/TestResults/phase1-s-multiscene-simulator-20260716T0610Z.xcresult`.
- Connected iPad physical UI gate: `1/1 PASS`, duration 36.676 seconds:
  `ios/Reports/TestResults/phase1-s-v302-ipad-multiscene-physical.xcresult`.
- Physical runner log:
  `ios/Reports/Logs/phase1-s-v302-ipad-multiscene-physical.log`.
- Installed app readback: `com.taption.app`, version `01.02.70`, build `302`.

The physical test creates a real second SwiftUI scene from a user-event tap,
then taps the product Exit button. Its fail-closed assertions require:

- pre-exit connected/open sessions: `2/2`;
- post-exit connected/open sessions: `1/1`;
- Exit snapshot/destruction request/error: `2/1/0`;
- retained Taption scene foreground and Home UI reachable;
- SpringBoard hidden-windows pill absent;
- exactly one Taption app-switcher card.

The xcresult retains the SpringBoard hierarchy and a 1366x1024 final screenshot.
The screenshot was exported and reviewed on the Mac; it shows the retained
Taption Home/editor surface after Exit. This closes automated physical behavior
and direct artifact review, while remaining distinct from an owner manual touch
session.

## Proof boundaries

- Xcode emitted DeviceSupport/LLDB metadata warnings, but the physical test
  executed and its xcresult reports `Passed`; these warnings are not product
  failures.
- Build/install/readback, automated runtime behavior, reviewed screenshot and
  TestFlight status are reported separately.
- V2 project-popup appearance and O2 canvas/popover z-order retain their own
  phase gates and are not inferred from this S result.
