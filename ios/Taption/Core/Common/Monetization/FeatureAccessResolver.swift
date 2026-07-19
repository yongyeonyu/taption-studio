import Foundation

enum FeatureAccessState: String, Equatable, Sendable {
    case hidden
    case enabled

    var isVisible: Bool {
        self != .hidden
    }
}

struct FeatureAccess: Equatable, Sendable {
    let state: FeatureAccessState

    static let hidden = FeatureAccess(state: .hidden)
    static let enabled = FeatureAccess(state: .enabled)

    var isVisible: Bool { state.isVisible }
    var isEnabled: Bool { state == .enabled }
    var isUnlocked: Bool { state == .enabled }
}

struct FeatureAccessSnapshot: Equatable, Sendable {
    let internalSettings: FeatureAccess
    let voiceTools: FeatureAccess
    let finalCutProjectExport: FeatureAccess
    let lumaTools: FeatureAccess
    let videoWithSubtitlesExport: FeatureAccess
    let customFontImport: FeatureAccess
    let speakerSettings: FeatureAccess
    let iconAlignment: FeatureAccess
}
