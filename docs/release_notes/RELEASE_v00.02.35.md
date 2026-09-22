# Taption 00.02.35 (239)

- Release app version: `00.02.35`
- Document version: `00.02.35-ios`
- App build number: `239`
- Requests: `IOS927A001`, `REV927A002`, `VAD922U240`, `VAD922P240`,
  `TFL927A006`, `PAD927A007`

## Changes

- Store the `음성 필터 적용` choice without starting audio processing immediately.
- Run requested audio filtering only when `VAD 시작` or `모두 시작` begins.
- Remove the duplicate upper VAD WebRTC APM switch and use the lower WebRTC noise-reduction level as the single setting: `0` is Off and `1...10` is On.
- Stream long audio-filter intermediates through disk-backed PCM storage to bound memory use while preserving the source media for export.
- Preserve a valid filtered derivative when the user selects the original audio or reopens a project, so a later VAD run can reuse it without unnecessary processing.
- Migrate legacy disabled WebRTC settings to level `0`, clear stale apply intent when every engine is off or the project changes, and let VAD continue with the original audio in that state.
- Keep intermediate timeline scrubs off the NLE source-crossing diagnostics path so the 240 Hz input callback does not repeat clip lookup and log work.

## Evidence status

- Final focused simulator validation recorded 88 passed, 0 failed and 4 fixture-dependent skips across 92 selected tests in `ios/Reports/REV927A002-focused-r3.xcresult`.
- Xcode 27.0 build 27A266a compiled the candidate with Swift 5 plus the required Lifetimes, bare-slash-regex and sandbox compatibility flags; no dependency source or `Package.resolved` was edited.
- Wireless developer installation and launch passed on iPadOS 27.0 for `com.taption.studio` `00.02.35 (239)`. This remains separate from TestFlight-origin installation.
- On the 30-minute, 300-clip, 1,000-subtitle device fixture, D3 per-scale synchronous p95 over 4.167 ms fell from 2/44 to 0/44; H1 and H2 synchronous p95 were both 1.39 ms. The 120 Hz presentation boundary remains open.
- Two physical XCUITest attempts reached the device but ran zero product selectors because iPadOS requested the device passcode while enabling XCTest automation and timed out. Physical Photos-project filter completion, reopen and playback observation therefore remains open.
- Release archive and App Store distribution export passed from clean source `48a145a60245509040ac83fd7d4ec16ef7063a20`; the archive provenance, app identity and IPA all report `com.taption.studio` `00.02.35 (239)`.
- App Store Connect accepted Delivery `3fba9461-c476-4fb2-95e6-f2ed1d437efa` as `VALID` / `INTERNAL_ONLY`. API and browser readback show build 239 at the top of the 64-build `Internal` group with status `테스트 중`, and the group exposes one tester.
- The iPad TestFlight client displays Taption Studio `00.02.35 (239)` with an Install action. TestFlight-origin installation and launch remain pending while unrelated Taption Plan permission prompts cover that action.
