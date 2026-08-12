import Foundation
import TaptionCoreEngine

/// Taption Engine contract version.
///
/// The engine is the UI-free timeline core under
/// `Taption/Core/Engine/{Frame,Presentation,Policy,Waveform,Sync}`: frame
/// arithmetic, timeline presentation packets, pure editing/playback policy,
/// source-domain waveform peaks and playback synchronization. It never imports
/// UIKit or SwiftUI; `TaptionEngineImportBoundaryTests` enforces that
/// mechanically.
///
/// This versions the *engine contract* only. `AppVersion.current` remains the
/// shipped app version that governs installs, build numbers and release notes;
/// the two are deliberately independent.
///
/// Single source of truth: the public package owns the literal and this app
/// adapter forwards it. `Scripts/validate_version.sh` enforces that wiring.
enum EngineVersion {
    /// Bump when an engine boundary contract changes: a layer is added or
    /// removed, a public engine type moves between layers, or the UI-free
    /// import rule changes.
    static let current = TaptionCoreEngineVersion.current

    static let contractTag = "engine-v\(current)"

    /// The engine layer folders, in dependency-neutral declaration order.
    /// `TaptionEngineImportBoundaryTests` scans exactly these folders.
    static let layers = ["Frame", "Presentation", "Policy", "Waveform", "Sync"]
}
