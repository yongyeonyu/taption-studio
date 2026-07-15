import CoreGraphics

/// Visual tuning for the Phase 5 I5 subtitle-segment drag-and-drop move. Owner
/// 2026-07-15: while a caption is dragged it dims to a ghost that tracks the
/// finger, and the yellow insertion cursor keeps marking the drop slot. The
/// drop index reuses the existing move-insertion-index policy — this only
/// governs the dragged block's appearance.
nonisolated enum SubtitleSegmentMoveGhostStyle {
    /// Owner-confirmed 0.6 opacity for the dragged caption ghost.
    static let draggedOpacity: CGFloat = 0.6
}
