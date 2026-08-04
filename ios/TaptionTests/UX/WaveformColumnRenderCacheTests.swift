import XCTest
@testable import Taption

final class WaveformColumnRenderCacheTests: XCTestCase {
    @MainActor
    func testCacheReusesColumnsForSameRenderSignature() {
        let renderCache = WaveformColumnRenderCache()
        let waveformCache = makeWaveformCache()

        let first = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        let second = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        XCTAssertEqual(first, second)
        XCTAssertEqual(renderCache.rebuildCount, 1)
    }

    @MainActor
    func testCacheRebuildsWhenVisibleWindowChanges() {
        let renderCache = WaveformColumnRenderCache()
        let waveformCache = makeWaveformCache()

        _ = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        _ = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 2,
            visibleEnd: 9,
            maxHeight: 14
        )

        XCTAssertEqual(renderCache.rebuildCount, 2)
    }

    @MainActor
    func testCacheRebuildsWhenPeakContentChangesWithSameDescriptorShape() {
        let renderCache = WaveformColumnRenderCache()
        let progressCache = makeWaveformCache(
            peaks: Array(repeating: 0, count: 1_200),
            sourceID: "same-shape-progress.mov"
        )
        let loadedCache = makeWaveformCache(
            peaks: (0..<1_200).map { Float(($0 % 60) + 1) / 60 },
            sourceID: "same-shape-progress.mov"
        )

        let first = renderCache.columns(
            cache: progressCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        let second = renderCache.columns(
            cache: loadedCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        XCTAssertTrue(first.allSatisfy { $0.peak == 0 })
        XCTAssertTrue(second.contains { $0.peak > 0 })
        XCTAssertEqual(renderCache.rebuildCount, 2)
    }

    @MainActor
    func testRenderSignatureChangesWhenPeakContentChangesWithSameDescriptorShape() {
        let progressCache = makeWaveformCache(
            peaks: Array(repeating: 0, count: 1_200),
            sourceID: "same-shape-progress.mov"
        )
        let loadedCache = makeWaveformCache(
            peaks: (0..<1_200).map { Float(($0 % 60) + 1) / 60 },
            sourceID: "same-shape-progress.mov"
        )

        let first = WaveformColumnRenderSignature(
            cache: progressCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        let second = WaveformColumnRenderSignature(
            cache: loadedCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        XCTAssertNotEqual(first, second)
        XCTAssertEqual(Set([first, second]).count, 2)
    }

    @MainActor
    func testPrecomputedSignaturePathReusesColumnsWithoutSecondSignatureRebuild() {
        let renderCache = WaveformColumnRenderCache()
        let waveformCache = makeWaveformCache()
        let signature = WaveformColumnRenderSignature(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        let first = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14,
            signature: signature
        )
        let second = renderCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14,
            signature: signature
        )

        XCTAssertEqual(first, second)
        XCTAssertEqual(renderCache.rebuildCount, 1)
    }

    @MainActor
    func testPrecomputedSignatureMatchesLegacyColumnPath() {
        let waveformCache = makeWaveformCache()
        let legacyCache = WaveformColumnRenderCache()
        let precomputedCache = WaveformColumnRenderCache()
        let signature = WaveformColumnRenderSignature(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )

        let legacy = legacyCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14
        )
        let precomputed = precomputedCache.columns(
            cache: waveformCache,
            width: 320,
            visibleStart: 1,
            visibleEnd: 8,
            maxHeight: 14,
            signature: signature
        )

        XCTAssertEqual(precomputed, legacy)
        XCTAssertEqual(precomputedCache.rebuildCount, legacyCache.rebuildCount)
    }

    func testWaveformPanelRenderIdentityChangesWhenPeakContentChangesWithSameDescriptorShape() {
        let progressCache = makeWaveformCache(
            peaks: Array(repeating: 0, count: 1_200),
            sourceID: "same-shape-panel.mov"
        )
        let loadedCache = makeWaveformCache(
            peaks: (0..<1_200).map { Float(($0 % 60) + 1) / 60 },
            sourceID: "same-shape-panel.mov"
        )
        let requestID = UUID()
        let loadState = WaveformLoadState.loaded(
            requestID: requestID,
            peakCount: 1_200,
            cacheLevelCount: progressCache.levels.count
        )

        let first = WaveformPanelRenderIdentity(
            cache: progressCache,
            loadState: loadState,
            timelineTotalFrames: 1_800,
            timelineDuration: 60,
            paletteIdentity: EditorAccentTheme.blue.rawValue,
            usesWhiteMode: false
        )
        let second = WaveformPanelRenderIdentity(
            cache: loadedCache,
            loadState: loadState,
            timelineTotalFrames: 1_800,
            timelineDuration: 60,
            paletteIdentity: EditorAccentTheme.blue.rawValue,
            usesWhiteMode: false
        )

        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(first.contentFingerprint, second.contentFingerprint)
    }

    /// Owner defect 7 (build 34, portrait): changing the theme left the
    /// timeline ruler painted in the OLD palette until the user dragged. The
    /// ruler lives inside the retained `waveform_panel` page, whose only
    /// content-side invalidation input is this identity; a palette-blind
    /// identity cannot re-materialize that page on its own.
    @MainActor
    func testWaveformPanelRenderIdentityChangesWhenOnlyTheAccentThemeChanges() {
        let cache = makeWaveformCache(
            peaks: (0..<600).map { Float($0 % 40) / 40 },
            sourceID: "palette-identity.mov"
        )
        let loadState = WaveformLoadState.loaded(
            requestID: UUID(),
            peakCount: 600,
            cacheLevelCount: cache.levels.count
        )

        func identity(for theme: EditorAccentTheme) -> WaveformPanelRenderIdentity {
            WaveformPanelRenderIdentity(
                cache: cache,
                loadState: loadState,
                timelineTotalFrames: 1_800,
                timelineDuration: 60,
                paletteIdentity: theme.rawValue,
                usesWhiteMode: theme.prefersLightAppearance
            )
        }

        // Every shipped theme has to produce its own page identity, otherwise
        // switching between two of them leaves the retained ruler untouched.
        let identities = EditorAccentTheme.allCases.map(identity(for:))
        XCTAssertEqual(Set(identities).count, EditorAccentTheme.allCases.count)
        // Same media, same frames, same load state — only the palette moved.
        XCTAssertNotEqual(identity(for: .blue), identity(for: .arcticBlue))
        XCTAssertEqual(
            identity(for: .blue).contentFingerprint,
            identity(for: .arcticBlue).contentFingerprint
        )
    }

    private func makeWaveformCache(
        peaks: [Float] = (0..<1_200).map { Float(($0 % 60) + 1) / 60 },
        sourceID: String = "column-cache.mov"
    ) -> WaveformLowResolutionCache {
        WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 40,
            fps: 30,
            sourceID: sourceID,
            maxLevels: 6
        )
    }
}
