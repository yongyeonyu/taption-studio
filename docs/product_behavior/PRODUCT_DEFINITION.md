# Taption product definition

## Product statement

Taption is a local-first spoken-content editor and mobile subtitle production
studio. It performs Auto Caption and speaker analysis on device, supports
frame-exact editing through touch and trackpad input, and hands the result off
as finished video, subtitle assets or a project for professional editing tools.

Taption is not defined only as an iPad Auto Caption app. Auto Caption is one
stage of a complete production workflow:

1. ingest and preserve one video's source timing;
2. run local speech and speaker analysis;
3. edit captions and timeline decisions at exact project frames;
4. preserve project truth through save, reopen and export;
5. deliver video, subtitle or professional-editor handoff assets.

## Product principles

- **Local first:** speech, speaker and timing analysis runs on device by
  default. Any network-backed feature must be optional, explicit and isolated
  from project truth.
- **Frame truth:** source FPS, frame boundaries, subtitle timing, clip mapping,
  project data and export output remain exact across every UI surface.
- **Touch first, pointer complete:** direct touch and trackpad input share one
  interaction contract and one visible frame mapping.
- **Professional handoff:** exports are editable, attributable and verifiable;
  compatibility claims require evidence from the receiving tool.
- **Evidence backed:** source, tests, build, install/readback, physical behavior
  and distribution state are reported separately.
- **Concurrent analysis:** Auto Caption, Cut Analysis, speaker recognition,
  translation and VAD may run while playback and foreground subtitle editing
  continue. Foreground edits remain authoritative; background results merge by
  current project identity, stable IDs and source revisions and may never roll
  back or overwrite a conflicting user edit.
- **Shared product meaning:** iPad and iPhone use the same project schema,
  frame/edit semantics and export meaning. Layout, resource policy and exposed
  editing surfaces may differ when project interoperability is lossless.

## Canonical data meanings

Do not overload subtitles with every spoken-content responsibility. As the
matching feature is introduced, keep these meanings separate:

| Data | Meaning |
|---|---|
| Transcript | what was spoken, including word timing, confidence, speaker and recognition provenance |
| Subtitle | what is shown on screen, including segmentation and style |
| Script | text intended for recording or synthesized voice |
| Translation | a language-specific track derived without replacing its source |
| Edit decision list | non-destructive clip decisions derived from transcript review |
| Voice clip | recorded or synthesized audio installed on an owned audio lane |
| Word Motion | word-level visual timing and presentation overrides |

## Current product boundary

Taption remains a single-video-track subtitle-focused NLE. A new network
service, generative feature, media track or compatibility format is a separate
product scope and cannot silently alter subtitle, project or export truth.

Taption does not compete as a full multicam, color-grading, transition-library
or cloud-publishing NLE. Its transition surface starts with a frame-exact
dissolve; that single owned effect does not imply a general transition library.
Its owned advantage is local Korean spoken-content analysis, precise review and
correction, text-driven non-destructive cleanup, word-level caption presentation
and professional-editor handoff.

## Batch Caption Queue (`QUE930F258`)

The queue applies one frozen set of Auto Caption settings to a sequential list
of videos. Folder sources include nested folders.
Before a run or after completion/stop, users can add, reorder and remove queue
cards. Running and paused jobs lock pending-card edits, but allow completed
cards to be removed after their runner has returned. Removing completed cards
preserves checkpoints, editable projects, delivered outputs, name reservations
and aggregate progress; it does not cancel the active item. Records from a
fully cleared finished batch remain stored; adding new videos
starts a fresh queue and captures the current settings at its next start.
Completed items can be opened and edited while remaining queue items continue processing
in an independent worker. Opens use a separate editable native-project copy;
editor saves preserve the queue checkpoints and already delivered outputs.
The worker does not switch the foreground editor between inputs. App background
execution follows the continued-analysis resource/expiration policy and may
pause safely; this is not an unlimited background-execution guarantee. If an imported batch
contains a source already in the queue, ask whether to exclude duplicates,
add duplicates or cancel the whole batch before publishing any imported cards.
Approved duplicates get independent item IDs, checkpoints and output names;
existing completed outputs remain intact. Each item is processed from
an immutable native FCPXML project snapshot and may advance only after the
current item returns an actual terminal result. Files sources save numbered
SRT and transparent MOV outputs beside the original source under its retained
folder access. Photos sources save the SRT in the selected Files folder and
the transparent MOV in the Photos library. A no-speech result is successful
and writes an empty SRT. Persisted queue state, a single-runner lock and
validated output proofs support pause, resume and recovery without replacing
confirmed outputs. If Photos delivery status is ambiguous, users must check
the existing library asset before retrying. Physical iPad/iPhone behavior is
not yet verified and remains a separate product evidence gate.
