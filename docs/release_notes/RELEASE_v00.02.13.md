# Taption 00.02.13 (215)

- Release app version: `00.02.13`
- Document version: `00.02.13-ios`
- App build number: `215`
- Request: main commit/push and Internal TestFlight distribution for the Help/export cleanup candidate.
- Candidate source: the final 00.02.13/215 release-cut commit; archive and exported IPA provenance must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.3; separate 1.3.4 artifacts and user projects remain untouched.

## Changes

- Complete the Help screen rework: retire the context-help badges, expose the feature topics in the main Help screen, add procedural before/after feature animations, and keep English/Korean catalog resources synchronized.
- Remove retired context-help palette roles and z-order contracts; retain the settings information-button role through `infoAccentColor`.
- Localize focused Help-topic subsets by topic ID so Korean remains available for partial Help views.
- Preserve export diagnostics and thermal-duty-cycle changes, including A/V timestamp/span evidence and subtitle bottom-placement parity.
- Preserve the first-responder deferral and re-entry guard that prevent project-open stack-overflow crashes.

## Verification before archive

- Simulator Help regression: 4 suites / 40 tests / 0 failures.
- Simulator owned regression: 10 suites / 120 tests / 0 failures.
- Remaining-change review regression: 7 suites / 80 tests / 0 failures.
- `build-for-testing`: `TEST BUILD SUCCEEDED`.
- `git diff --check`: passed before the release cut.

## Evidence status

- This is a distribution checkpoint, not proof of physical-device Help behavior, TestFlight-client installation, or completion of the retained waveform/audio producer, project-save atomicity, cut-runtime app integration, or thermal/performance gates listed in `temp.md`.
- Archive/signing: **PASS**. `ios/Reports/TestFlight215/Taption-00.02.13.xcarchive`; automatic signing used `iOS Team Provisioning Profile: com.taption.studio`.
- IPA export: **PASS**. `ios/Reports/TestFlight215/Export/Taption.ipa` (93 MB), `EXPORT SUCCEEDED`.
- App Store Connect upload: **BLOCKED** before network upload. `ASC_API_KEY` is known (`AGB82JKGT3`) and the local key file exists, but the required App Store Connect Issuer ID UUID is not configured. A direct authentication probe with an empty issuer returned HTTP 401 `NOT_AUTHORIZED`; no build was uploaded.
- Processing state and Internal-group association: **NOT RUN** because upload authentication is blocked.
