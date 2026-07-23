# Compatible devices

## Public contract

- Minimum platform: iOS/iPadOS 18.0.
- Public device families: iPad and iPhone.
- Algorithms, project format, editing semantics, analysis and export behavior
  are shared. Only layout and resource tuning may differ.
- Current connected baselines: iPad Pro 12.9-inch (6th generation) and
  iPhone 14 Pro.

## Supported iPad families

- iPad Pro 12.9-inch, 3rd generation and later
- iPad Pro 11-inch, 1st generation and later
- iPad Air, 3rd generation and later
- iPad, 7th generation and later
- iPad mini, 5th generation and later

All iOS 18-compatible iPhones remain enabled. Oldest-device performance is a
release gate, not permission to silently change behavior.

## Resource policy

`DeviceResourceManager` owns preview resolution, waveform density, concurrency,
cache and transient-memory tuning. Editor responsiveness may use available
cores and memory aggressively, but must respond to memory pressure, thermal
state, Low Power Mode and task expiration without corrupting project data.

Original media, canonical subtitle timing, project save and export never switch
to lower-quality proxy truth. Proxies and codec compatibility outputs are
purgeable editor/cache artifacts.

AV1 uses native Apple decode when available; otherwise dav1d decode -> HEVC
compatibility output -> AVPlayer. Direct original-AV1 editor playback is not a
current release claim.

STT2 and other large models must be optional, removable and loaded
sequentially. Disabling a model must not delete saved subtitles or projects.

## Change gate

Before changing deployment target, required SDK, codec route, background
execution, ML model, GPU requirement or device-specific layout:

1. inspect the affected `DeviceResourceManager` path;
2. run focused tests and the relevant physical-device proof;
3. update this file and the release note if support changes;
4. tell the owner before dropping any listed device.
