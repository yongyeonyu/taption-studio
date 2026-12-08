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
phrase *is* the authorization; a scheduled or unattended run is not. Archive
approval alone does not authorize an upload.

Delivery is complete only with Apple processing, the designated Internal group's
build and tester visibility, and separate device install/launch/behavior
evidence.

## Stages

| # | Stage | Script | Failure exit |
|---|---|---|---|
| 1 | pre-flight (credentials + candidate) | `testflight_preflight.sh` | 10–15 |
| 2 | Release stack gate | `check_release_stack.sh` | 23 |
| 3 | archive | `archive_testflight.sh` | 20 |
| 4 | export IPA | `export_testflight_ipa.sh` | 21 |
| 5 | upload | `upload_testflight.sh` | 18 |
| 6 | verify delivery | `verify_testflight_upload.sh` | 19 |

Pre-flight and the archive script both run `check_posthog_local_key.sh`
(exit 10): the PostHog project key is read from the git-ignored
`ios/Config/PostHog.local.xcconfig`, and a release archive without it would
send neither usage statistics nor problem reports. The check prints only
whether the key is present. Simulator and test builds do not need the file.

Pre-flight also runs `audit_subtitle_learning_model_table.py` (gate
`learning_model_table`, exit 10): the subtitle-learning base-model rows in the
admission matrix, the Mac trainer catalog and the app catalog must be the same
table (`PERS1201A01` G1), because the app rejects an adapter whose base model
id, revision or MLX versions differ from its own.

Stages 2–4 run under the shared build lock (`build_lock.sh`), released before
upload so a long upload does not block another build.

Stage 2 runs the Release app on an iPad simulator (the app is iPad-only) with an
896 KB main stack and opens the sample. It needs an available iPad simulator:
without one it stops with exit 23 before any archive work. Create one
(`xcrun simctl create`) or pass `TAPTION_STACK_GATE_SIMULATOR=<UDID>`, and
delete a simulator you created when the run ends. A device has about 1008 KB and the simulator 8 MB, so an ordinary
simulator test cannot see this overflow; build 360 shipped one. The gate has no skip
flag. Run it alone with `ios/Scripts/check_release_stack.sh`; `--stack-kb` and
`--only-testing` measure other limits and paths.

## App Store eligibility and the version attach

- `ios/Config/ExportOptions.AppStoreConnect.plist` must keep
  `testFlightInternalTestingOnly` false. With it true every build (370–383)
  was `buildAudienceType: INTERNAL_ONLY`, and App Store Connect refused to
  attach 383 to the App Store version (409
  `ENTITY_ERROR.RELATIONSHIP.INVALID`, `FREREL1201`).
  `CommittedExportOptionsTests` in `test_appstoreconnect_config.py` pins it.
  A build already uploaded internal-only cannot be converted; cut the next
  build number and upload again.
- The App Store version string must equal the build's version (00.03.77).
- Attaching a build to the App Store version, price, metadata and review
  submission are not part of `build_testflight.sh`. On 2026-12-01 the price
  and the attach were done through the App Store Connect API with the same
  key (`ios/Reports/FREREL1201/asc.py`, evidence JSON beside it); age rating,
  App Review contact, territories, content rights and App Privacy stay with
  the owner on the web. Review submission needs the owner's explicit word.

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

The Issuer ID is opaque: copy it byte for byte and never "normalise" it. A
mismatch with `~/.appstoreconnect/issuer-id.txt` (gate `issuer_drift`) is a
stop, not something to correct by hand. A one-character slip still parses as a
valid UUID and Apple answers `401 NOT_AUTHORIZED`, which reads like a wrong
team or a revoked key; re-run `ios/Scripts/testflight_preflight.sh`, which
needs no archive, before concluding anything about the credential.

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

## Environment requirements

Two things make a headless run fail for reasons that look like build errors:

- **DerivedData must be writable by the process.** A sandboxed run is denied
  `~/Library/Developer/Xcode/DerivedData/.../info.plist` and the archive dies
  with "Couldn't create workspace arena folder" plus
  `NSFileWriteNoPermissionError` on `LogStoreManifest.plist`. Point the build
  at a writable directory on the external work volume
  (`taption-validate-change` "Build safely"):

  ```bash
  DERIVED_DATA_PATH="<work volume>/archive-dd" ios/Scripts/build_testflight.sh --authorized
  ```

  `archive_testflight.sh` requires that variable, and `check_release_stack.sh`
  requires `TAPTION_STACK_GATE_DERIVED_DATA`: both stop when it is unset or not
  under `/Volumes` (`lib/work_volume.sh`; `TAPTION_ALLOW_INTERNAL_BUILD=1`
  bypasses it for a one-off). Set both before `build_testflight.sh`.
  Give the stack gate a DerivedData of its own for the run: a reused folder
  with a damaged module cache fails the Release build with "not a valid
  module file" (`FREREL1201`, 384).
- **An out-of-date CoreSimulator is a warning here, not a blocker.** A
  `generic/platform=iOS` archive does not need the simulator; the log prints
  `SimServiceContext ... returned nil` and continues.

## Reading the verdict out of the upload log

`altool --upload-app` already polls processing and prints the outcome of *this*
upload, so the log is self-sufficient:

```
=                BUILD-STATUS: VALID
=               DELIVERY-UUID: 91638b18-b96e-44e6-ae3e-cc92c8129259
=               IMPORT-STATUS: VALID
=         BUILD-AUDIENCE-TYPE: INTERNAL_ONLY
```

The verifier reads `DELIVERY-UUID` by name (the first UUID in the log is the
`CDUploads` bookkeeping id, which `--build-status` answers with a 404), judges
the log's own status block first, and falls back to polling only when the log
has no block (an interrupted upload).

`build_testflight.sh --verify-only` re-runs exactly that step against an existing
log and rewrites the evidence, preserving the archive/IPA facts it did not
observe. Use it after Apple finishes processing, or after the verifier is fixed.

## What the local evidence file is, and is not

`[6/9] build not already delivered` reads
`ios/Reports/TestFlight/<version>-<build>.json`. That is a **cache of past runs
by this pipeline**, not a query of Apple: a build delivered another way passes
the gate and Apple rejects the upload with `409
ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE`. Treat the gate as a cheap duplicate
guard for this machine, and Apple's 409 as the authority.

## Reading `--list-apps`

`--list-apps` prints a `Running altool at path ...` preamble and then a
**top-level JSON array**. The parser slices from the first `[` or `{` and reads
`bundleId` (altool's camelCase) as well as `bundleID`/`bundle_id`; parsing from
the first `{` reports a healthy credential as invalid JSON.

Timing for planning: archive about 36 min, export about 1 min, upload about
8 min including altool's processing poll.
