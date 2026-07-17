# RELEASE v01.03.10

Release app version: `01.03.10`
Document version: `01.03.10-ios`
App build number: `342`

Status: `INTEGRATED_REVIEW_CANDIDATE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope — 3-lane integrated review (Dex batch x KPD rounds x merge seams)

18 fixes over 29072b4e7..e94265016. Highlights: residual-keyboard hold now
survives play/pause/navigation and dies on the hide key; transport reserve
widths fit the 8-button row (pencil overflow); scissors toggle hold back to
the owner-spec 0.5s; ui11 separators actually visible (+fallback parity);
split-draft modal guards scissors/two-finger cuts; palm cannot undo/redo,
cut, or end an editing session while the pencil is live; clip-boundary
toast only on real seams; split clamp safe on 1-frame segments; Canvas/
Adjust 44pt touch shape; landscape split-scrub + scissors toast parity.
Carries 341 (clip honest UI + keyboard cleanup), 340, 339.
