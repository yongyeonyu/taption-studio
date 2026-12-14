# FINALiER development documents

`docs/` contains current product facts only. Start with the matching repository
skill under [`.agents/skills/`](../.agents/skills/), then open the smallest
owner document needed for the task.

## Current owners

| Path | Sole purpose |
|---|---|
| [`../AGENTS.md`](../AGENTS.md) | Always-on invariants, Git/build safety and skill routing |
| [`planning_queue/ACTION_ITEMS.md`](planning_queue/ACTION_ITEMS.md) | The only planning file (owner, 2026-12-01): durable unfinished work, the current release plan, the resume prompt for the next AI, and the owner's remaining-work and physical-device test checklist |
| [`project_reference/CODEMAP.md`](project_reference/CODEMAP.md) | Source-owner and focused-test routing |
| [`project_reference/COMPATIBLE_DEVICES.md`](project_reference/COMPATIBLE_DEVICES.md) | Public device and resource contract |
| [`project_reference/FEATURE_BOUNDARIES.md`](project_reference/FEATURE_BOUNDARIES.md) | Feature-ownership rules and the index of [`boundaries/`](project_reference/boundaries/) (per-area feature state and composition ownership) |
| [`project_reference/VERSIONING.md`](project_reference/VERSIONING.md) | Version/build agreement |
| [`project_reference/TESTFLIGHT_PIPELINE.md`](project_reference/TESTFLIGHT_PIPELINE.md) | TestFlight trigger, credential resolution and delivery verification |
| [`quality_validation/VALIDATION.md`](quality_validation/VALIDATION.md) | Meaning and limits of proof surfaces |
| [`release_notes/`](release_notes/) | The one note matching `AppVersion.current` |
| [`help_backlog.md`](help_backlog.md) | Per-feature notes for the final Help rewrite; the app Help is not edited from here |

## Product behavior contracts

[`product_behavior/`](product_behavior/) holds current shipping behavior and the design records of unshipped work, each marked as such:

| Path | Sole purpose |
|---|---|
| [`PRODUCT_DEFINITION.md`](product_behavior/PRODUCT_DEFINITION.md) | Product scope, principles and non-goals |
| [`SUBTITLE_SEGMENT_UX_SCENARIO.md`](product_behavior/SUBTITLE_SEGMENT_UX_SCENARIO.md) | Subtitle-segment selection, edit-mode and timeline interaction contract |
| [`KEYBOARD_INPUT_SCENES.md`](product_behavior/KEYBOARD_INPUT_SCENES.md) | Keyboard/text-edit entry and exit scenes |
| [`EXTERNAL_KEYBOARD_SHORTCUTS.json`](product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json) | Reference list of external-keyboard keys per mode (does not bind keys) |
| [`EDITOR_INPUT_CALLBACK_VISIBILITY.md`](product_behavior/EDITOR_INPUT_CALLBACK_VISIBILITY.md) | Publication order and budget before an input callback returns |
| [`CUT_ANALYSIS_LEVEL_CONTRACT.md`](product_behavior/CUT_ANALYSIS_LEVEL_CONTRACT.md) | Meaning of the cumulative Cut Analysis level |
| [`SUBTITLE_VIDEO_EXPORT_CONTRACT.md`](product_behavior/SUBTITLE_VIDEO_EXPORT_CONTRACT.md) | Subtitle video export user surface and output semantics |
| [`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`](product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md) | What may leave the device for external AI subtitle review |
| [`EXTERNAL_AI_CONNECTION_DESIGN.md`](product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md) | Unshipped external-AI design decisions: BYOA record for `FEAT-028` and the 2026-11-29 switch to the app-owned relay default (`FEAT-031`) |
| [`PERSONALIZATION_AI_DESIGN.md`](product_behavior/PERSONALIZATION_AI_DESIGN.md) | Personalization-AI architecture for `PERS1201A01` (`FEAT-032`; stages 0–1 in source, off): owners, stage order, risks, owner choices |
| [`FCPXML_STYLE_LEARNING_1208.md`](product_behavior/FCPXML_STYLE_LEARNING_1208.md) | Unshipped record `FCPCUT1208`: FCPXML round trip, cut-rhythm learning and silence/emphasis presets — not approved to start |
| [`PRIVACY_MOSAIC_DESIGN.md`](product_behavior/PRIVACY_MOSAIC_DESIGN.md) | Unshipped record `PRIVMOS1208`: one-tap on-device face, plate and logo masking (free feature) — not approved to start |
| [`CANVAS_EXPORT_ENCODER_DESIGN.md`](product_behavior/CANVAS_EXPORT_ENCODER_DESIGN.md) | ADR `CANVENC1201` (accepted): canvas-to-export parity and the BOKKI Encoder HEVC engine in FINALiER |
| [`MONETIZATION_AND_HELP_POLICY.md`](product_behavior/MONETIZATION_AND_HELP_POLICY.md) | Paid-upfront pricing, no-ads/no-IAP policy and the Help copy source rule |
| [`SUBTITLE_EMPHASIS_DESIGN.md`](product_behavior/SUBTITLE_EMPHASIS_DESIGN.md) | Accepted record `EMPHDS1213` (2026-12-13): subtitle emphasis as a separate layer apart from speaker colour, in SRT, preview and video (`FEAT-028` Phase 4); all stages in source since 391, device check open |
| [`SUBTITLE_HANDWRITING_EFFECT_DESIGN.md`](product_behavior/SUBTITLE_HANDWRITING_EFFECT_DESIGN.md) | Unbuilt record `FEAT-039` part B: a caption written by a pen, set like the typing effect; owner choices B1–B3 open |
| [`TEXT_STICKER_DECOR_DESIGN.md`](product_behavior/TEXT_STICKER_DECOR_DESIGN.md) | Stickers and decoration contract (`FEAT-034`), in the app since 2026-12-08 |
| [`EMOTICON_INTERCHANGE_DESIGN.md`](product_behavior/EMOTICON_INTERCHANGE_DESIGN.md) | Emoticons in other editors' files: the Final Cut bundle part is in source (`FCPEMO1214`), LumaFusion waits for the owner's sample archive |
| [`TIMELINE_LAYERS_DESIGN.md`](product_behavior/TIMELINE_LAYERS_DESIGN.md) | In-place clip reorder (stage 1, in source) and the unbuilt layer stages 2–5 (`LAYDRG1205`) |
| [`MULTIPLATFORM_SUPPORT_PLAN.md`](product_behavior/MULTIPLATFORM_SUPPORT_PLAN.md) | Unshipped Mac Catalyst, iPhone and iPhone Duo plan (`FEAT-035`, `MACCAT1205`); the Mac Catalyst build is in `main`, not shipped |

