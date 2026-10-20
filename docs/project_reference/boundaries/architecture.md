# Architecture and platform boundaries

Component registry, dependency graph and the thermal workload ladder. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Component registry and dependency graph boundary (`PL8R4M2Q7V`)

- `ios/Scripts/build_dependency_graph_report.py` is the read-only graph
  owner. Its component graph reconciles Xcode-linked products and targets,
  all local `Package.swift` manifests, `Package.resolved` pins, declared
  binary targets and native/runtime provenance. The dated evidence also keeps
  the app-owned direct-import and bridging-header observations separate, since
  Xcode product linkage alone does not identify adapter ownership.
- The registry direction is always `consumer -> dependency`. Every node has a
  stable ID, kind, scope (`shipping` or `build_test`) and source owner; every
  edge has a relation, scope and a resolvable provenance owner. The
  `swiftpm_manifest_dependency`,
  `xcode_package_product`, `declared_binary_target`, `xcode_framework` and
  `native_source_provenance` are the only registry relations. A direct Swift or
  C bridge import is an adapter observation and never licenses a reverse
  package edge.
- `ios/Reports/PL8R4M2Q7V/dependency-graph.json` and
  `ios/Reports/PL8R4M2Q7V/dependency-graph.md` are the date-fixed snapshot for
  this request. They are evidence of the inspected worktree, not source of
  runtime version truth, package resolution, build output or license approval.
  The report must never resolve packages, build targets, move source or change
  the Xcode project.
- The focused route remains
  `ios/Scripts/test_build_dependency_graph_report.py`: deterministic output,
  bidirectional manifest/Xcode reconciliation, shipping versus build/test
  scope, binary/native runtime coverage, adapter inventory and directed-cycle
  readback. A clean inventory and zero detected cycles do not admit a module
  extraction or a runtime change.
- `ios/Scripts/build_dependency_version_catalog.py` generates the immutable
  `Resources/DependencyVersions.json` from pinned repository inputs; Help
  (`Core/Common/Help/HelpContent.swift`, Detailed Version) only decodes it.
  The catalog must not own graph discovery, package resolution, network access
  or runtime execution, and there is no runtime `TaptionDependencyCatalogKit`
  or duplicate registry API. Neither script resolves packages, builds targets
  or mutates runtime source; reports belong under `ios/Reports/`.
- Package target restructuring, a new package and a catalog schema change each
  require a separate allowlist, owner registration, focused proof and
  build/runtime evidence. A package may depend only on lower-level value/policy
  packages and permitted system frameworks: no reverse edge from
  `TaptionSubtitlePolicy` to `TaptionVideoOutputKit`, from `TaptionCoreEngine`
  to `TaptionSpeechServerCore`, or from any package to an app-owned adapter.

## Thermal workload ladder (`THM018`)

- `Core/Common/Utilities/ThermalWorkloadPolicy.swift` is the single owner of
  how heat changes work. Owner rule (2026-10-18): a thermal warning never slows
  work; only the truly dangerous level lowers performance, and the work keeps
  running. The ladder is `.nominal`/`.fair` = full speed, `.serious` = full
  speed plus an optional notice, `.critical` = degraded but running. Pausing is
  the last resort after `criticalPauseEscalationSeconds` (90 s) of continuous
  `.critical`; owners that cannot pause cancel safely after
  `criticalCancelEscalationSeconds` (300 s). Paused work resumes as soon as the
  device leaves `.critical`. Memory pressure, Low Power Mode, battery and
  background-expiration gates are unchanged and stay with their owners.
- Degradation knobs per workload at `.critical`: queue worker, Whisper
  recognition and cut analysis collapse the governor burst to one background
  worker, insert the 250 ms analysis checkpoint delay and refuse new optional
  work (STT2, ensemble, passive prewarm, local-LLM load, maximum-performance
  lane); the subtitle/burned export loops spend a 50 ms inter-frame delay on
  their existing 50% duty cycle; editor presentation and the transient device
  tier drop one step. The collection cut export has no inner pacing knob and
  relies on the cancel escalation alone.
- Consumers read the ladder instead of comparing against `.serious` or
  `.nominal`: `AdaptiveResourceBudgetPolicy`, `AdaptiveResourceRecoveryPolicy`
  (a retained critical constraint is expressed as `.critical` so hysteresis
  keeps the degraded rung), `BackgroundAnalysisCheckpointPolicy`,
  `DeviceResourceManager`, `VideoCutAnalysisExecutionPolicy`,
  `BurnedSubtitleVideoDeviceProfile`, `WhisperRecognitionEnsemblePlanner`,
  `WhisperRecognitionSTT2ExecutionPolicy`, the passive prewarm gate, the
  manual-analysis maximum-performance gate, `SubtitleVideoExportThermalNotice`
  (shown only while the export is actually paced), the two export render
  loops, `BatchCaptionQueueCoordinator` (pause after sustained critical) and
  the two collection output coordinators (`ThermalCancelEscalation`). The
  package policies `ExportThermalThrottlePolicy` and
  `SpeechRuntimeResourceGovernor`/`LocalLLMRuntime` cannot import the app and
  implement the same critical-only rule; `ThermalWorkloadPolicyTests` pins the
  parity, every state per workload, the escalation windows and a source
  contract that no app file keeps a private warning-level heat rule.
