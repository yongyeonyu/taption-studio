# RELEASE v01.03.39

Release app version: `01.03.39`
Document version: `01.03.39-ios`
App build number: `371`

Status: `KEYBOARD_RESPONDER_OWNER_CLEANUP` / `FOCUSED_TESTED` / `CONNECTED_IPAD_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Removed the delayed responder-chain-wide keyboard-hide sweep and the second
  screen-level global resign dispatched during the same terminal edit exit.
- Removed the retention representable's independent asynchronous
  first-responder claim/resign loop. The navigation controller is now the sole
  owner of retention-field responder transitions.
- Collapsed three duplicate retention-field `becomeFirstResponder()` callsites
  behind one guarded controller helper.
- Removed the edit-exit fallback that explicitly resigned the visible text view
  and immediately retried the hidden field, which could create a
  keyboard-down/keyboard-up gap.
- Kept only required responder transitions: focused text input acquisition,
  explicit pencil/system-hide release, retention transfer across row
  replacement, and lifecycle teardown when the retention view itself leaves.
- Added a source contract preventing delayed/global responder fallbacks and
  duplicate hidden-field claims from returning.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.39`).
- Connected-iPad version checkpoint: **1/1 PASS**:
  `ios/Reports/Tests/v371-version-pin-device-20260718T185308Z.xcresult`
- Source single-owner contract: **27/27 PASS**:
  `ios/Reports/Tests/v370-keyboard-responder-owner-source-rerun-20260718T184911Z.xcresult`
- Connected-iPad navigation-controller tests: **50/50 PASS**:
  `ios/Reports/Tests/v370-keyboard-responder-controller-device-20260718T185000Z.xcresult`
- Connected-iPad hide/navigation/input-scene policy tests: **87/87 PASS**:
  `ios/Reports/Tests/v370-keyboard-responder-policy-device-20260718T185109Z.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/v371-generic-build.log`
- Connected-iPad device build: PASS:
  `ios/Reports/Logs/v371-device-build.log`
- A physical XCUITest attempt built successfully but did not enter product
  automation because Xcode timed out enabling Automation Mode:
  `ios/Reports/BetaDeviceTest/v370-physical-soft-keyboard-contract-20260718T183353Z/`.
  This infrastructure failure is not counted as product behavior proof.
