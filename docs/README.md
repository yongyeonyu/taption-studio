# Developer Documentation Hub

Welcome to the Taption Developer Documentation Hub. This folder contains all the architectural, operational, and verification guides for the Taption workspace.

`docs/old/` 아래 문서는 historical archive다. active 구현/검증 판단에는 먼저 현재 문서를 보고, archived 문서는 정말 필요할 때만 마지막 순위로 참고한다.

---

## Current Snapshot

- Current release checkpoint: `01.00.18 (74)`
- Latest release note: [RELEASE_v01.00.18.md](releases/RELEASE_v01.00.18.md)
- Latest verification snapshot: [test_result.md](test_result.md)
- Current live queue: [ACTION_ITEMS.md](ACTION_ITEMS.md)
- Active NLE plan folder: [NLE/](NLE/)
- Jamini communication pack: [jamini/](jamini/)
- Active architecture goal protocol: [NLE_GOAL_PROTOCOL.md](NLE/NLE_GOAL_PROTOCOL.md)
- Active execution protocol: [NLE_EXECUTION_PROTOCOL.md](NLE/NLE_EXECUTION_PROTOCOL.md)
- Active target-run protocol: [NLE_GOAL_PROTOCOL.md](NLE/NLE_GOAL_PROTOCOL.md) section `NLE_TARGET_RUN`

---

## 1. Documentation Index

Before writing code or starting a development sprint, review these files in order:

1. **Bootstrap Guide**: [AGENTS.md](../AGENTS.md) (Located at the project root - single source of truth for agent rules and bootstrap state)
2. **Agent Harness**: [AGENT_HARNESS.md](AGENT_HARNESS.md) (Taption-specific memory, planning, execution, review, and verified-completion workflow)
3. **NLE Plan Folder**: [NLE/](NLE/) (active NLE plan, protocols, and checkpoint ledger)
4. **Complete NLE Goal Protocol**: [NLE_GOAL_PROTOCOL.md](NLE/NLE_GOAL_PROTOCOL.md) (complete NLE transition goal activation, phase gates, parallel agent protocol, and evidence ledger)
5. **NLE Target Protocol**: [NLE_GOAL_PROTOCOL.md](NLE/NLE_GOAL_PROTOCOL.md) (active `NLE_TARGET_RUN`, agent creation protocol, completion criteria)
6. **NLE Execution Protocol**: [NLE_EXECUTION_PROTOCOL.md](NLE/NLE_EXECUTION_PROTOCOL.md) (long-running execution, sleep guard, clean checkpoints, simulation gates, AV1 codec lane)
7. **Project Structure & Architecture**: [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) (Repo structure, layer rules, and file split guidelines)
8. **Active Backlog Queue**: [ACTION_ITEMS.md](ACTION_ITEMS.md) (Current task list and priorities)
9. **Jamini Communication Pack**: [jamini/](jamini/) (Dex/Jammini scripts, handoffs, role cards, routing rules, and history)
10. **Collaboration Contract**: [cooperation.md](jamini/cooperation.md) (Dex/Jammini delegation rules, debugging discipline, and evidence checkpoints)
11. **QA Policy & Test Plan**: [test_case.md](test_case.md) (Test categories, local fixtures, and expected verification criteria)
12. **Latest Test Results**: [test_result.md](test_result.md) (Validation run logs and reports)
13. **Handoff & Validation**: [HANDOFF.md](HANDOFF.md), [VALIDATION.md](VALIDATION.md) (Current handoff workflow and closeout checklist)
14. **Release Checkpoints**: [releases/](releases/) (Chronological folder containing individual release notes, latest: [v01.00.18](releases/RELEASE_v01.00.18.md))

---

## 2. Operating & Design Policies

For specific technical areas, refer to the following documents:

* **UX & Interaction**: [UX_KEYBOARD_PENCIL_BEHAVIOR.md](UX_KEYBOARD_PENCIL_BEHAVIOR.md)
* **Monetization & Ads**: [MONETIZATION_AND_HELP_POLICY.md](MONETIZATION_AND_HELP_POLICY.md)
* **Local STT / LLM / VAD**: [LOCAL_LLM_WORKFLOW.md](LOCAL_LLM_WORKFLOW.md), [VAD_LICENSE_REVIEW.md](VAD_LICENSE_REVIEW.md)
* **Backup & Sync**: [PROJECT_BACKUP_RECOVERY_POLICY.md](PROJECT_BACKUP_RECOVERY_POLICY.md)
* **Asset & Fixture Specs**: [LOCAL_TEST_FIXTURES.md](LOCAL_TEST_FIXTURES.md)

---

## 3. Retrospective Archives

To avoid repeating past design failures or code regressions, consult:

* **Learnings & Retrospectives**: [lesson_n_learned.md](lesson_n_learned.md)
* **Waste Bin (Failed Experiments)**: [waste_action_item.md](waste_action_item.md)
* **Complete Action History (Active)**: [complete_action_item.md](complete_action_item.md)
* **Complete Action History (Archive)**: [complete_action_item_old.md](old/complete_action_item_old.md)
* **Old / Inactive Documents Archive**: [old/README.md](old/README.md) (Legacy specs, drafts, templates, and archived stale docs. Read only as a last-priority historical reference.)

---

## 4. Temporary Scratch Space

During development, the `.codex_work/` directory can be used for temporary notes, transcripts, or execution scripts. Do not commit anything inside `.codex_work/` to the repository.
