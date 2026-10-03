# Taption 00.02.66 (270)

- Release app version: `00.02.66`
- Document version: `00.02.66-ios`
- App build number: `270`
- Delivery request: `CUT004R306` continuing collection cut output validation. Local main commit and iPad development checks; distribution remains a separate gate.
- Candidate source: clean main commit introducing this version, recorded in `ios/Reports/CUT004R306/candidate-source.json` before building. Later evidence-only commits are not installed source.

## Changes

- Retain the collection/native child, selected edited reanalysis, validated proxy/original mapping and individual/combined/both cut-output implementation from269.
- Recover unfinished cut outputs only on explicit Start with matching job, scope, destination, exact edit/caption times, canvas, source bytes and candidate policy. App-owned receipts are authoritative; external JSON alone cannot admit recovery.
- Verify MOV/SRT bytes before reuse; finish missing SRT beside an owned MOV without rendering again. Conflicting output files are preserved and receive fresh name reservations.
- Consume recovery ancestors and superseded failures; one recovered MOV cannot satisfy two output groups. Non-file runtime assets have no reusable fingerprint.
- Hash source/output files in bounded background reads with cancellation propagation; source-proof cache lasts one output group. No project schema or public API change.

## Evidence status

- Generic build-for-testing r2 PASS before the final superseded-receipt guard. R1 test-fixture compile failure is retained; no test executed in that failed build.
- Exact coordinator recovery suite and candidate checkpoint on physical iPad: pending at cut. New runtime behavior and process termination recovery are not established by compilation.
- Prior269 source1475bb11a physical checks4/4, actual tiny MOV rendering and fresh UI command host1/1 are retained in COL003I303; they do not prove the new recovery code.
- OPEN: actual21 camera originals/proxy linkage and source hashes, individual/combined/both camera-media output and audio sync, queue-card/popover UI, collection reopen/selected restart, external Files/Photos bytes, real process termination/permission expiry, large-file hashing cost, listening/touch/performance/thermal/background and external-editor roundtrip.
- No new push/TestFlight upload or client delivery is established by this development candidate. Help/iPhone remain deferred.
