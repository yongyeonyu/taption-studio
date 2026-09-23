# Taption 00.02.38 (242)

- Release app version: `00.02.38`
- Document version: `00.02.38-ios`
- App build number: `242`
- Request: `ALL923R001`

## Changes

- Refresh the active development and verification documents for the next TestFlight candidate.
- Carry forward the voice filtering, original-media export, playback, Help, and Xcode 27 compatibility code from build 241 without a functional source change.
- Give this explicitly requested TestFlight upload a unique version and build number. This candidate does not claim new physical or listening proof.

## Evidence status

- Build 241 was archived, uploaded, processed as `VALID`/`INTERNAL_ONLY`, and visible to the Internal group with one tester. Its Xcode 27 feature and simulator evidence remains in `ios/Reports/ALL922P002/` and `ios/Reports/NSF922V001/`.
- Build 242 archive, export, upload, processing, and Internal-group readback are pending; record their exact source commit and IPA digest after completion.
- The installed iPad app was a developer build 241 at the prior readback. TestFlight-client installation, owner-source Photos runtime, equal-volume listening, and direct-touch performance remain open. See `test.md` and `docs/planning_queue/ACTION_ITEMS.md`.
