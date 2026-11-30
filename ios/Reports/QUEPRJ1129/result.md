# QUEPRJ1129 — the group queue panel followed the user into other projects

Owner report 2026-11-29 (iPad, 378): the group's queue list stays in the
trackpad widget while working on another project, and pressing 자막 생성 there
starts the group queue. The list must show only in that group's project.

## Cause

- `BatchCaptionQueueCoordinator.isPanelVisible` is "not dismissed and has
  items". It did not look at what the editor holds.
- `ContentView` mounted the panel (`batchCaptionQueueMode`, the iPhone
  overlay) and routed the Auto Caption start to `startBatchCaptionQueue()`
  on that flag alone; the VAD, cut-analysis, translation and silence-cut
  starts were refused on it; `adoptSavedMenuSettings` copied another project's
  saved menu settings into the queue.
- The editor truth already existed for the edit lock
  (`BatchCaptionQueueProcessingAdapter.resolveForegroundPresentation`).

## Solution

- `BatchCaptionQueuePanelPresentationPolicy.presentsInEditor`
  (`BatchCaptionQueueExecutionPolicy.swift`): presented on the home screen,
  with a queue item or the worker's live preview in the editor, during a
  foreground open or a pending queue prompt, and while the queue executes.
  Otherwise not.
- `BatchCaptionQueueCoordinator.isPanelPresentedInEditor` applies it with the
  adapter's resolvers (`isEditorHomeScreenResolver` is new).
- `ContentView.swift` (12 sites), `BatchCaptionQueueStatusLogView` and
  `adoptSavedMenuSettings` use it. Queue execution, import, preview and
  recovery keep `isPanelVisible`.
- Decision made without asking: an executing queue stays presented over
  another project, so a second recognition cannot start beside it.
- Doc: `docs/project_reference/boundaries/batch-queue.md`.

## Acceptance

1. Another project open, idle queue with items: no panel; 자막 생성 runs on the
   open project.
2. Home screen or a group item open: panel shown as before.
3. Reopening the group shows the panel again.

## Evidence

- Simulator `ios/Reports/PLYSTT1129/sim4.log`: 95 tests in 4 suites passed
  (`BatchCaptionQueuePanelPresentationPolicyTests` 5,
  `BatchCaptionQueueCoordinatorTests` incl.
  `idleQueueIsNotPresentedWhileAnotherProjectIsInTheEditor()`,
  `BatchCaptionQueueEditLockPolicyTests`).
- Negative `sim5neg.log` (rule returns true): the coordinator test and
  `anotherProjectInTheEditorHidesAnIdleQueue()` fail; source restored.

## Remaining gates

- Full simulator suite on the 380 source.
- iPad: acceptance 1–3 by the owner (`docs/planning_queue/test.md`).
- No UI test covers the mounted panel.

- Full simulator run on the 380 source (`PLYSTT1129/full380.xcresult`, 2026-11-30): 2129 tests in 87 suites passed.
