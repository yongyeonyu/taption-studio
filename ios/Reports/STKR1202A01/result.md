# STKR1202A01: on-device sticker image generation, roadmap registration

Bridge directive `2026-12-02-stkr1202a01-ondevice-sticker-roadmap.md` (owner
2026-12-02 through 비야): register the idea in the roadmap only. No
implementation and no model research before the owner's separate word.

## Cause

The directive was in `pickle-bridge/inbox/` without a reply. A search of
`docs/`, `pickle-bridge/done/` and `ios/Reports/*/result.md` on `943479433`
for the request ID and for "sticker image" / "스티커 이미지" found nothing:
the item was not registered.

## Solution

- `docs/planning_queue/ACTION_ITEMS.md`: new `FEAT-036 On-device sticker
  image generation` under "Not started — domains and data", beside `FEAT-032`
  (the same after-launch layer). It records the directive's shape, the three
  things not allowed, the first step when started, and that it is separate
  from `FEAT-034` (text stickers, which generate nothing). One sentence in
  "Phase 7 — New capabilities" says it starts only on the owner's word.
- The directive is answered and moved to `pickle-bridge/done/`.
- No code, package, model download or model research.

## Evidence

- `validate_documentation.py` and `git diff --check` pass.

## Remaining gates

- Owner's start word. Then: base-model candidates (licence, Core ML
  convertibility, measured iPad speed) reported before a choice.
