# Taption Studio current KPD shift

> Keep only immediate unfinished shift work and label risk here. Durable
> backlog belongs in `docs/planning_queue/ACTION_ITEMS.md`; permanent rules and
> procedures belong in `AGENTS.md` and repository skills. Do not copy an app
> version, build number, commit SHA or completed incident history into this
> file. Read every live label from its current source before acting.

## Current objective

- Produce the first stable public candidate before starting another product
  feature.
- Close the active timeline/waveform stabilization work, reconcile the current
  main-worktree speech changes, align documentation and version ownership, then
  cut one physical-device candidate.
- Do not begin net-new feature implementation unless the owner explicitly
  overrides this stabilization priority.

## Active handoff

- Preserve every pre-existing dirty path in the main worktree. The current
  speech/VAD final-timing batch is independent from this documentation batch
  and must not be overwritten, staged or folded into an unrelated commit.
- PR #21 (`codex/fix-waveform-delay`) is the active timeline/waveform
  stabilization branch while GitHub reports it open. Re-read the remote PR and
  its local worktree before review; the committed PR head, local dirty source
  and local version labels may differ.
- Resolve same-file overlaps explicitly before merging any worktree. Merge,
  commit, push, candidate cut and branch cleanup remain owner-authorized acts.
- Cut the next app version only after the intended source scope is frozen and a
  physical iPad install, archive or TestFlight candidate is actually requested.

## Physical gates

- On representative real media, fast direct-touch and trackpad drag must move
  the waveform, subtitle segments, ruler and playhead from one canonical frame
  transform with `0.0 pt` relative drift on every observed sample.
- The same result is required in normal and edit modes, including direction
  reversal, playback and the relevant zoom levels. The waveform must not
  disappear, fade, change resolution or present a stale position during the
  interaction.
- The current VAD-to-final-DL timing change requires a separate real-audio
  check; deterministic simulator tests do not establish timing quality on the
  owner's media.
- Source review, unit tests, a simulator build, install and readback are
  separate evidence. None closes physical motion by implication.

## Label risks

- Read the main app version/build from `AppVersion.swift`, the Xcode project and
  the one active release note. A dirty worktree is not a release candidate.
- Read PR #21 state and committed head from GitHub. Never treat an uncommitted
  version in its local worktree as the remote PR label or public candidate.
- Build provenance is generated from Git at build time. Confirm the installed
  app's version, build and generated SHA before accepting device logs.
- Reinstalling unchanged code does not create a new candidate; installing
  changed code under an old candidate label is forbidden.

## Closure

- When the stabilization objective closes, remove its shift details here.
  Completed implementation and incident history remain in Git, not in current
  operating documents.
