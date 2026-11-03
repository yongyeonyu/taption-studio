# TestFlight pipeline

Owner: `ios/Scripts/build_testflight.sh` (and the four scripts below it).
Related: [`VERSIONING.md`](VERSIONING.md) for the version/build cut,
[`../quality_validation/VALIDATION.md`](../quality_validation/VALIDATION.md) for
what delivery proof does and does not mean.

## Trigger

The owner's phrase **"테스트플라이트 연결해서 빌드업해"** maps to:

```bash
ios/Scripts/build_testflight.sh --authorized
```

`--authorized` is the explicit upload authorization `AGENTS.md` requires. Without
it the run stops after a verified IPA and uploads nothing (exit 22). The trigger
phrase *is* the authorization; a scheduled or unattended run is not.

## Stages

| # | Stage | Script | Failure exit |
|---|---|---|---|
| 1 | pre-flight (credentials + candidate) | `testflight_preflight.sh` | 10–15 |
| 2 | Release stack gate | `check_release_stack.sh` | 23 |
| 3 | archive | `archive_testflight.sh` | 20 |
| 4 | export IPA | `export_testflight_ipa.sh` | 21 |
| 5 | upload | `upload_testflight.sh` | 18 |
| 6 | verify delivery | `verify_testflight_upload.sh` | 19 |

Stages 2–4 run under the shared build lock (`build_lock.sh`), released before
upload so a long upload does not block another build.

Stage 2 runs the Release app on an iPhone simulator with an 896 KB main stack and
opens the sample. A device has about 1008 KB and the simulator 8 MB, so an ordinary
simulator test cannot see this overflow; build 360 shipped one. The gate has no skip
flag. Run it alone with `ios/Scripts/check_release_stack.sh`; `--stack-kb` and
`--only-testing` measure other limits and paths.

## Credentials

| Fact | Where |
|---|---|
| Issuer ID, Key ID, bundle ID, team ID | `ios/Config/AppStoreConnect.json` (committed — none of these is a secret) |
| Private key | `~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8` (never committed; `*.p8` and `private_keys/` are ignored) |
| This machine's own copy of the Issuer ID | `~/.appstoreconnect/issuer-id.txt` — compared against the committed value; a mismatch is gate `issuer_drift` |
| Overrides | `ASC_API_ISSUER`, `ASC_API_KEY` — honoured, and reported as `issuerSource: environment` so a run can prove it did not drift |

`appstoreconnect_config.py` is the only reader of those values. Everything else
asks it. That is what makes "the upload used the configured Issuer ID" a
checkable fact instead of an assumption about the operator's shell.

## The altool exit-code trap

`altool` **exits 0 when Apple answers 401.** It prints the error and
`No applications found.`, and reports success to the shell. Verified on
altool 27.0.5:

```bash
xcrun altool --list-apps --api-key K --api-issuer I --output-format json
echo $?          # 0, even though the log contains NOT_AUTHORIZED / status code 401
```

So neither the pre-flight nor the upload stage judges by exit status:

- pre-flight parses the `--list-apps` log for `NOT_AUTHORIZED` / `status code 401`
  and for a non-empty app list;
- the upload stage requires a `UPLOAD SUCCEEDED` / `No errors uploading` marker;
- verification requires Apple to report `BUILD-STATUS: VALID` **and**
  `IMPORT-STATUS: VALID`.

A run that only checked `$?` would report a wrong Issuer ID as a success.

## Verification

A delivery counts as verified only when all of these hold:

1. pre-flight passed every gate against the **committed** declaration;
2. the exported IPA's own `Info.plist` reports the candidate's bundle id,
   version and build (`testflight_preflight.sh --ipa`);
3. Apple accepted the upload (success marker in the upload log);
4. `altool --build-status` reports `BUILD-STATUS: VALID` and
   `IMPORT-STATUS: VALID`.

Evidence is written to `ios/Reports/TestFlight/<version>-<build>.json` with the
resolved identity, the delivery UUID, both statuses and the authorization basis.
That file also makes the next run refuse a duplicate build number (exit 14)
before archiving, instead of letting TestFlight reject it at upload.

## Deliberately not automated

**Cutting the version/build.** That is a four-owner change (`AppVersion.swift`,
`project.pbxproj`, `TaptionTests.swift` checkpoint literals, the release note)
governed by `.agents/skills/taption-release-version`. It must be committed
before archiving, because `archive_testflight.sh` rejects an archive built from
a dirty tree. `build_testflight.sh` therefore verifies the candidate rather than
creating it.

## Status as of 2026-10-24

The pipeline is implemented and has delivered a build end to end:

```
Issuer ID     : 229c124e-7477-462c-b3f0-3180eb81ff25
Key ID        : AGB82JKGT3   (AuthKey_AGB82JKGT3.p8, valid EC P-256)
Candidate     : 00.03.47 (353), com.taption.studio
DELIVERY-UUID : 91638b18-b96e-44e6-ae3e-cc92c8129259
BUILD-STATUS  : VALID        IMPORT-STATUS: VALID
Audience      : INTERNAL_ONLY, IS-ON-APP-STORE-CONNECT: true, APPLE-ID 6797375445
Evidence      : ios/Reports/TestFlight/00.03.47-353.json
```

