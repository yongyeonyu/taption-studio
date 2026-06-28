# NLE C82 Codec Route Table Hardening Checkpoint

Date: 2026-06-27

## Scope

- Keep current AV1 -> HEVC compatibility behavior unchanged.
- Move first-release codec routing behind an explicit route definition table so
  future codec routes have a single registration point.
- Add focused tests proving the registered route table and unsupported fallback.

## Implementation

- `MediaCodecRouteDefinition` now models a registered source codec, output
  codec, supported output containers, route id, and release lane.
- `MediaCodecRoutePlanner.firstReleaseRouteDefinitions` registers the current
  `av1_to_hevc` route for MP4 and MOV outputs.
- `MediaCodecRoutePlanner.selectRoute(...)` now looks up a registered route
  before dispatching to the existing AV1 -> HEVC planner.
- Unsupported codecs now fail because no first-release route is registered,
  instead of relying on an AV1-only guard.

## Evidence

- Code:
  - `ios/Taption/Core/Codecs/CodecModels.swift`
  - `ios/Taption/Core/Codecs/CodecRoutePlanner.swift`
  - `ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift`

## Result

- AV1 -> HEVC behavior remains owned by the existing AV1 planner.
- The active route table exposes one first-release route: `av1_to_hevc`.
- The route supports both `.mp4` and `.mov` output containers.
- Future codec routes can be added by registering a route definition and adding
  a matching planner dispatch.

## Validation

- `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MediaCodecRouteOwnerTests -quiet`

## Still Open

- Owner/legal license approval.
- Release-candidate binary-size approval.
- App Store review-risk approval.
