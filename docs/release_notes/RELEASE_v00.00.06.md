# Taption 00.00.06 (7)

- Release app version: `00.00.06`
- Document version: `00.00.06-ios`
- App build number: `7`

This candidate prevents layout-driven subtitle responder handoffs from being
misclassified as an explicit software-keyboard Hide action and aligns every
subtitle changed by reorder with the same live replacement presentation.

## Fixed

- Independent subtitle reorder now hides every affected canonical segment and
  gives the moving subtitle and every crossed subtitle the same opaque black
  fill, current white text and solid red outline at their live preview slots.
- Subtitle text input now has one authoritative focus owner for the current
  logical edit target. The edit-mode overlay deterministically replaces its
  inline timeline fallback, while stale timeline or subtitle-list responders
  cannot reacquire focus or create a software-keyboard Hide token.
- Subtitle double-tap routes were audited and remain selection or retarget
  gestures only. Terminal edit-mode exit remains limited to the pencil toggle
  and an owner-confirmed software-keyboard Hide token.

## Evidence status

- Focused simulator tests: PASS, 183 passed and 0 failed across the reorder
  surface, responder ownership, keyboard-exit source contract and text-input
  suites.
- Serialized connected-device build: pending.
- Connected-device install and bundle readback: pending.
- Physical-device interaction observation: pending owner run with the
  representative subtitle project.
