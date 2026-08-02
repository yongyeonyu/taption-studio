# Taption 00.00.07 (8)

- Release app version: `00.00.07`
- Document version: `00.00.07-ios`
- App build number: `8`

This candidate makes every affected subtitle in a whole-segment move use one
exclusive live replacement presentation and makes the editor's immediate
keyboard and pencil transitions deterministic.

## Fixed

- Whole-subtitle movement now suppresses canonical text, fill and chrome for
  both the moved subtitle and every crossed subtitle. Each live replacement
  uses an opaque black body, solid red outline and white text, so neither the
  old blue outline nor gray source text can remain visible during the move.
- The cached SwiftUI fallback uses already-prepared per-segment artwork only
  when the affected-ID set changes; ordinary drag samples continue through the
  retained live surface without extra fallback publication.
- Pencil entry publishes the logical editing target immediately. Keyboard Hide
  commits the active draft and returns directly to normal mode without allowing
  stale timeline or subtitle-list responders to reacquire the keyboard.

## Evidence status

- Focused simulator tests: PASS, 347 passed and 0 failed across the release
  checkpoint, whole-segment move, retained surface, gesture, keyboard-focus
  and input-callback suites.
- Serialized connected-device build: pending.
- Connected-device install and bundle readback: pending.
- Physical-device interaction observation: pending owner run with the
  representative subtitle project.
