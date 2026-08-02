# Taption 00.00.08 (9)

- Release app version: `00.00.08`
- Document version: `00.00.08-ios`
- App build number: `9`

This candidate implements the complete MTE-01 through MTE-18 editor pass
without changing project timing, source FPS, or export semantics.

## Fixed

- Chapter copying preserves each marker's exact project timestamp. Marker memo
  editing now uses localized Delete, Cancel, and Save actions, displays project
  timecode, preserves marker identity during a collision-safe move, and keeps
  marker/warning slots and semantic colors consistent.
- Long warning previews use a themed, 70%-dimmed, bounded scroll surface.
  Subtitle chrome has continuous zoom LOD, and waveform, clip, time badge, and
  ruler/playhead layers use the required shared geometry and z-order.
- Trackpad detailed search uses the `.25`, `.5`, `.7`, and `1` vertical
  detents with direct horizontal scrubbing. Shuttle speed is reflected by the
  shared red/green knob shape and one bottom-menu guide.
- Speaker filters are localized projection-only controls. They never mutate
  subtitle identity, timing, or the timeline.
- Edit exit retains a single transition owner: only the pencil toggle and the
  explicit software-keyboard Hide token can leave editing. The post-cache
  subtitle presentation is published synchronously before the input callback
  returns, including the portrait software-keyboard path.

## Evidence status

- Source and localization validation: pending candidate rerun.
- Focused simulator test execution: unproved; the previous simulator test
  manager stalled before producing a candidate result bundle.
- Serialized connected-device build: pending candidate rerun.
- Connected-device install and bundle readback: pending.
- Physical-device interaction observation: pending owner run with the
  representative subtitle project.
