import Foundation

/// Owner (2026-07-29): "무음세그먼트도 편집/일반 모드에서 자막에디터 하이라이트 되게
/// 해줘" + "[자막][무음][자막] 인 경우 무음세그먼트에서 \"I\" 아이콘을 누르면 양쪽 자막이
/// 현재 플레이해드에 맞춰지게 수정".
///
/// SINGLE SOURCE OF TRUTH for "the playhead is inside a silence segment".
///
/// IMPORTANT!! Two different notions of "gap" used to coexist and they did not
/// agree:
///
/// * The subtitle editor / timeline strip highlight reads PROJECTED rows
///   (`SubtitleTimelineRows.projectedRows`), where silence is a materialized
///   `isGap` row with a half-open frame range.
/// * The `I` transport alignment read the RAW document (`ContentViewModel
///   .subtitles`), where ordinary silence between two captions is not a row at
///   all — only silence that a split/delete persisted is. So `I` bridged the
///   gap for a handful of documents and single-edged every other one.
///
/// A user who sees a silence row highlighted and presses `I` must retime THAT
/// silence. Both features therefore resolve here, from the projected rows and
/// the gap-inclusive frame projection the highlight itself uses.
nonisolated enum SilenceGapPlayheadPolicy {
    nonisolated struct Resolution: Equatable, Sendable {
        /// The projected silence row the editor highlights at this frame.
        let gapSegmentID: UUID
        /// Half-open `[gapStartFrame, gapEndFrame)` — the same projection the
        /// highlight uses, so the boundary frames belong to the same rows in
        /// both features.
        let gapStartFrame: Int
        let gapEndFrame: Int
        /// Nearest real (non-gap) caption before / after the silence. `nil` at
        /// the head or tail of the document.
        let precedingSubtitleID: UUID?
        let followingSubtitleID: UUID?

        /// `[자막][무음][자막]` — the paired-alignment case. A leading
        /// one-sided silence has its own ripple alignment; a trailing silence
        /// keeps the nearest-edge behaviour.
        var bridgesTwoSubtitles: Bool {
            precedingSubtitleID != nil && followingSubtitleID != nil
        }
    }

    /// `activeProjection` must come from the gap-inclusive frame index
    /// (`TimelineCache.timelineSubtitleFrameIndex`) built over `projectedRows`,
    /// which is exactly what publishes the editor highlight.
    static func resolve(
        projectedRows: [SubtitleSegment],
        activeProjection: FrameClockSegmentProjection?
    ) -> Resolution? {
        guard let projection = activeProjection,
              projection.segment.isGap,
              projectedRows.indices.contains(projection.sourceOrder),
              projectedRows[projection.sourceOrder].id == projection.id else {
            return nil
        }

        var precedingSubtitleID: UUID?
        var offset = projection.sourceOrder - 1
        while offset >= 0 {
            if !projectedRows[offset].isGap {
                precedingSubtitleID = projectedRows[offset].id
                break
            }
            offset -= 1
        }

        var followingSubtitleID: UUID?
        offset = projection.sourceOrder + 1
        while offset < projectedRows.count {
            if !projectedRows[offset].isGap {
                followingSubtitleID = projectedRows[offset].id
                break
            }
            offset += 1
        }

        return Resolution(
            gapSegmentID: projection.id,
            gapStartFrame: projection.lowerBound,
            gapEndFrame: projection.upperBound,
            precedingSubtitleID: precedingSubtitleID,
            followingSubtitleID: followingSubtitleID
        )
    }

    /// The paired `I` alignment can never produce a zero-length caption: inside
    /// a half-open silence the playhead is at or after the left caption's end
    /// and strictly before the right caption's start, so both edges only ever
    /// GROW. This states the invariant the callers rely on instead of adding a
    /// clamp that would silently move the playhead off the frame grid.
    static func alignmentGrowsBothCaptions(
        leftEndFrame: Int,
        rightStartFrame: Int,
        playheadFrame: Int
    ) -> Bool {
        playheadFrame >= leftEndFrame && playheadFrame < rightStartFrame
    }

    /// Returns the leading silence's ripple delta when `I` is pressed inside
    /// that row. The leading outer edge remains at frame zero and every
    /// following cue moves by this same delta, preserving each duration.
    static func leadingGapRippleDelta(
        gapStartFrame: Int,
        gapEndFrame: Int,
        playheadFrame: Int
    ) -> Int? {
        guard gapStartFrame == 0,
              playheadFrame >= gapStartFrame,
              playheadFrame < gapEndFrame else {
            return nil
        }
        let delta = playheadFrame - gapEndFrame
        return delta < 0 ? delta : nil
    }
}
