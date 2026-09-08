# Taption 00.02.09 (211)

- Release app version: `00.02.09`
- Document version: `00.02.09-ios`
- App build number: `211`
- Request: `REL908Q001`, owner-approved main commit/push and iPad developer installation.
- Candidate source: the commit introducing this version set; exact SHA recorded in handoff build provenance.
- Development checkpoint, not a stable public release or completion of TMP908P001.

## Changes

- Retained clip deletion previews use destination total frames, omit deleted clip nodes and preserve cancel/confirmed handoff behavior.
- Geometry, markers, highlighting and overview share the destination frame domain. Committed handoff checks exact clip count and mapped spans.
- Full prepared-session producer remains inactive pending other-consumer and independent-audio validation. Remaining integration work stays in temp.md/test.md.

## Evidence status

- Pre-cut focused source tests: 2 executed / 2 passed / 0 failed / 0 skipped, exit 0 (`ios/Reports/TMP908P001-clip-domain-r2.xcresult`).
- Candidate version validation, serialized device build, signing, iPad install/readback/launch: pending this cycle.
- Physical interaction, full synchronization, performance/thermal and remaining Help/cut/recovery gates are unproved.
- No TestFlight upload or client-install claim.
