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
- App Store Connect upload: **PASS** (2026-09-16 19:12 KST). `xcrun altool` with API key `AGB82JKGT3` and the owner-supplied Issuer ID, `IPA_PATH=ios/Reports/TestFlight215/Export/Taption.ipa`, `--wait`. Log: `ios/Reports/TestFlight215/upload.log` (`No errors uploading archive`). Delivery UUID `7847f3a7-1813-4772-81a2-763d123d1af6`, Apple ID `6797375445`, `BUNDLE-SHORT-VERSION-STRING 00.02.13`, `BUNDLE-VERSION 215`, `UPLOADED-DATE 9/16/26 7:12:08 PM`.
- Processing state: **VALID**. Reported by the `--wait` result (`PROCESSINGSTATE: VALID`, `BUILD-AUDIENCE-TYPE: APP_STORE_ELIGIBLE`, `IS-ON-APP-STORE-CONNECT: true`) and re-read from the API: build `7847f3a7-1813-4772-81a2-763d123d1af6`, `version 215`, `processingState VALID`, `uploadedDate 2026-09-16T03:12:08-07:00`.
- Internal-group association: **PASS by automatic entitlement, not by explicit POST**. The Internal group `bd60bcb3-e583-4915-b605-6b1deb16712b` has `isInternalGroup: true` and `hasAccessToAllBuilds: true`; the explicit `POST /v1/betaGroups/<id>/relationships/builds` was rejected with 422 `ENTITY_UNPROCESSABLE` ("Builds cannot be assigned to this internal group"). `GET /v1/betaGroups/<id>/builds` shows build 215 first with `processingState VALID`, so no manual association is required.
- API access note: `xcrun altool --generate-jwt` produced a token the App Store Connect REST API rejected with 401 `NOT_AUTHORIZED`. A locally signed ES256 JWT (header `kid=AGB82JKGT3`, claims `iss=<issuer UUID>`, `aud=appstoreconnect-v1`, 20-minute `exp`, signature converted from DER to raw 64-byte `r||s`) authenticated successfully. Prefer the locally signed token for REST calls; `altool` itself worked normally for upload.
