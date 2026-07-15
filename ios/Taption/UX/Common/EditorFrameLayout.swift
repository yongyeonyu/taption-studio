import CoreGraphics
import Foundation

nonisolated enum EditorFrameKind: String, CaseIterable, Identifiable, Sendable {
    case touchpad
    case timelineStack
    case subtitleEditor
    case mainPlayback
    case videoPlayer
    case specialButtons
    case zoomWidget
    /// Batch Studio queue table (folder-of-videos processing). Only present in
    /// the layout when batch mode is active.
    case batchQueue

    var id: String { rawValue }

    var accessibilityIdentifier: String {
        "frame.landscape.\(rawValue.snakeCasedFromCamelCase())"
    }
}

nonisolated struct EditorFramePercentRect: Equatable, Sendable {
    let minX: CGFloat
    let maxX: CGFloat
    let minY: CGFloat
    let maxY: CGFloat

    init(minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        self.minX = minX
        self.maxX = maxX
        self.minY = minY
        self.maxY = maxY
    }

    var widthPercent: CGFloat {
        max(0, maxX - minX)
    }

    var heightPercent: CGFloat {
        max(0, maxY - minY)
    }
}

nonisolated struct EditorFrameSlot: Identifiable, Equatable, Sendable {
    let kind: EditorFrameKind
    let percentRect: EditorFramePercentRect
    let frame: CGRect

    var id: EditorFrameKind { kind }
}

nonisolated struct EditorFrameLayout: Equatable, Sendable {
    let containerSize: CGSize
    let frameTopY: CGFloat
    let keyboardTopY: CGFloat
    let slots: [EditorFrameSlot]

    var frameHeight: CGFloat {
        max(1, keyboardTopY - frameTopY)
    }

    var frameWidth: CGFloat {
        max(1, containerSize.width)
    }

    func slot(for kind: EditorFrameKind) -> EditorFrameSlot? {
        slots.first { $0.kind == kind }
    }

    func validatesNoOverlaps(
        epsilon: CGFloat = 0.5,
        allowingOverlapFor allowedKinds: Set<EditorFrameKind> = []
    ) -> Bool {
        for firstIndex in slots.indices {
            for secondIndex in slots.indices where secondIndex > firstIndex {
                if allowedKinds.contains(slots[firstIndex].kind)
                    || allowedKinds.contains(slots[secondIndex].kind) {
                    continue
                }
                let first = slots[firstIndex].frame.insetBy(dx: epsilon, dy: epsilon)
                let second = slots[secondIndex].frame.insetBy(dx: epsilon, dy: epsilon)
                if first.intersects(second) {
                    return false
                }
            }
        }
        return true
    }

    static func make(
        containerSize: CGSize,
        frameTopY: CGFloat,
        keyboardTopY: CGFloat,
        percentRects: [EditorFrameKind: EditorFramePercentRect],
        orderedKinds: [EditorFrameKind]
    ) -> EditorFrameLayout {
        let frameHeight = max(1, keyboardTopY - frameTopY)
        let frameWidth = max(1, containerSize.width)
        let centerX = frameWidth / 2
        let slots = orderedKinds.compactMap { kind -> EditorFrameSlot? in
            guard let percentRect = percentRects[kind] else { return nil }
            let minX = centerX + (percentRect.minX / 100) * frameWidth
            let width = (percentRect.widthPercent / 100) * frameWidth
            let topY = keyboardTopY - (percentRect.maxY / 100) * frameHeight
            let height = (percentRect.heightPercent / 100) * frameHeight
            return EditorFrameSlot(
                kind: kind,
                percentRect: percentRect,
                frame: CGRect(
                    x: minX,
                    y: topY,
                    width: max(1, width),
                    height: max(1, height)
                )
            )
        }
        return EditorFrameLayout(
            containerSize: containerSize,
            frameTopY: frameTopY,
            keyboardTopY: keyboardTopY,
            slots: slots
        )
    }
}

private extension String {
    nonisolated func snakeCasedFromCamelCase() -> String {
        unicodeScalars.reduce(into: "") { result, scalar in
            let character = Character(scalar)
            if CharacterSet.uppercaseLetters.contains(scalar), !result.isEmpty {
                result.append("_")
                result.append(String(character).lowercased())
            } else {
                result.append(String(character).lowercased())
            }
        }
    }
}
