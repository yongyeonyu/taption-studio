# RELEASE v01.02.52

Release app version: `01.02.52`
Document version: `01.02.52-ios`
App build number: `284`

## Changes

- Routes paused mid-scrub time-observer updates through the narrow play-time publisher instead of republishing root `videoState` on every tick.
- Prevents the exact scrub-release target from being published to root `videoState` twice.
- Builds gap-add subtitle changes locally and publishes the canonical subtitle array once, allowing the D1 timeline splice to remain warm.
- Preserves subtitle timing, frame-grid, export and D1 fail-open behavior.

## Validation

- Connected-iPad focused tests `25/25 PASS`; generic Debug/Release,
  `git diff --check`, and version validation PASS.
- Version checkpoint test on iPad Pro 11-inch (M5) simulator `1/1 PASS`.
- The 1,800-second / 1,000-subtitle / 300-clip matrix emitted `35/35` records:
  D1/D2/D3 mid-scrub root publishes are `0/0/0`, D4 release publish is `1`,
  and E8 gap-add D1 rebuild is `0`.
- E8 Tier-A p95 improved from `14.80` to `12.69 ms` but remains above the
  `8.33 ms` budget. Tier-B dropped intervals and real-finger visual feel remain
  OPEN; the dedicated physical scrub XCUI worker did not materialize.
- No TestFlight upload is claimed.
