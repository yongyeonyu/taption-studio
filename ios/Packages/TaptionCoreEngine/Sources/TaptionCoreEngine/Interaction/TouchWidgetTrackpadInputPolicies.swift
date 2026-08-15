import CoreGraphics
import Foundation

/// One measured UIKit sample after the app adapter has stripped UIKit types.
/// Predicted samples are intentionally excluded from this value.
public struct TouchWidgetTrackpadMeasuredTouchSample: Equatable, Sendable {
    public let timestamp: TimeInterval
    public let location: CGPoint

    public init(timestamp: TimeInterval, location: CGPoint) {
        self.timestamp = timestamp
        self.location = location
    }
}

public enum TouchWidgetTrackpadMeasuredTouchPolicy {
    public static func chronological(
        _ samples: [TouchWidgetTrackpadMeasuredTouchSample]
    ) -> [TouchWidgetTrackpadMeasuredTouchSample] {
        samples.enumerated()
            .filter { $0.element.timestamp.isFinite }
            .sorted { lhs, rhs in
                if lhs.element.timestamp == rhs.element.timestamp {
                    return lhs.offset < rhs.offset
                }
                return lhs.element.timestamp < rhs.element.timestamp
            }
            .map(\.element)
    }
}

/// Chooses a presentation-only predicted point. The caller must still commit
/// the final measured location.
public enum TouchWidgetTrackpadPredictedTouchPolicy {
    public static func previewPoint(
        actual: CGPoint,
        coalesced: CGPoint?,
        predicted: CGPoint?
    ) -> CGPoint {
        predicted ?? coalesced ?? actual
    }
}
