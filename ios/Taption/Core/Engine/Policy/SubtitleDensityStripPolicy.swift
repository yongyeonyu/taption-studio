import Foundation

/// Owner A1: below the ultra-low-zoom threshold (where individual subtitle
/// boxes stop materializing), the timeline shows an FCP-style density strip —
/// thin shaded bars over the frame regions that contain subtitles. This policy
/// merges the real subtitle frame ranges into those bar runs: adjacent ranges
/// whose gap is within `mergeGapFrames` (a few device pixels) collapse into one
/// bar so the strip reads as a handful of density regions, not a thousand
/// hairlines.
nonisolated enum SubtitleDensityStripPolicy {
    nonisolated static func mergedFrameRanges(
        subtitles: [SubtitleSegment],
        fps: Double,
        mergeGapFrames: Int
    ) -> [ClosedRange<Int>] {
        mergedFrameRanges(
            frameRanges: subtitles
                .filter { !$0.isGap }
                .map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) },
            mergeGapFrames: mergeGapFrames
        )
    }

    /// Same merge, expressed directly on frame ranges. Retained timeline
    /// surfaces already hold exact `Int` frame pairs and must not rebuild
    /// `SubtitleSegment` values (with their text) just to shade a strip.
    nonisolated static func mergedFrameRanges(
        frameRanges: [ClosedRange<Int>],
        mergeGapFrames: Int
    ) -> [ClosedRange<Int>] {
        let ranges = frameRanges.sorted { $0.lowerBound < $1.lowerBound }
        guard let first = ranges.first else { return [] }

        let gap = max(0, mergeGapFrames)
        var merged: [ClosedRange<Int>] = []
        var lower = first.lowerBound
        var upper = first.upperBound
        for range in ranges.dropFirst() {
            if range.lowerBound - upper <= gap {
                upper = max(upper, range.upperBound)
            } else {
                merged.append(lower...upper)
                lower = range.lowerBound
                upper = range.upperBound
            }
        }
        merged.append(lower...upper)
        return merged
    }

    /// Frames spanning roughly `pixelSpan` device points at the current content
    /// width — used as the merge gap so bars coalesce by visual proximity.
    nonisolated static func mergeGapFrames(
        contentWidth: CGFloat,
        totalFrames: Int,
        pixelSpan: CGFloat
    ) -> Int {
        guard contentWidth > 0, totalFrames > 0 else { return 0 }
        let pixelsPerFrame = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).pointsPerFrame
        guard pixelsPerFrame > 0 else { return 0 }
        return Int((pixelSpan / pixelsPerFrame).rounded(.up))
    }

    // MARK: - Density bands (owner directive 2026-07-29)

    /// One shaded run of the density strip.
    ///
    /// IMPORTANT!! `startFrame` is inclusive and `endFrame` is exclusive, and
    /// both are exact project frames. A band edge is therefore always a frame
    /// boundary — the strip never invents a sub-frame position, so the switch
    /// from individual blocks to the strip cannot move any timing.
    nonisolated struct DensityBand: Equatable, Sendable {
        let startFrame: Int
        let endFrame: Int
        /// Frames inside this band covered by at least one non-gap subtitle.
        let coveredFrames: Int

        var frameSpan: Int { max(0, endFrame - startFrame) }

        /// 0...1. Higher means denser subtitles, i.e. a darker band.
        var coverage: Double {
            let span = frameSpan
            guard span > 0 else { return 0 }
            return min(1, max(0, Double(coveredFrames) / Double(span)))
        }
    }

    /// Everything the strip texture is a function of. Zoom (content width), pan
    /// (content offset) and the project frame are deliberately absent: they move
    /// the strip, they never redraw it. A transient generation participates only
    /// while clip reorder supplies different frame occupancy without changing
    /// the canonical document version. This is the same rebuild-vs-placement
    /// split `SegmentTimelineStaticSurfaceRebuildPolicy` applies to the subtitle
    /// track, expressed as a key the ledger can count.
    nonisolated struct TextureKey: Hashable, Sendable {
        let documentVersion: UInt64
        /// Zero for canonical document pixels; otherwise the applied transient
        /// presentation generation whose frame runs produced this texture.
        let presentationGeneration: UInt64
        let bandFrameSpan: Int
        let totalFrames: Int
        let shadeCount: Int
        let colorIdentity: String

        init(
            documentVersion: UInt64,
            presentationGeneration: UInt64 = 0,
            bandFrameSpan: Int,
            totalFrames: Int,
            shadeCount: Int = SubtitleDensityStripPolicy.densityShadeCount,
            colorIdentity: String
        ) {
            self.documentVersion = documentVersion
            self.presentationGeneration = presentationGeneration
            self.bandFrameSpan = bandFrameSpan
            self.totalFrames = totalFrames
            self.shadeCount = shadeCount
            self.colorIdentity = colorIdentity
        }
    }

    /// Number of distinct shades the strip uses. Presentation choice, not a
    /// performance threshold: it bounds the strip to this many retained fill
    /// layers while still reading as a ramp rather than a single flat bar.
    nonisolated static let densityShadeCount = 4

    /// Shade bucket for a band, `0..<shadeCount` (darkest last).
    nonisolated static func shadeIndex(
        coverage: Double,
        shadeCount: Int = densityShadeCount
    ) -> Int {
        let buckets = max(1, shadeCount)
        guard coverage.isFinite, coverage > 0 else { return 0 }
        let scaled = Int((min(1, coverage) * Double(buckets)).rounded(.up)) - 1
        return min(buckets - 1, max(0, scaled))
    }

    /// Band resolution, in project frames.
    ///
    /// The strip resolves exactly as finely as the individual-block path could
    /// still afford: `bandPointWidth` is the mean on-screen block pitch at the
    /// activation threshold (`viewportWidth / maxVisibleNodeCount`). Aggregating
    /// below that pitch cannot lose information the user could have acted on,
    /// because at that density the individual path was already over budget.
    nonisolated static func bandFrameSpan(
        contentWidth: CGFloat,
        totalFrames: Int,
        bandPointWidth: CGFloat
    ) -> Int {
        guard contentWidth > 0,
              totalFrames > 0,
              bandPointWidth.isFinite,
              bandPointWidth > 0 else {
            return max(1, totalFrames)
        }
        let pointsPerFrame = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).pointsPerFrame
        guard pointsPerFrame > 0 else { return max(1, totalFrames) }
        let span = Int((bandPointWidth / pointsPerFrame).rounded(.up))
        return min(max(1, span), max(1, totalFrames))
    }

    /// Frame-quantized density bands over `0..<totalFrames`.
    ///
    /// `ranges` must be the merged, sorted, non-overlapping closed frame ranges
    /// produced by `mergedFrameRanges(subtitles:fps:mergeGapFrames:)`. The scan
    /// is a single linear merge of two sorted sequences, so building the whole
    /// strip is O(bands + ranges) — never O(bands × subtitles).
    ///
    /// Bands with zero coverage are omitted: an empty stretch of timeline draws
    /// nothing, exactly as an empty stretch of blocks did.
    nonisolated static func densityBands(
        mergedRanges ranges: [ClosedRange<Int>],
        totalFrames: Int,
        bandFrameSpan span: Int
    ) -> [DensityBand] {
        guard totalFrames > 0, span > 0, !ranges.isEmpty else { return [] }
        var bands: [DensityBand] = []
        bands.reserveCapacity(min(ranges.count * 2, (totalFrames / span) + 1))

        var rangeIndex = 0
        var bandStart = 0
        while bandStart < totalFrames {
            let bandEnd = min(totalFrames, bandStart + span)
            // Skip ranges that end before this band starts.
            while rangeIndex < ranges.count,
                  ranges[rangeIndex].upperBound + 1 <= bandStart {
                rangeIndex += 1
            }
            var covered = 0
            var scanIndex = rangeIndex
            while scanIndex < ranges.count,
                  ranges[scanIndex].lowerBound < bandEnd {
                let lower = max(bandStart, ranges[scanIndex].lowerBound)
                // Closed project range [a, b] covers frames a ..< b + 1.
                let upper = min(bandEnd, ranges[scanIndex].upperBound + 1)
                if upper > lower { covered += upper - lower }
                scanIndex += 1
            }
            if covered > 0 {
                bands.append(
                    DensityBand(
                        startFrame: bandStart,
                        endFrame: bandEnd,
                        coveredFrames: covered
                    )
                )
            }
            bandStart = bandEnd
        }
        return bands
    }
}
