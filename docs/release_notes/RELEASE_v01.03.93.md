# Taption 01.03.93 (425)

- Release app version: `01.03.93`
- Document version: `01.03.93-ios`
- App build number: `425`
- Bundle identifier: `com.taption.app`

## Scope

- Clean `main` USB iPad installation checkpoint based on `origin/main` 01.03.90 (422).
- Preserves the current `main` product behavior without landing failed PR #19 or PR #20 candidates.
- Skips candidate identifiers 01.03.91 (423) and 01.03.92 (424), which were consumed by isolated PR verification attempts.

## Verification

- Exact-head generic iOS build, connected USB iPad install/launch, and installed metadata readback are required before pushing this checkpoint.
- Runtime behavior and the open PR performance gates remain separate from build/install proof.
