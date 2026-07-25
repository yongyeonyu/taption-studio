import CoreGraphics
import Testing
@testable import Taption

/// Owner 538 bug: cancelling any popup by tapping outside it blanked the
/// subtitle editor rows until the next drag. Root cause: the viewport index
/// was keyed on whole `EditorInterfaceSettings` identity, so popup
/// apply/cancel paths (settings revert on outside-tap, VAD apply, defaults
/// load) discarded the exact index for the approximate one, snapping the
/// scroll content height under a deep scroll offset. The policy under test
/// keys invalidation on resolved height inputs only, and preserves the
/// installed rows whenever the row count is intact.
struct SubtitleEditorViewportInvalidationPolicyTests {
    private func metrics(
        wrappingWidth: CGFloat = 300,
        fontSize: CGFloat = 16,
        maxLineCount: Int = 3,
        singleLineRowHeight: CGFloat = 32,
        multiLineRowHeight: CGFloat = 54,
        subtitleLineSpacing: CGFloat = 2
    ) -> SubtitleEditorViewportIndexBuildMetrics {
        SubtitleEditorViewportIndexBuildMetrics(
            wrappingWidth: wrappingWidth,
            fontSize: fontSize,
            maxLineCount: maxLineCount,
            singleLineRowHeight: singleLineRowHeight,
            multiLineRowHeight: multiLineRowHeight,
            subtitleLineSpacing: subtitleLineSpacing
        )
    }

    private func signature(
        revision: Int = 7,
        count: Int = 648,
        displayScale: CGFloat = 2,
        metrics: SubtitleEditorViewportIndexBuildMetrics? = nil
    ) -> SubtitleEditorViewportIndexInvalidationPolicy.Signature {
        SubtitleEditorViewportIndexInvalidationPolicy.Signature(
            subtitlesRevision: revision,
            subtitleCount: count,
            displayScale: displayScale,
            metrics: metrics ?? self.metrics()
        )
    }

    @Test func identicalSignatureKeepsInstalledIndex() {
        let previous = signature()
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: previous,
                next: signature(),
                installedRowCount: 648
            ) == .keepInstalledIndex
        )
    }

    /// The popup-cancel regression: height-irrelevant settings churn must not
    /// invalidate anything. The signature intentionally has no settings field,
    /// so two resolves that only differ in locale/trackpad/VAD/palette
    /// settings produce equal signatures.
    @Test func heightIrrelevantSettingsChangeProducesEqualSignatures() {
        var a = EditorInterfaceSettings()
        var b = EditorInterfaceSettings()
        a.invertsTrackpadDirection = true
        b.invertsTrackpadDirection = false
        b.voiceInputLocaleIdentifier = "en-US"
        b.waveformVADEnabled = !a.waveformVADEnabled
        b.playheadSliceAction = a.playheadSliceAction == .clip ? .subtitle : .clip

        func makeMetrics(_ settings: EditorInterfaceSettings) -> SubtitleEditorViewportIndexBuildMetrics {
            SubtitleEditorViewportIndexBuildMetrics(
                wrappingWidth: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                    forPanelWidth: 420
                ),
                fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
                maxLineCount: 3,
                singleLineRowHeight: EditorTextScaleMetrics.editorSingleLineRowHeight(for: settings),
                multiLineRowHeight: EditorTextScaleMetrics.editorMultiLineRowHeight(for: settings),
                subtitleLineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
            )
        }

        #expect(a != b)
        #expect(makeMetrics(a) == makeMetrics(b))
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(metrics: makeMetrics(a)),
                next: signature(metrics: makeMetrics(b)),
                installedRowCount: 648
            ) == .keepInstalledIndex
        )
    }

    @Test func textScaleChangePreservesRowsWhileRebuilding() {
        var scaled = EditorInterfaceSettings()
        scaled.textSizeStep = EditorInterfaceSettings.defaultTextSizeStep + 2
        let base = EditorInterfaceSettings()
        #expect(
            EditorTextScaleMetrics.editorFontSize(for: base)
                != EditorTextScaleMetrics.editorFontSize(for: scaled)
        )
        let previous = signature(
            metrics: metrics(fontSize: EditorTextScaleMetrics.editorFontSize(for: base))
        )
        let next = signature(
            metrics: metrics(fontSize: EditorTextScaleMetrics.editorFontSize(for: scaled))
        )
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: previous,
                next: next,
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func revisionBumpWithStableCountPreservesRows() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7),
                next: signature(revision: 8),
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func layoutWidthChangePreservesRows() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(metrics: metrics(wrappingWidth: 300)),
                next: signature(metrics: metrics(wrappingWidth: 260)),
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func rowCountChangeRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7, count: 648),
                next: signature(revision: 8, count: 649),
                installedRowCount: 648
            ) == .rebuildFromApproximate
        )
    }

    @Test func firstResolveWithoutInstalledIndexRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: nil,
                next: signature(),
                installedRowCount: 0
            ) == .rebuildFromApproximate
        )
    }

    /// A stale installed index that no longer matches the incoming row count
    /// (e.g. missed install during rapid mutation) must never be preserved:
    /// `subtitles[range]` indexes with the installed bounds.
    @Test func staleInstalledCountRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7, count: 650),
                next: signature(revision: 8, count: 648),
                installedRowCount: 650
            ) == .rebuildFromApproximate
        )
    }
}
