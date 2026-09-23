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
- Clean `main@b654ab79283344e146edbd74bb3f71b24f154b06` archived with Xcode 27 and exported a signed distribution IPA. Archive bundle readback is `com.taption.studio / 00.02.38 / 242`; archive executable SHA-256 is `6d439654160106719af64a3b8dee9ea759f100a6a09ecc15dd82e14a0089d3a1`. IPA ZIP integrity and archive signature passed; IPA SHA-256 is `0ac7bf302d9ea134c663037683d6c93203c9dbc9560acb90ecc0854b7340ce06`. Its embedded Store profile has `get-task-allow=false` and `beta-reports-active=true`. Evidence: `ios/Reports/ALL923R001/`.
- Delivery `b36a4958-6da1-4a6d-8333-b86f3d55b564` processed as `VALID`/`INTERNAL_ONLY`. App Store Connect API readback shows build 242 in the `Internal` group with one tester (`ios/Reports/ALL923R001/asc-readback-242.json`).
- The last iPad app readback was a developer build 241. Build 242 TestFlight-client installation, owner-source Photos runtime, equal-volume listening, and direct-touch performance remain open. See `test.md` and `docs/planning_queue/ACTION_ITEMS.md`.
