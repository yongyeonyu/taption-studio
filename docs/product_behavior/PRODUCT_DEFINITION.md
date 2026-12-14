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
  Only human text commits suggest one-word replacements; cuts, structural
  edits, translation, Undo/Redo and automatic replacements are not learning
  evidence.
- A repeated correction needs three distinct source cues and Apple on-device
  error-correction approval before automatic registration. When the model is
  unavailable or the meaning is uncertain, manual suggestions remain available.
- Rules match whole words and never change frame timing. A newly registered
  rule applies to current captions with one text Undo. Legacy
  phrase/substring/deletion rules are preserved but never applied automatically.
- Dismiss All closes the current suggestions and keeps observation history, so
  a later human edit can suggest the pair again. Settings drafts preserve rules
  registered while the settings window was open.
- Correction Notes is the active entry; in Release, the AI tab's connection
  sub-tabs (API Keys, AI Agent Connection, AI API Connection) stay hidden and
  Subtitle Learning is disabled, while opt-in cloud STT key entry lives in
  Settings > System. Queue runs freeze correction settings together with the
  Auto Caption configuration.
- Re-apply Corrections uses the rule draft visible at the time of the action
  without saving it; parent Save/Cancel owns note persistence, and the caption
  change reverts with one text Undo.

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
or cloud-publishing NLE. Its clip-transition catalog is owned and frame-exact:
it offers every well-defined effect the two-lane render path supports, and no
effect the path cannot render exactly. Cross Dissolve, Dip to Color, Linear Wipe,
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

Owners and runtime are in `docs/project_reference/boundaries/batch-queue.md`.

- The queue applies one frozen set of Auto Caption settings to a sequential
  list of videos. Folder sources include nested folders. Each item is processed
  from an immutable native project snapshot and advances only after the
  current item returns an actual terminal result. The worker never switches
  the foreground editor between inputs.
- Before a run or after completion/stop, users add, reorder and remove cards.
  Running and paused jobs lock pending-card edits but allow completed cards to
  be removed once their runner has returned; removing a completed card keeps
  its checkpoints, editable project, delivered outputs, name reservations and
  aggregate progress, and never cancels the active item. Records of a fully
  cleared finished batch remain stored; adding new videos starts a fresh queue
  that captures the current settings at its next start.
- Cancel is always available and repeatable. It stops active or queued caption
  work while retaining pending items and completed results for a later resume.
  After cancel, retained queue data no longer owns the main Auto Caption menu
  until an explicit import, group reopen or admitted queue execution shows the
  panel again.
- If an imported batch contains a source already in the queue, the user
  chooses to exclude duplicates, add duplicates or cancel the whole batch
  before any imported card is published. Approved duplicates get independent
  item IDs, checkpoints and output names; existing completed outputs remain
  intact.
- Completed items open and edit while remaining items continue in an
  independent worker. An open uses a separate editable native-project copy;
  editor saves preserve the queue checkpoints and already delivered outputs.
- Saved collections are group projects. Recent Projects shows one row per
  group and identifies group versus individual entries; the project browser
  separates the two kinds. Opening, playing or seeking a group video, or
  changing recognition preferences, does not create an individual project.
  User changes to subtitles, cuts, style, markers or canvas publish an
  individual native project and update its group; opening that registered
  individual reattaches the group and selects the video. A saved group reopens
  all its cards, including previously hidden completed cards. Existing
  projects and original media are retained.
- Transparent MOV files default to the original Files folder under its
  retained access, or the Photos library for Photos sources. SRT files default
  to the app's managed `Documents/project` directory; a user-selected Photos
  SRT folder is an explicit override. A missing project directory requires
  confirmation before creation or execution. One shared ordinal reserves
  names against both output destinations. A no-speech result is successful and
  writes an empty SRT.
- Pause, resume and recovery never replace confirmed outputs. If Photos
  delivery status is ambiguous, the user checks the existing library asset
  before retrying. App background execution follows the continued-analysis
  resource/expiration policy and may pause safely; it is not an unlimited
  background-execution guarantee.
- Physical iPad/iPhone behavior is a separate product evidence gate.
