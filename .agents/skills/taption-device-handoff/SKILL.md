---
name: taption-device-handoff
description: Install, read back, or audit a Taption physical-device candidate. Use for connected iPad or iPhone installs, version/SHA readback, physical verification, handoff evidence, pending device gates, or PASS/FAIL classification.
---

# Run a Taption physical-device handoff

## Load current facts

Read only the live owners needed for the cycle:

1. the current request and current-session evidence for immediate work;
2. `ios/Taption/Core/Common/AppVersion.swift` and its matching release note;
3. `git status --short --branch`, `HEAD` and the freshly fetched configured
   tracking ref;
4. the newest relevant completed `handoff/*/summary.md` or, when none exists,
   the newest matching readback under `ios/Reports/`.

Do not require or recreate a separate shift-directive file, pending-test queue
or screenshot queue. Durable unfinished outcomes belong in `ACTION_ITEMS.md`;
candidate-specific gates belong in the active release note; the current request
owns transient work.

## Preserve worktree ownership

- Build from the exact admitted candidate revision in a clean worktree.
- A read-only verifier may use a dedicated worktree when the current main
  worktree has active edits. Never edit, clean, commit or push another lane's
  worktree.
- Use `handoff/<version>-<build>-<UTC>/` for one device cycle's evidence.
- Re-read version, SHA and status immediately before the build because another
  authorized lane may have advanced the repository.
- If verification finds a product defect, report it to the implementation
  owner; do not repair product source inside the verification lane.

## Admit only a valid candidate

1. Resolve the branch's configured upstream rather than assuming a remote name,
   then fetch it without changing the implementation worktree.
2. Verify the exact candidate SHA and clean build worktree.
3. Run `ios/Scripts/validate_version.sh` and confirm the release-note label and
   candidate revision agree.
4. If app source changed after the candidate cut, wait for the next version
   cut. Do not install changed app code under the old label.
5. Documentation-only commits after a cut do not become a new app candidate.
   Build the exact candidate revision named by the active release note or cut a
   new label only when app source changed.
6. Resolve the connected device dynamically with
   `ios/Scripts/list_test_devices.sh`; never hard-code an identifier.

An install request is not permission to stage, commit, push, merge or clean
source. Those Git actions still require explicit owner authorization.

## Build, install and read back

- Build under the lock and on the external work volume as described in
  `taption-validate-change` "Build safely"; device Debug builds use
  `ios/Scripts/build_xcode27_device.sh`.
- Clean only build output created by the current cycle.
- Record build, signing, install, launch and bundle readback as separate facts.
- Read back bundle ID, app version, build and embedded source SHA from the
  installed app or its generated provenance; do not infer them from filenames.
- Representative media may be Git-ignored and must be provisioned explicitly
  before interaction testing.

## Share the device

Physical devices are shared with other sessions and hold the owner's data.

- Before any device action read `/tmp/device-queue.md`. If another session's
  line for that device is open, wait or use another device. Append your own
  line (time, device id and name, request ID, what and how long) and append a
  closing line when you finish. Never rewrite or delete other lines.
- Install over the existing app only. Never uninstall or delete an app, erase
  app data, reboot, restart or stop a device, and never pass
  `--remove-existing-content true`.
- Leave the device as you found it apart from the files your request owns.

## Preserve physical-device data before provisioning

- Inventory existing Documents, Preferences and Application Support before
  writing fixtures. Back up every existing user-owned project, avatar source,
  imported font, custom preset, learning record and queue/checkpoint that the
  operation can affect; a project-only backup does not cover these other stores.
- Record original relative paths, byte counts and SHA-256 hashes, and verify the
  local backup before writing. Keep backups separate from disposable fixtures.
  Exclude only positively identified regenerable caches or downloadable models.
- Stage fixtures under a request-owned directory. For a file transfer, pass its
  complete destination filename and verify that it is not an existing directory.
  Never use a parent directory path as a file destination.
- `--remove-existing-content true` on `devicectl device copy to` is forbidden
  because a narrow destination path is not a safe deletion boundary for it.
  Directory transfers must preserve existing contents; prefer individually
  addressed files when modifying an existing directory.
- Keep each transferred media file to a few GB. `devicectl device copy to`
  fails on a single file of about 13 GB with a closed socket, over both Wi-Fi
  and USB, after most of the wait has been spent. Use a shorter or
  lower-bitrate representative clip, or split the media and transfer the parts;
  record the substitution in the report because it changes what the run proves.
- Read back staged files and recheck the preserved user paths. If any original
  path disappears or changes unexpectedly, stop provisioning, installs and
  output work, preserve the incident evidence and restore verified backups.
  Report incomplete recovery explicitly; do not continue distribution through
  unresolved user-data loss.

## Test through devicectl by default

- Use `devicectl` as the default interface for app UI and runtime testing on the
  connected target iPad or iPhone, unless the user specifies another route:
  `device install app` over the existing app, `device process launch
  --terminate-existing` with the internal-channel seams in
  `--environment-variables`, `device capture screenshot` for what is on screen,
  `ios/Scripts/collect_device_automation_log.sh` for logs, and named XCUITests run
  with `xcodebuild test -destination platform=iOS,id=<udid>` (the device needs
  Settings > Developer > Enable UI Automation). Confirm the target device and
  exercise the requested controls with representative media. Observe progress
  and the completed result.
- Device Hub is the alternative route, for when the owner asks for it or a
  hands-on touch gate needs live interaction.
- When Device Hub is used, operate it with the available computer-use tools. Canonical CLI
  build/install, version/SHA readback, log collection and named automated tests
  support this flow; they do not replace observing the live UI behavior.
- If the device or Device Hub is unavailable, record the concrete blocker and
  perform the useful simulator or automated checks available within scope.
  Keep the physical gate unproved and report the fallback; do not silently count
  it as a completed Device Hub test.
- If screen recording is unsupported, retain a screenshot sequence and matching
  session logs. Close only the behavior those observations actually demonstrate.
  Distinguish Device Hub interactions from the owner's direct finger, trackpad
  or listening observations.
- Device Hub clicks can stop reaching the app without any error. After every
  step confirm the effect with a `devicectl device capture screenshot` of the
  device, not the mirror; when two attempts change nothing, stop, record the
  input blocker and leave the touch gate unproved.

## Execute only requested gates

- Take device gates from the active release note, the current request and the
  applicable durable item in `ACTION_ITEMS.md`.
- Preserve exact test selectors and prove executed, passed, failed and skipped
  counts from one xcresult.
- Use representative physical media and subtitles for touch, trackpad,
  playback, keyboard, waveform and performance conclusions.
- Capture a screen sequence or recording for motion; installation, launch or a
  static screenshot cannot prove interaction behavior.
- Compare failures only against a same-revision baseline.

Classify every gate as product PASS/FAIL, harness or unmet precondition, or
unproved. Never convert zero tests, an interrupted build or missing media into a
product verdict.

## Close the cycle

1. Save raw artifacts and concise classifications in the cycle directory.
2. Write `summary.md` last; its presence marks the cycle complete.
3. Update `handoff/.last_tested_sha` only after install, readback and the
   requested verification verdict complete for that exact candidate.
4. Update the active release note only with proven candidate facts; keep
   physical interaction unproved until it was actually observed.
5. Report source/build, install, readback, automated execution, physical
   observation and distribution state separately.

Do not create a self-running polling loop or recurring coordination machinery.
