# RELEASE v01.01.81

Release app version: `01.01.81`
Document version: `01.01.81-ios`
App build number: `213`

## Scope

- Carries the WebRTC APM VAD noise-suppression integration proven in `01.01.80 (212)`.
- Adds the focused physical UI gate for menu visibility, default OFF, opt-in analysis, and persisted selection.

## Validation

- Generic iOS build and focused unit tests: PASS on the preceding identical implementation checkpoint `01.01.80 (212)`.
- Connected-iPad UI gate reached the loaded editor and found the VAD control in the hierarchy, but the test used a button-only query while the identified control is exposed as an accessibility `Other`; product analysis did not start.