Archive 36 min, export ~1 min, upload ~8 min including altool's own processing
poll.

### Environment requirements found the hard way

Two things make a headless run fail for reasons that look like build errors:

- **DerivedData must be writable by the process.** A sandboxed run is denied
  `~/Library/Developer/Xcode/DerivedData/.../info.plist` and the archive dies
  with "Couldn't create workspace arena folder" plus
  `NSFileWriteNoPermissionError` on `LogStoreManifest.plist`. Point the build
  inside the workspace:

  ```bash
  DERIVED_DATA_PATH="$PWD/ios/build/DerivedData" ios/Scripts/build_testflight.sh --authorized
  ```

  `archive_testflight.sh` honours that variable; the directory is gitignored.
- **An out-of-date CoreSimulator is a warning here, not a blocker.** A
  `generic/platform=iOS` archive does not need the simulator; the log prints
  `SimServiceContext ... returned nil` and continues.

### Reading the verdict out of the upload log

`altool --upload-app` already polls processing and prints the outcome of *this*
upload, so the log is self-sufficient:

```
=                BUILD-STATUS: VALID
=               DELIVERY-UUID: 91638b18-b96e-44e6-ae3e-cc92c8129259
=               IMPORT-STATUS: VALID
=         BUILD-AUDIENCE-TYPE: INTERNAL_ONLY
```

The first version of the verifier took "the first UUID in the log" as the
delivery id. That UUID was the `CDUploads` bookkeeping id, so
`--build-status --delivery-id` answered `404 There is no resource of type
'builds'` and a **delivered** build was reported as unverified. The verifier now
reads `DELIVERY-UUID` by name, judges the log's own status block first, and only
falls back to polling when the log has no block (an interrupted upload).

`build_testflight.sh --verify-only` re-runs exactly that step against an existing
log and rewrites the evidence, preserving the archive/IPA facts it did not
observe. Use it after Apple finishes processing, or after the verifier is fixed.

### What the local evidence file is, and is not

`[6/9] build not already delivered` reads
`ios/Reports/TestFlight/<version>-<build>.json`. That is a **cache of past runs
by this pipeline**, not a query of Apple: build 352 was delivered before this
file existed, so the gate passed it and Apple rejected the upload with `409
ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE`. Treat the gate as a cheap duplicate
guard for this machine, and Apple's 409 as the authority.

### How the Issuer ID was wrong once, and what now prevents it

The Issuer ID was first recorded as `...-3181eb81ff25` — one character away from
the real `...-3180eb81ff25`. It parsed as a valid UUID, the `.p8` was valid, and
Apple answered `401 NOT_AUTHORIZED`, which reads exactly like "wrong team" or
"revoked key". The pipeline was then reported as blocked on a credential problem
that did not exist.

Two guards now exist, because format validation cannot catch this class of error:

1. `resolve()` compares the committed Issuer ID with the machine's own record at
   `~/.appstoreconnect/issuer-id.txt` and fails with gate `issuer_drift` when
   they disagree (no record on the machine is not an error). Two records of one
   credential must not disagree silently.
2. `testflight_preflight.sh` prints that file's path in its 401 advice, so the
   first thing to check is the machine's record rather than a human memory.

The same run also exposed a checker bug worth remembering: `--list-apps` emits a
`Running altool at path ...` preamble and then a **top-level JSON array**. Parsing
from the first `{` starts inside the first element and always fails, so a healthy
credential was reported as "altool output is not valid JSON". The parser now
slices from the first `[` or `{`, and reads `bundleId` (altool's camelCase) as
well as `bundleID` / `bundle_id`.

A 401 still means one of: a near-miss transcription, an Issuer ID from a
different team than the key, or a revoked key. Re-run
`ios/Scripts/testflight_preflight.sh` — it needs no archive to answer that.

The Issuer ID was first recorded as `...-3181eb81ff25` — one character away from
the real `...-3180eb81ff25`. It parsed as a valid UUID, the `.p8` was valid, and
Apple answered `401 NOT_AUTHORIZED`, which reads exactly like "wrong team" or
"revoked key". The pipeline was then reported as blocked on a credential problem
that did not exist.

Two guards now exist, because format validation cannot catch this class of error:

1. `resolve()` compares the committed Issuer ID with the machine's own record at
   `~/.appstoreconnect/issuer-id.txt` and fails with gate `issuer_drift` when
   they disagree (no record on the machine is not an error). Two records of one
   credential must not disagree silently.
2. `testflight_preflight.sh` prints that file's path in its 401 advice, so the
   first thing to check is the machine's record rather than a human memory.

The same run also exposed a checker bug worth remembering: `--list-apps` emits a
`Running altool at path ...` preamble and then a **top-level JSON array**. Parsing
from the first `{` starts inside the first element and always fails, so a healthy
credential was reported as "altool output is not valid JSON". The parser now
slices from the first `[` or `{`, and reads `bundleId` (altool's camelCase) as
well as `bundleID` / `bundle_id`.

A 401 still means one of: a near-miss transcription, an Issuer ID from a
different team than the key, or a revoked key. Re-run
`ios/Scripts/testflight_preflight.sh` — it needs no archive to answer that.
