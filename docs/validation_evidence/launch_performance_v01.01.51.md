# Launch performance evidence — v01.01.51

- Date: 2026-07-12
- Device: iPad Pro 12.9-inch (6th generation)
- Device identifier: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Installed app after the run: `01.01.51 (183)`
- Test: `TaptionUITests/TaptionUITests/testLaunchPerformance`
- Metric: `XCTApplicationLaunchMetric`
- Result: `1/1` PASS

## Measurements

- Samples: `0.804350s`, `0.806130s`, `0.902336s`, `0.818349s`, `0.804216s`
- Minimum: `0.804216s`
- Median: `0.806130s`
- Mean: `0.827076s`
- Maximum: `0.902336s`

## Artifacts and boundary

- xcresult: `ios/Reports/BetaDeviceTest/launch-performance-183.xcresult`
- extracted metrics: `ios/Reports/BetaDeviceTest/launch-performance-183-metrics.json`
- xcodebuild log: `ios/Reports/Logs/launch-performance-ipad-183.log`
- Xcode reported debugger/device-support and diagnostic-collection warnings
  after the successful test. Those warnings did not invalidate the recorded
  AppLaunch samples and are not classified as a product failure.
- This closes the current-device launch measurement gap. It does not define a
  release regression threshold; a threshold requires repeated candidates on a
  fixed device to establish variance.
