import CoreGraphics
import Foundation

/// Pure drop-slot math for the Phase 5 I4 clip drag-and-drop reorder. Given the
/// dragged finger's timeline frame, it returns the same-track slot the clip
/// should land in, measured against the OTHER clips' midpoints (the dragged clip
/// is excluded). The result is the post-removal insertion index consumed by
/// `NLEMulticlipTimelinePlanner.reorderingClip(toIndex:)`, so dropping a clip
/// past a neighbour's midpoint advances it one slot.
nonisolated enum NLEClipReorderDropPolicy {
    nonisolated struct Block: Equatable, Sendable {
        let id: String
        let startFrame: Int
        let endFrame: Int

        init(id: String, startFrame: Int, endFrame: Int) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = endFrame
        }
    }

    static func dropIndex(
        fingerFrame: Int,
        orderedBlocks: [Block],
        draggingClipID: String
    ) -> Int {
        let others = orderedBlocks
            .filter { $0.id != draggingClipID }
            .sorted { $0.startFrame < $1.startFrame }
        var index = 0
        for block in others {
            let midpoint = (block.startFrame + block.endFrame) / 2
            if fingerFrame > midpoint {
                index += 1
            } else {
                break
            }
        }
        return index
    }

    /// The current same-track index of the dragged clip, used to suppress a
    /// no-op commit when the finger never crosses a neighbour.
    static func currentIndex(
        orderedBlocks: [Block],
        draggingClipID: String
    ) -> Int? {
        orderedBlocks
            .sorted { $0.startFrame < $1.startFrame }
            .firstIndex { $0.id == draggingClipID }
    }
}
