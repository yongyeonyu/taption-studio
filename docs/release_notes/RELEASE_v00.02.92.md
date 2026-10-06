# Taption 00.02.92 (296)

- Release app version: `00.02.92`
- Document version: `00.02.92-ios`
- App build number: `296`
- Requests: `STT006F353`, `FIX006C351`, `PRJ006F339`, `PTH006F348`, `SUB006M341`.
- Source: frozen local changes on `8e28bb0e18b9a49986949631a89d7d72f68209d4-dirty`; the commit alone does not contain this candidate. Exact inputs and the patch belong to `ios/Reports/STT006F353/`.
- Delivery: owner-authorized diagnostic TestFlight/Internal delivery. Physical iPad reproduction and log collection are delegated to the owner. Git staging, commits and push are not authorized.

## Changes

- Distinguish successful, failed, partially failed, interrupted and empty additional source-caption recognition. Preserve existing captions and continue other sources after one source fails.
- Publish failure through the existing status message only for the current recognition request. Queue cards and persisted schemas are unchanged.
- Add private input digests, file availability/size, URL-resolution route, security-scope observations and structured extraction stage/error codes. Compare the main recognition's supplied-asset route with additional file-backed range recognition without changing either route.
- Include FIX006C351: preserve edit metadata after rejected/failed deletion while blocking late saves and allowing retry; rebase only app-captured Documents roots; separate My Defaults file saving from current-project application; serialize the displayed subtitle save format.
- Retain the previous settings placement and background resource diagnostics.

## Evidence status

- STT006F353 Simulator build-for-testing passed. All18 exact recognition/UI selectors executed and passed, with failed0/skipped0/missing0; negative-control selector admission and the zero-execution gate passed. Six AVAudioSession main-thread runtime warnings are recorded separately. This run preceded the version-only candidate cut.
- FIX006C351's existing26 logical selectors/34 parameterized cases remain source evidence for the unchanged review fixes. Neither prior TestFlight295 nor those Simulator results proves their physical behavior in296.
- Swift syntax, generated localization and documentation checks passed. Syntax parsing is not typechecking; the successful Simulator build supplies compilation proof.
- Candidate296's exact version checkpoint executed1/passed1/failed0/skipped0/missing0. Canonical archive/export exited0; both signed artifacts read back00.02.92(296) and the frozen source provenance, with Internal-only export and the GPU entitlement. Evidence: artifact-admission-296.json and checkpoint-r1-selector-audit.json. Upload exited0. ASC processing is VALID/INTERNAL_ONLY; Internal contains296 with one tester and server internal state IN_BETA_TESTING. Korean/English beta notes match the saved text. delivery-verdict-296.json and asc-internal-readback.json record these server facts. Browser readback is unproved because the login session is unavailable; physical install/launch/behavior remain owner-delegated.
- The uploaded LOG006A352 contains four audio-track-load failures in the older processing session and no queue processing in its new295 session. Error codes alone do not establish media corruption, unsupported formats, or a295 regression.
- Previous295 delivery evidence and the replaced release note are preserved in Reports. Candidate296 must have its own delivery readback.

## Current gates

- Install this diagnostic build on the owner's iPad, reproduce additional source recognition on the affected media and upload the fresh session log. The actual audio-read cause remains open until the new input diagnostics distinguish path, access or media-loading failure.
- Preserve original media, existing projects and the57/78 queues; do not auto-resume or delete user data for reproduction.
- Original three-project deletion/relaunch, expanded permission/partial-delete retry, actual Files/unknown legacy roots and subtitle Save/Cancel/My Defaults remain physical gates.
- Prior iPad whole-background0/2 and GPU/expiration diagnostics remain open. Simulator or iPhone evidence cannot close them.
- Unrelated original media, listening, gesture and external-editor gates remain in temp.md/test.md.
