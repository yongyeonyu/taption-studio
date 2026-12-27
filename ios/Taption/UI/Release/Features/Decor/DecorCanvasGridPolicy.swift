import CoreGraphics

/// Preview-only grid. The spacing is measured against the shorter canvas edge
/// so cells remain square on portrait and landscape canvases.
nonisolated enum DecorCanvasGridPolicy {
    enum Spacing: String, CaseIterable, Identifiable {
        case coarse, medium, fine

        var id: Self { self }

        var divisions: Int {
            switch self {
            case .coarse: return 4
            case .medium: return 8
            case .fine: return 16
            }
        }
    }

    struct Settings: Equatable {
        var isVisible = false
        var spacing: Spacing = .medium

        mutating func select(_ choice: Spacing?) {
            if let choice { spacing = choice }
            isVisible = choice != nil
        }

        /// Video adjustment has its own 10-point guide and movement interval.
        func showsGrid(adjustingVideo: Bool) -> Bool { isVisible && !adjustingVideo }
    }

    static let overlayOpacity = 0.30

    /// Anchor the hierarchy to the center, including on partial edge cells.
    static func isMajor(index: Int, count: Int, spacing: Spacing) -> Bool {
        let interval = spacing == .coarse ? 2 : 4
        return (index - count / 2).isMultiple(of: interval)
    }

    private static func step(in size: CGSize, spacing: Spacing) -> CGFloat? {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else { return nil }
        return min(size.width, size.height) / CGFloat(spacing.divisions)
    }

    /// Includes both canvas edges, even when the longer edge is not an
    /// integer multiple of the spacing.
    static func lines(length: CGFloat, size: CGSize, spacing: Spacing) -> [CGFloat] {
        guard length.isFinite, length > 0, let step = step(in: size, spacing: spacing),
              step > 0, length / step < 10_000 else { return [] }
        // Symmetric partial cells keep the center usable on every aspect ratio.
        let radius = Int((length / (2 * step)).rounded(.down))
        var positions = (-radius...radius).map { length / 2 + CGFloat($0) * step }
        if length / 2 - CGFloat(radius) * step > 0.000_001 {
            positions.insert(0, at: 0)
            positions.append(length)
        } else {
            positions[0] = 0
            positions[positions.count - 1] = length
        }
        return positions
    }

    /// Return a normalized item center at the nearest visible intersection.
    /// Invalid geometry leaves the candidate untouched.
    static func snappedCenter(_ center: CGPoint, size: CGSize, spacing: Spacing) -> CGPoint {
        guard center.x.isFinite, center.y.isFinite,
              let step = step(in: size, spacing: spacing), step > 0 else { return center }
        func snap(_ value: CGFloat, length: CGFloat) -> CGFloat {
            let position = min(max(value, 0), 1) * length
            let regular = length / 2 + ((position - length / 2) / step).rounded() * step
            let edge: CGFloat = position < length / 2 ? 0 : length
            let nearest = abs(edge - position) < abs(regular - position) ? edge : regular
            return min(1, max(0, nearest / length))
        }
        return CGPoint(x: snap(center.x, length: size.width), y: snap(center.y, length: size.height))
    }
}
