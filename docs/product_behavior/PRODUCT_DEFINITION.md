# Taption product definition

## Product statement

Taption is a local-first mobile subtitle production studio that performs Auto
Caption and speaker analysis on device, supports frame-exact editing through
touch and trackpad input, and hands the result off as finished video, subtitle
assets or a project for professional editing tools.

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
- **Shared product behavior:** iPad and iPhone expose the same public behavior;
  only layout and resource tuning may differ.

## Current product boundary

Taption remains a single-video-track subtitle-focused NLE. A new network
service, generative feature, media track or compatibility format is a separate
product scope and cannot silently alter subtitle, project or export truth.