Repository procedures, research gates and legal reference material live in the
matching skill:

| Work | Skill |
|---|---|
| Resume | [`taption-resume-work`](../.agents/skills/taption-resume-work/SKILL.md) |
| Timeline/editor | [`taption-edit-timeline`](../.agents/skills/taption-edit-timeline/SKILL.md) |
| Avatar packs | [`taption-avatar-pack`](../.agents/skills/taption-avatar-pack/SKILL.md) |
| Speech/AI/licenses | [`taption-speech-ai`](../.agents/skills/taption-speech-ai/SKILL.md) |
| Validation, builds, work volume | [`taption-validate-change`](../.agents/skills/taption-validate-change/SKILL.md) |
| Version/release | [`taption-release-version`](../.agents/skills/taption-release-version/SKILL.md) |
| Physical-device handoff, shared-device queue | [`taption-device-handoff`](../.agents/skills/taption-device-handoff/SKILL.md) |
| Documentation | [`taption-maintain-docs`](../.agents/skills/taption-maintain-docs/SKILL.md) |
| Localization | [`taption-localize-ui`](../.agents/skills/taption-localize-ui/SKILL.md) |

## Excluded from docs

- completed implementation, review and incident narratives;
- inactive release notes;
- generated design previews, benchmark results, logs and test fixtures;
- per-chat handoffs, agent prompts and duplicated procedures.

Git retains removed history. Generated proof belongs in `ios/Reports/` or the
active `handoff/` cycle (the folder exists only while a cycle is open; the
completed 314, 315 and 377 packets were removed on 2026-12-01). Reproducible fixtures belong with their generator or
test owner, never under `docs/`.

Before trusting a path, symbol, count or device fact, confirm it against current
source or current-session evidence.

## Shared package contracts

Public package APIs remain beside their source. Queue execution/progress rules
are owned by [TaptionCoreEngine](../ios/Packages/TaptionCoreEngine/API_CONTRACT.md);
file identity, proofs, contained paths and bounded reads are owned by
[TaptionFileSupportKit](../ios/Packages/TaptionFileSupportKit/API_CONTRACT.md).
Use CODEMAP for their app adapters and focused tests. App release labels and
independently versioned package contracts are separate.
