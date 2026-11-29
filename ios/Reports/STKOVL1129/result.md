# STKOVL1129 — Release app overflowed the main stack at the 896 KB gate

Found 2026-11-29 while preparing candidate 00.03.73 (379).

## Cause

- `ios/Scripts/check_release_stack.sh` runs the Release app with an 896 KB
  main stack (device about 1008 KB, 112 KB headroom). On merged main
  (`54092c371`) it exited 30: the app crashed. It passed at 928 KB and 976 KB.
- The deep getter chain is `ContentView.body` → `decoratedMainNavigationStack`
  → … → `editorCanvasView` → `buildTimelineCache`. The overlay values built
  eagerly in `decoratedMainNavigationStack` sat in its frame while the editor
  below was built.
- Not measured: whether the source before today's merges passed at 896 KB, so
  which change crossed the limit is unknown.

## Solution

`ios/Taption/ContentView.swift`: eight overlays in
`decoratedMainNavigationStack` go through `stackDeferredOverlay { AnyView(...) }`,
whose content closure runs in the body of a separate `StackDeferredOverlay`
view, outside that frame. `.overlay { chapterMarkerMemoPopupOverlay }` is left
as written because `ChapterNavigationListTests` pins that line.

## Acceptance

1. Stack gate passes at 896 KB.
2. Simulator suites unchanged.

## Evidence

- Gate before the fix: rc=30 at 896 KB (`ios/Reports/REVFIX1128/` stack logs).
- Gate after the fix (`ios/Reports/REVFIX1128/stack38-*.log`): 896 KB passed;
  832 KB and 768 KB crashed, so the margin under 896 KB is less than 64 KB.
- Simulator `ios/Reports/REVFIX1128/run38stack.xcresult`: 2034 tests in 82
  suites passed.
- The gate itself is the test that fails without the fix; no unit test covers
  stack depth.

## Remaining gates

- Physical iPad launch of the TestFlight build (device stack, Release).
- Margin is thin: the next deep addition to the `ContentView` chain can cross
  896 KB again. Run the gate before each cut.
