# RELEASE v01.01.75

Release app version: `01.01.75`
Document version: `01.01.75-ios`
App build number: `207`

## Scope

- Restores visible left-to-right blue progress fill on the iPad Auto Caption
  menu label while recognition advances.
- Standardizes Korean menu spacing as `자동 자막` and `영상 분석`.

## Validation

- Focused presentation and localization tests on the connected iPad: PASS
  (`29/29`, `ios/Reports/Logs/auto-caption-progress-focused-device-207.log`).
- Generic iOS build: PASS
  (`ios/Reports/Logs/auto-caption-progress-generic-build-207.log`).
- Connected iPad recognition progress runtime proof: PASS (`11/11`
  assertions, progress visible at `0.12` and advanced to `0.28`, workflow
  failures `0`) in
  `ios/Reports/BetaDeviceTest/auto-caption-progress-207-20260712T094727Z/`.
- The runtime plan did not emit a screenshot artifact; visual color proof is
  therefore not claimed separately from the connected-device progress-surface
  evidence.
