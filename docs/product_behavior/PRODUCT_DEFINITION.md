# FINALiER product definition

## Product statement

FINALiER is a local-first spoken-content editor and mobile subtitle production
studio. It performs Auto Caption and speaker analysis on device, supports
frame-exact editing through touch and trackpad input, and hands the result off
as finished video, subtitle assets or a project for professional editing tools.

FINALiER is not defined only as an iPad Auto Caption app. Auto Caption is one
stage of a complete production workflow:

1. ingest and preserve one video's source timing;
2. run local speech and speaker analysis;
3. edit captions and timeline decisions at exact project frames;
4. preserve project truth through save, reopen and export;
5. deliver video, subtitle or professional-editor handoff assets.

## Word-only correction notes

- The first automatic-recognition text is retained as optional project context.
  Human text commits suggest one-word replacements; cuts, structural edits,
  translation, Undo/Redo and automatic replacements are not learning evidence.
- A repeated correction needs three distinct source cues and Apple on-device
  error-correction approval before automatic registration. Unsupported or disabled
  model availability or uncertain meaning leaves manual suggestions available.
- Newly registered rules apply to current captions with one text Undo. Rules
  match whole words and do not change frame timing. Legacy rules are preserved;
  phrase/substring/deletion rules are excluded from automatic application.
- Dismiss All closes the current suggestions, retaining observation history.
  A later human edit can suggest the pair again. Settings drafts preserve rules
  registered while the settings window was open.
- AI Services and Subtitle Learning retain their implementations but are disabled;
  Correction Notes is the active entry. Queue runs freeze correction settings
  together with the main Auto Caption configuration.
- Explicit Re-apply Corrections uses the rule draft visible at the time of the
  action, without saving that draft. Parent Save/Cancel still owns note persistence;
  the resulting caption change can be reverted with one text Undo.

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

FINALiER remains a single-video-track subtitle-focused NLE. A new network
service, generative feature, media track or compatibility format is a separate
product scope and cannot silently alter subtitle, project or export truth.

FINALiER does not compete as a full multicam, color-grading, plug-in transition
or cloud-publishing NLE. Its clip-transition catalog is owned and frame-exact
(owner decision 2026-10-16: offer as many well-defined effects as the existing
two-lane render path supports). Cross Dissolve, Dip to Color, Linear Wipe,
Diagonal Wipe, Split, Push, Slide, Reveal, Cross Zoom, Blur Dissolve, Luma
Fade, Circle Iris and Box Iris each have one mathematical definition in
`TaptionCoreEngine`; preview, playback, burned export and external flattening
render that one frame plan, with A exact on the first overlap frame and B exact
on the last. Audio uses the optional equal-power crossfade on the same frame
clock. Unknown effect identities from newer builds are retained and play as
hard cuts. Editable FCPXML writes an effect as its Final Cut Pro transition
only when that resource was observed in Final Cut Pro exports; any other effect
is written as Cross Dissolve and the export result states how many were
substituted. Final Cut Pro rendering of those transitions is not claimed
without receiving-tool evidence.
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
and aggregate progress; it does not cancel the active item.
Cancel is always available. It stops active or queued caption work while
retaining pending items and completed results for a later resume; repeated
cancel is harmless. The floating panel dismisses in the cancel callback;
retained queue data no longer owns the main Auto Caption menu until an explicit
import, group reopen or admitted queue execution shows the panel again.
Completed cards can also be removed during a foreground
open or duplicate confirmation. Import/publication and runner teardown retain
their short mutation locks, and the current runner item cannot be removed.
Records from a
fully cleared finished batch remain stored; adding new videos
starts a fresh queue and captures the current settings at its next start.
Completed items can be opened and edited while remaining queue items continue processing
in an independent worker. Opens use a separate editable native-project copy;
editor saves preserve the queue checkpoints and already delivered outputs.
Saved collections are group projects. Recent Projects shows one row per group
and identifies group versus individual entries; the project browser separates
the two kinds. Merely opening, playing or seeking a group video, or changing
recognition preferences, does not create an individual project. Internal
analysis checkpoints remain available for group recovery. User changes to
subtitles, cuts, style, markers or canvas publish an individual native project
and update its group. Opening that registered individual reattaches the group
and selects the video so later edits remain part of the group. A saved group
reopens all its cards, including previously hidden completed cards. Existing
projects and original media are retained.
The worker does not switch the foreground editor between inputs. App background
execution follows the continued-analysis resource/expiration policy and may
pause safely; this is not an unlimited background-execution guarantee. If an imported batch
contains a source already in the queue, ask whether to exclude duplicates,
add duplicates or cancel the whole batch before publishing any imported cards.
Approved duplicates get independent item IDs, checkpoints and output names;
existing completed outputs remain intact. Each item is processed from
an immutable native FCPXML project snapshot and may advance only after the
current item returns an actual terminal result. Transparent MOV files default
to the original Files folder under its retained access, or the Photos library
for Photos sources. SRT files default to the app's managed `Documents/project`
directory. A missing project directory requires confirmation before creation
or execution. A user-selected Photos SRT folder remains an explicit override.
One shared ordinal reserves names against both output destinations; an SRT
delivery receipt identifies its actual destination for interrupted/retried work.
A no-speech result is successful
and writes an empty SRT. Persisted queue state, a single-runner lock and
validated output proofs support pause, resume and recovery without replacing
confirmed outputs. If Photos delivery status is ambiguous, users must check
the existing library asset before retrying. Physical iPad/iPhone behavior is
not yet verified and remains a separate product evidence gate.
