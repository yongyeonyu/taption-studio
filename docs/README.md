# Developer Documentation Hub

Taption 개발 문서 허브입니다. 루트에는 이 네비게이션 파일만 두고, 실제 개발 문서는 역할별 폴더로 정리합니다.

`docs/archive_legacy/` 아래 문서는 historical archive입니다. 현재 구현/검증 판단은 active 문서를 먼저 보고, archived 문서는 정말 필요할 때만 마지막 순위로 참고합니다.

---

## Current Snapshot

- Current source version: `01.00.72 (129)`
- Latest TestFlight delivery proof: `01.00.71` / build `128` (`VALID` / `INTERNAL_ONLY`)
- Latest release note: [RELEASE_v01.00.72.md](release_notes/RELEASE_v01.00.72.md)
- Latest verification snapshot: [test_result.md](quality_validation/test_result.md)
- Current live queue: [ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md)
- NLE reference/proof folder: [nle_engine/](nle_engine/)
- Real-device validation: [real_device_testing/](real_device_testing/)
- Agent communication reference: [agent_communication/](agent_communication/)
- Active NLE goal protocol: [NLE_GOAL_PROTOCOL.md](nle_engine/NLE_GOAL_PROTOCOL.md)
- Active NLE execution protocol: [NLE_EXECUTION_PROTOCOL.md](nle_engine/NLE_EXECUTION_PROTOCOL.md)

---

## Active Reading Order

1. [AGENTS.md](../AGENTS.md)
2. [ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md)
3. [term_mapping.md](project_reference/term_mapping.md)
4. [CODEMAP.md](project_reference/CODEMAP.md)
5. [CHANGE_IMPACT_ANALYSIS.md](workflow_operations/CHANGE_IMPACT_ANALYSIS.md)
6. [VALIDATION.md](quality_validation/VALIDATION.md)
7. [test_result.md](quality_validation/test_result.md)
8. [HANDOFF.md](workflow_operations/HANDOFF.md)

Agent workflow detail lives in [AGENT_HARNESS.md](workflow_operations/AGENT_HARNESS.md).
Reusable pre/post change analysis lives in
[taption-change-impact-analysis](../.codex/skills/taption-change-impact-analysis/SKILL.md).

Everything else is reference, proof, policy, or archive. Do not read broad
history before identifying the current owner path.

## Folder Map

| Folder | Purpose |
| --- | --- |
| [planning_queue/](planning_queue/) | Live queue, compact roadmap, completed items, lessons, and rejected experiments. |
| [workflow_operations/](workflow_operations/) | Agent harness, handoff workflow, automation logging, local LLM workflow, and templates. |
| [project_reference/](project_reference/) | Project structure, code map, device compatibility, terminology, branding, and versioning. |
| [quality_validation/](quality_validation/) | Validation policy, test cases, test results, fixtures, and focused QA checklists. |
| [real_device_testing/](real_device_testing/) | Debug/Beta-only connected-device validation script, logs, snapshots, and checklist. |
| [product_behavior/](product_behavior/) | UX, monetization, backup/recovery, subtitle behavior, export design, and licensing policy. |
| [nle_engine/](nle_engine/) | Compact NLE protocols plus archived/reference checkpoint ledgers. |
| [speech_stt/](speech_stt/) | Compact Recognition/STT reference plus archived/reference checkpoint documents. |
| [validation_evidence/](validation_evidence/) | JSON proof packets, release-gate evidence, and validation matrix artifacts. |
| [agent_communication/](agent_communication/) | Historical Dex/Jammini/KPD scripts, current manual KPD handoffs, role cards, routing rules, and history. |
| [release_notes/](release_notes/) | Versioned release notes. |
| [architecture_decisions/](architecture_decisions/) | Decision records and architecture notes. |
| [archive_legacy/](archive_legacy/) | Old specs, drafts, stale plans, and historical archives. |

---

## Common Routes

- Current backlog: [planning_queue/ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md)
- Current NLE/Whisper/action queue: [planning_queue/ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md)
- Historical full-doc snapshots: [archive_legacy/live_doc_full_snapshots_20260628/](archive_legacy/live_doc_full_snapshots_20260628/)
- Historical handoff packets: [archive_legacy/handoff_packets_20260628/](archive_legacy/handoff_packets_20260628/), [archive_legacy/handoff_packets_20260708/](archive_legacy/handoff_packets_20260708/)
- Archived next-chat prompt: [archive_legacy/root_docs_20260708/NEXT_CHAT_PROMPT_20260628_v01_00_19.md](archive_legacy/root_docs_20260708/NEXT_CHAT_PROMPT_20260628_v01_00_19.md)
- Device support truth: [project_reference/COMPATIBLE_DEVICES.md](project_reference/COMPATIBLE_DEVICES.md)
- Real-device validation: [real_device_testing/README.md](real_device_testing/README.md)
- Latest validation log: [quality_validation/test_result.md](quality_validation/test_result.md)
- Latest release note: [release_notes/RELEASE_v01.00.72.md](release_notes/RELEASE_v01.00.72.md)

---

## Scratch Space

During development, the `.codex_work/` directory can be used for temporary notes, transcripts, or execution scripts. Do not commit anything inside `.codex_work/` to the repository.
