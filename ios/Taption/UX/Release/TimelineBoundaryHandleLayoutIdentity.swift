import CoreGraphics
import Foundation

nonisolated enum TimelineBoundaryHandleLayoutIdentity {
    static func key(
        waveformLoadState: WaveformLoadState,
        zoomScale: Double,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        visibleSegmentCount: Int = 0,
        firstVisibleSegmentID: UUID? = nil,
        lastVisibleSegmentID: UUID? = nil
    ) -> String {
        [
            waveformLoadPhaseKey(waveformLoadState),
            "z\(quantized(zoomScale * 1_000))",
            "v\(quantized(Double(viewportWidth)))",
            "c\(quantized(Double(contentWidth)))",
            "n\(max(0, visibleSegmentCount))",
            "f\(firstVisibleSegmentID?.uuidString ?? "none")",
            "l\(lastVisibleSegmentID?.uuidString ?? "none")"
        ].joined(separator: "-")
    }

    static func isCompressedRestoreLayout(
        visibleSegmentCount: Int,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Bool {
        visibleSegmentCount > 80
            && viewportWidth.isFinite
            && contentWidth.isFinite
            && viewportWidth > 1
            && contentWidth <= viewportWidth + 2
    }

    private static func waveformLoadPhaseKey(_ state: WaveformLoadState) -> String {
        switch state {
        case .idle:
            return "idle"
        case .loading(let requestID):
            _ = requestID
            return "loading"
        case .loaded(let requestID, let peakCount, let cacheLevelCount):
            _ = requestID
            _ = peakCount
            _ = cacheLevelCount
            return "loaded"
        case .empty(let requestID):
            _ = requestID
            return "empty"
        case .cancelled(let requestID):
            _ = requestID
            return "cancelled"
        }
    }

    private static func quantized(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int(value.rounded(.toNearestOrAwayFromZero))
    }
}
