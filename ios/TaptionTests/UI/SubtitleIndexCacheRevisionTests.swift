import CoreGraphics
import Testing
@testable import Taption

/// `subtitleIndexByIDCache` used to key on `timelineSourceFingerprint`, an O(N)
/// hash computed before the cache lookup — so every `subtitle(for:)` /
/// `subtitleIndex(for:)` in the app paid a full-document hash even on a hit. It
/// now keys on `subtitleSourceRevision` like every sibling cache.
///
/// These tests pin the correctness contract that makes that safe: the revision
/// advances on every `subtitles` mutation, the text-only path re-stamps the warm
/// map, and a structural edit rebuilds it. A stale map here would resolve ids to
/// the wrong rows, so this is the guard rail for the O(N) -> O(1) change.
@Suite(.serialized)
@MainActor
struct SubtitleIndexCacheRevisionTests {
    private func makeModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 20,
            currentFrame: 0,
            totalFrames: 600,
            fps: 30,
            resolution: .zero,
            sourceName: "index-cache.mp4"
        )
        model.silentVideoState = model.videoState
        return model
    }

    private func makeSegments(_ count: Int) -> [SubtitleSegment] {
        (1...count).map {
            SubtitleSegment(
                index: $0,
                start: Double($0),
                end: Double($0) + 0.5,
                text: "line \($0)"
            )
        }
    }

    @Test func cacheIsKeyedOnRevisionAndResolvesEveryOffset() {
        let model = makeModel()
        let segments = makeSegments(10)
        model.subtitles = segments

        let cache = model.resolvedSubtitleIndexByIDCache()
        for (offset, segment) in segments.enumerated() {
            #expect(cache.indexByID[segment.id] == offset)
            #expect(model.subtitleIndex(for: segment.id) == offset)
        }
        // The primed cache is stamped with the current revision, not a content hash.
        #expect(model.subtitleIndexByIDCache?.signature == model.subtitleSourceRevision)
    }

    @Test func textOnlyEditKeepsTheMapWarmAndCorrect() {
        let model = makeModel()
        let segments = makeSegments(10)
        model.subtitles = segments
        let target = segments[6]
        #expect(model.resolvedSubtitleIndexByIDCache().indexByID[target.id] == 6)
        let previousRevision = model.subtitleSourceRevision

        model.updateSubtitleText(for: target.id, to: "즉시 반영")

        // A text edit advances the revision; the restored map must be re-stamped so
        // it stays a hit, and must still resolve every id to its correct offset.
        #expect(model.subtitleSourceRevision == previousRevision + 1)
        #expect(model.subtitleIndexByIDCache?.signature == model.subtitleSourceRevision)
        #expect(model.subtitle(for: target.id)?.text == "즉시 반영")
        for (offset, segment) in model.subtitles.enumerated() {
            #expect(model.subtitleIndex(for: segment.id) == offset)
        }
    }

    @Test func structuralEditRebuildsTheMap() {
        let model = makeModel()
        let segments = makeSegments(10)
        model.subtitles = segments
        // Prime the cache before the structural change.
        #expect(model.resolvedSubtitleIndexByIDCache().indexByID[segments[3].id] == 3)
        let previousRevision = model.subtitleSourceRevision

        model.deleteSubtitleRow(for: segments[3].id)

        #expect(model.subtitleSourceRevision > previousRevision)
        #expect(model.subtitleIndexByIDCache == nil)
        // Every surviving row still resolves to its true offset after the rebuild.
        for (offset, segment) in model.subtitles.enumerated() {
            #expect(model.subtitleIndex(for: segment.id) == offset)
        }
        _ = model.resolvedSubtitleIndexByIDCache()
        #expect(model.subtitleIndexByIDCache?.signature == model.subtitleSourceRevision)
    }

    @Test func reorderingRowsInvalidatesStaleOffsets() {
        let model = makeModel()
        let segments = makeSegments(4)
        model.subtitles = segments
        #expect(model.resolvedSubtitleIndexByIDCache().indexByID[segments[0].id] == 0)

        // Reversing is a pure reorder: no id/count change, but every offset moves.
        model.subtitles = segments.reversed()

        #expect(model.subtitleIndexByIDCache == nil)
        #expect(model.subtitleIndex(for: segments[0].id) == 3)
        #expect(model.subtitleIndex(for: segments[3].id) == 0)
        _ = model.resolvedSubtitleIndexByIDCache()
        #expect(model.subtitleIndexByIDCache?.signature == model.subtitleSourceRevision)
    }
}
