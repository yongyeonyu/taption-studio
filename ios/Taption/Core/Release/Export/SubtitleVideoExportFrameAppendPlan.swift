import Foundation

/// Pure, device-free specification of the subtitle-only exporter's
/// variable-frame-rate (VFR) append decision.
///
/// `SubtitleVideoExportRenderer.renderSync` appends a pixel buffer only when the
/// visible content changes (a cue/gap boundary) and then re-appends the final
/// content once so the track spans the full source duration. This models exactly
/// that decision so its correctness (append points, frame-count reduction, full
/// duration coverage, monotonic ordering) can be unit-tested without an
/// `AVAssetWriter` or a device. The renderer keeps the decision inline for the
/// hot loop; this type is the test-locked reference for that behavior.
nonisolated enum SubtitleVideoExportFrameAppendPlan {
    /// A rendered cue occupying the half-open frame range
    /// `[startFrame, endFrameExclusive)`. Real cues carry a non-empty
    /// `renderSignature`; "" is reserved for no-subtitle (gap) frames.
    nonisolated struct CueSpan: Equatable, Sendable {
        let startFrame: Int
        let endFrameExclusive: Int
        let renderSignature: String

        nonisolated init(startFrame: Int, endFrameExclusive: Int, renderSignature: String) {
            self.startFrame = startFrame
            self.endFrameExclusive = endFrameExclusive
            self.renderSignature = renderSignature
        }

        nonisolated func contains(frame: Int) -> Bool {
            frame >= startFrame && frame < endFrameExclusive
        }
    }

    /// A frame at which a pixel buffer is appended, plus the content signature
    /// active at that frame ("" == no subtitle / blank).
    nonisolated struct AppendPoint: Equatable, Sendable {
        let frame: Int
        let signature: String

        nonisolated init(frame: Int, signature: String) {
            self.frame = frame
            self.signature = signature
        }
    }

    nonisolated struct Plan: Equatable, Sendable {
        /// Frames at which content is appended, in ascending order.
        let appendPoints: [AppendPoint]
        /// If non-nil, the final content is re-appended at this frame after the
        /// scan loop so the track spans the full source duration instead of
        /// ending at the last content change.
        let finalLockFrame: Int?

        /// Total buffer appends the renderer performs (content-change appends plus
        /// the optional final duration-lock append).
        nonisolated var totalAppends: Int {
            appendPoints.count + (finalLockFrame == nil ? 0 : 1)
        }
    }

    /// The content signature active at `frame`, mirroring the renderer: the cue
    /// containing the frame, or "" when the frame falls in a gap. Assumes cues are
    /// sorted by `startFrame` and non-overlapping (guaranteed upstream by
    /// `makeCues`).
    nonisolated static func signature(atFrame frame: Int, cues: [CueSpan]) -> String {
        for cue in cues where cue.contains(frame: frame) {
            return cue.renderSignature
        }
        return ""
    }

    /// Builds the append plan for `totalFrames` frames over `cues`.
    nonisolated static func plan(totalFrames: Int, cues: [CueSpan]) -> Plan {
        guard totalFrames > 0 else {
            return Plan(appendPoints: [], finalLockFrame: nil)
        }
        let sortedCues = cues.sorted { $0.startFrame < $1.startFrame }
        var appendPoints: [AppendPoint] = []
        var lastSignature: String?
        var lastAppendedFrame = -1
        for frame in 0..<totalFrames {
            let currentSignature = signature(atFrame: frame, cues: sortedCues)
            if lastSignature == nil || lastSignature != currentSignature {
                appendPoints.append(AppendPoint(frame: frame, signature: currentSignature))
                lastSignature = currentSignature
                lastAppendedFrame = frame
            }
        }
        let finalLockFrame = lastAppendedFrame == totalFrames - 1 ? nil : totalFrames - 1
        return Plan(appendPoints: appendPoints, finalLockFrame: finalLockFrame)
    }
}
