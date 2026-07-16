import Foundation

/// Entitlement state for the paid-upfront app.
///
/// The first public release ships as a paid-upfront app with no ads and no
/// in-app purchases, so every install is fully entitled to all shipping
/// features. This is kept as a small value type so the existing feature-access
/// call sites stay stable, but it no longer models any ad or purchase state.
struct MonetizationState: Equatable, Codable, Sendable {
    var isEntitled: Bool

    nonisolated init(isEntitled: Bool = true) {
        self.isEntitled = isEntitled
    }

    /// The paid-upfront app is always fully entitled.
    nonisolated static let entitled = MonetizationState(isEntitled: true)
}

/// Single source of truth for the first public release configuration.
///
/// The paid-upfront, no-ads decision is now structural: there is no ad SDK, no
/// ad surface, and no in-app purchase. Every runtime state resolves to fully
/// entitled.
enum FirstPublicReleasePolicy {
    nonisolated static let isPaidUpfrontApp = true
    nonisolated static let includesOnDeviceRecognition = true

    nonisolated static func resolvedMonetizationState(
        from state: MonetizationState = .entitled
    ) -> MonetizationState {
        _ = state
        return .entitled
    }
}

/// Output kinds the editor can export. Retained for export logging/state; no
/// longer carries any ad placement.
enum ExportOutputKind: String, Codable, CaseIterable, Sendable {
    case srtDocument = "srt_document"
    case video = "video"
    case subtitleVideo = "subtitle_video"

    nonisolated var loggingMode: String {
        switch self {
        case .srtDocument:
            return "srt"
        case .video:
            return "video"
        case .subtitleVideo:
            return "subtitle_video"
        }
    }
}
