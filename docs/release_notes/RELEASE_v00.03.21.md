# Taption 00.03.21 (325)

- Release app version: `00.03.21`
- Document version: `00.03.21-ios`
- App build number: `325`
- Request: `REV014K455`. Code review Top 10, main commit/push, wireless iPad install and TestFlight Internal delivery are owner-authorized.
- Candidate source: approved current changes plus ten reviewed queue/configuration/export/persistence corrections. Freeze and exact scope are in `ios/Reports/REV014K455/`; record the clean source commit before delivery.

## Changes

- Selected failed-item retry preserves unselected failures and their budgets. Running checkpoints persist job/item elapsed time without rebasing live clocks or counting it twice. Pure execution policy owns selection/retry/metadata merge; cancellation retains separate cleanup ownership and scopes delayed persistence results.
- Frozen STT2 preferences apply independently of optional model IDs. Worker settings evidence covers style, canvas, translation preferences, correction notes, snap and remaining cut preferences.
- Explicit queue output uses checked child/clip indexes and stable export-only cue identities, preserving cloned captions, source IDs, FPS/frame timing and cumulative offsets. WebVTT numbering follows emitted cue order. Nested file failures retain the underlying failed path with bounded cause traversal.
- Includes the preceding approved caption-only processing, confirmed empty-audio/VAD skip, SRT/WebVTT footer, automatic single retry, pressured cut-window scheduling and ready-preview setting preservation. Existing source/projects and user media are preserved.

## Evidence status

- Source compile and 100 distinct exact focused tests PASS, failed/skipped/missing final0. r1 was99/100 with one invalid single-model STT2 fixture; production correctly requires two model slots. Corrected r2 ran only that named test and passed1/1. Both xcresults, eight new regressions and zero-execution checks are in `focused-selector-proof.json`.
- GitHub repository push permission and fresh upstream equality were checked. Protection/rules endpoints returned403 for the private repository plan; do not claim protections exist. Current commit has zero check runs/status contexts. A normal owner-requested main push remains subject to server enforcement.
- Candidate version checkpoint, clean main commit/push, physical build/sign/install/launch/readback, archive/IPA/upload/processing and designated Internal build/tester visibility are the remaining delivery gates; fill only from live evidence.

## Candidate-specific unproved gates

- iPad installed325 bundle/source SHA and launch; source tests do not establish physical behavior.
- TestFlight325 processingVALID and Internal build/tester visibility; archive success does not establish delivery or device installation.
- Physical user-media listening/sync/quality, completed-project screen reopening, battery/CUT ON runs, actual generation-failure retry and explicit Files/Photos video/subtitle output remain the relevant `temp.md` gates. Previous32420-file measurements do not prove unchanged performance for325 or a matched uninterrupted speed gain.
- The earlier recent-project shortcut1→0 cause remains unconfirmed. Baseline records are preserved; this review does not claim a project recovery or deletion.
