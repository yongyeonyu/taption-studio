# FINALiER development documents

`docs/` contains current product facts only. Start with the matching repository
skill under [`.agents/skills/`](../.agents/skills/), then open the smallest
owner document needed for the task.

## Current owners

| Path | Sole purpose |
|---|---|
| [`planning_queue/ACTION_ITEMS.md`](planning_queue/ACTION_ITEMS.md) | Durable unfinished work |
| [`project_reference/CODEMAP.md`](project_reference/CODEMAP.md) | Source-owner and focused-test routing |
| [`project_reference/COMPATIBLE_DEVICES.md`](project_reference/COMPATIBLE_DEVICES.md) | Public device and resource contract |
| [`project_reference/FEATURE_BOUNDARIES.md`](project_reference/FEATURE_BOUNDARIES.md) | Feature-ownership rules and the index of [`boundaries/`](project_reference/boundaries/) (per-area feature state and composition ownership) |
| [`project_reference/VERSIONING.md`](project_reference/VERSIONING.md) | Version/build agreement |
| [`quality_validation/VALIDATION.md`](quality_validation/VALIDATION.md) | Meaning and limits of proof surfaces |
| [`product_behavior/PRODUCT_DEFINITION.md`](product_behavior/PRODUCT_DEFINITION.md) | Product scope and principles |
| [`product_behavior/`](product_behavior/) | Current shipping behavior contracts |
| [`release_notes/`](release_notes/) | The one note matching `AppVersion.current` |

Repository procedures, research gates and legal reference material live in the
matching skill:

| Work | Skill |
|---|---|
| Resume | [`taption-resume-work`](../.agents/skills/taption-resume-work/SKILL.md) |
| Timeline/editor | [`taption-edit-timeline`](../.agents/skills/taption-edit-timeline/SKILL.md) |
| Speech/AI/licenses | [`taption-speech-ai`](../.agents/skills/taption-speech-ai/SKILL.md) |
| Validation | [`taption-validate-change`](../.agents/skills/taption-validate-change/SKILL.md) |
| Version/release | [`taption-release-version`](../.agents/skills/taption-release-version/SKILL.md) |
| Physical-device handoff | [`taption-device-handoff`](../.agents/skills/taption-device-handoff/SKILL.md) |
| Documentation | [`taption-maintain-docs`](../.agents/skills/taption-maintain-docs/SKILL.md) |
| Localization | [`taption-localize-ui`](../.agents/skills/taption-localize-ui/SKILL.md) |

## Excluded from docs

- completed implementation, review and incident narratives;
- inactive release notes;
- generated design previews, benchmark results, logs and test fixtures;
- per-chat handoffs, agent prompts and duplicated procedures.

Git retains removed history. Generated proof belongs in `ios/Reports/` or the
active `handoff/` cycle. Reproducible fixtures belong with their generator or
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
