# RELEASE v01.01.95

Release app version: `01.01.95`
Document version: `01.01.95-ios`
App build number: `227`

## Scope

- Carries the bounded managed `_enc` AV1 compatibility cache.
- Reads source size and modification date through fresh `FileManager` attributes on every lookup so a changed source cannot reuse metadata cached by `URL.resourceValues`.

## Validation

- Focused cache policy, Clear Cache, and legacy sibling-copy tests: connected-iPad `7/7 PASS`.
- Debug/Release generic iOS builds: pending.
- Connected-iPad first-transcode/reopen cache-hit proof: moved to the explicit one-session reopen assertion in `01.01.96 (228)`.
