# Taption 00.02.32 (236)

- Release app version: `00.02.32`
- Document version: `00.02.32-ios`
- App build number: `236`
- Requests: `ALL921A001`, `AEN921B001`, `AEF921C001`, `PLY921A001`

## Changes

- Support voice filtering for Photos-backed videos by extracting a project-owned ALAC audio source while keeping the PhotoKit video asset unchanged.
- Route the selected original or filtered audio through playback, Auto Caption recognition and burned-video export, including project reopen and Save As.
- Keep playback advancing while a combined Auto Caption Cut Analysis run publishes progressive cuts.
- Build and archive the current dependency graph with Xcode 27 through repository-owned Swift compatibility settings.
- Repair the VAD engine-control UI test so it taps the visible switch coordinate inside the scroll view.

## Evidence status

- Xcode 27.0 (`27A266a`) compiled, linked and signed build 236 with Swift 5 compatibility mode plus the Lifetimes and bare-slash-regex features. Package source and `Package.resolved` were unchanged.
- Python validation passed 1,306 tests with 3 skips and no failures (`ios/Reports/ALL921A001-python-tests.log`). The focused Photos audio persistence and Save As route passed 24/24.
- On the iPad Pro, a real Photos video started the filtered-audio derivative without the former local-file-only rejection. During combined Cut Analysis, playback stayed active while the visible frame advanced from 89 to 198 (`ios/Reports/ALL921A001-ui-236-ipad.xcresult`).
- WebRTC APM and Taption Clear Voice switches, disabled-state sliders and 1–10 endpoints passed on the iPad after the test-coordinate repair (`ios/Reports/ALL921A001-noise-controls-236-ipad.xcresult`).
- The burned-export and A/V focused set passed 31/31 on the iPad. The previously intermittent MOV fixture also passed three consecutive additional iterations (`ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`, `ios/Reports/ALL921A001-mov-reliability-236-ipad.xcresult`).
- Developer build 236 installed and launched on the iPad Pro and iPhone 14 Pro. The iPhone UI lane was blocked before test execution by an Automation mode enablement timeout.
- Long Photos filtering through reopen, STT and saved burned output, original PhotoKit byte invariance, actual 133-clip/44.1 kHz content comparison, WebM/AV1 recovery, background/lock/thermal behavior, VoiceOver and owner listening remain physical gates.
