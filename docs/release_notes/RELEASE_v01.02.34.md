# RELEASE v01.02.34

Release app version: `01.02.34`
Document version: `01.02.34-ios`
App build number: `266`

## Changes

- Threads the sorted-input hint through cold timeline rebuilds and removes an
  unused display-index dictionary allocation.
- Keeps the timeline cache warm across supported single-retime, drag commit,
  drag cancel, add, delete, split, merge, undo and redo subtitle mutations by
  installing an equivalent timing or replacement splice.
- Keeps unsupported topology changes fail-open on the existing full-rebuild
  path.
- Promotes a held slice gesture from the 50% split detent to the 100%
  delete/merge stage after 0.5 seconds while retaining the hard-sweep pin.

## Validation

- KPD simulator focused regressions: `66/66 PASS`.
- Dex focused timeline splice/row/index/slice/frame-grid/undo regressions:
  `66/66 PASS`; generic Debug and generic Release builds PASS.
- Connected-iPad A/B, physical detent feel, archive and TestFlight delivery are
  pending and are not claimed by this note until their artifacts are recorded.
