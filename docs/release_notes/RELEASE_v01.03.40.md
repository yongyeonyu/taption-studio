# RELEASE v01.03.40

Release app version: `01.03.40`
Document version: `01.03.40-ios`
App build number: `372`

Status: `SOFT_KEYBOARD_FOCUS_STABILITY` / `GLOBAL_CANVAS_TAP_RESTORED` / `CONNECTED_IPAD_VALIDATED` / `NOT_UPLOADED`

## Scope

- Treats the live subtitle `UITextView` first-responder state as authoritative
  when SwiftUI publishes a transient `FocusState=false` during a preserving
  trackpad gesture.
- Repairs the parent focus binding without resigning the live text input, which
  prevents a software-keyboard down/up animation during fast or slow timeline
  navigation.
- Keeps explicit pencil and system-keyboard-hide exits authoritative and blocks
  stale focus retries from reopening the keyboard after either terminal exit.
- Restores arbitrary-position global-canvas taps in software-keyboard edit mode
  with an explicit spatial-tap route and a high-priority navigation gesture.
- Adds focused policy, representable, and physical iPad automation coverage for
  pencil entry/exit, system hide, slow/fast trackpad scrubs, rapid previous/next
  navigation, subtitle list scrolling and selection, playback caret restore,
  and global-canvas jumps.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.40`).
- Connected-iPad version checkpoint: **1/1 PASS**:
  `ios/Reports/BetaDeviceTest/v372-release-gate-20260719T0720Z/version-pin.xcresult`
- Connected-iPad focused policy/representable tests: **4/4 PASS**:
  `ios/Reports/BetaDeviceTest/v371-keyboard-final-audit-20260719T0710Z/focused-keyboard-policy.xcresult`
- Host source-level keyboard call audit: **5/5 PASS**:
  `ios/Reports/BetaDeviceTest/v371-keyboard-final-audit-20260719T0710Z/focused-keyboard-callgraph-simulator.xcresult`
- Connected-iPad full software-keyboard interaction contract: **1/1 PASS**:
  `ios/Reports/BetaDeviceTest/v371-keyboard-representable-focus-fix-20260719T0545Z/xcui-keyboard-contract-r16.xcresult`
- Connected-iPad pencil/system-hide exit contracts: **2/2 PASS**:
  `ios/Reports/BetaDeviceTest/v371-keyboard-representable-focus-fix-20260719T0545Z/xcui-keyboard-entry-hide-r18.xcresult`
- Generic iOS build: PASS.
- Connected-iPad device build/install/launch of the source candidate: PASS.
- Pre-bump installed metadata readback was `com.taption.app 01.03.39 (371)`;
  `01.03.40 (372)` installation/readback is the release gate for this commit.
