# RELEASE v01.01.90

Release app version: `01.01.90`
Document version: `01.01.90-ios`
App build number: `222`

## Scope

- Displays continued background-analysis work as three product components: `VAD`, `Clip Analysis`, and `Auto Caption`.
- Joins every active combination with ` + ` in stable order, and removes a component from the displayed title when that component finishes.
- Keeps the existing Background GPU capability/completion gate open; this release changes task naming and progress presentation, not that external capability status.

## Validation

- Seven single/multi-component display-title combinations: PASS in two focused connected-iPad tests (`ios/Reports/XCResult/continued-analysis-display-title-222.xcresult`).
- Generic iOS build: PASS (`ios/Reports/Logs/continued-analysis-display-title-generic-222.log`).
- Connected-iPad metadata and launch: PASS; installed `01.01.90 (222)` (`ios/Reports/Logs/continued-analysis-display-title-installed-222.log`, `continued-analysis-display-title-launch-222.log`).
