import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
struct ContentViewModelTests {
    init() {
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }

    @Test func previewModeUsesPreviewDefaults() {
        let model = ContentViewModel(previewMode: true)

        #expect(model.statusMessage == AppUIStrings.previewStatusMessage)
        #expect(model.displayedSubtitles == SubtitleSegment.examples)
        #expect(model.canvasVideoState == .preview)
        #expect(model.isVideoLoaded == false)
        #expect(model.waveformCache.isEmpty == false)
        #expect(model.waveformCache.descriptor.sourceID == VideoPresentationState.preview.sourceName)
    }

    @Test func emptyLaunchStateDoesNotSynthesizeInitialGapRow() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.subtitles.isEmpty)
        #expect(model.videoState.totalFrames == 0)
        #expect(model.editorSubtitles.isEmpty)
    }

    @Test func defaultModeStartsEmpty() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.statusMessage == AppUIStrings.defaultStatusMessage)
        #expect(model.displayedSubtitles.isEmpty)
        #expect(model.canvasVideoState == .empty)
        #expect(model.isVideoLoaded == false)
        #expect(model.isHomeScreen == true)
        #expect(model.waveformCache.isEmpty == true)
        #expect(model.waveformLoadState == .idle)
        #expect(model.monetizationState == .free)
        #expect(model.purchaseStateLabel == AppUIStrings.purchaseStateFreeTitle)
        #expect(model.srtExportAdDecision.format == .shortInterstitial)
    }

    @Test func burnedSubtitleVideoExportSourcePrefersRuntimeOverride() {
        let model = ContentViewModel(previewMode: false)
        let originalURL = URL(fileURLWithPath: "/tmp/original.mp4")
        let preparedExportURL = URL(fileURLWithPath: "/tmp/original-prepared-export.mov")

        model.selectedVideoURL = originalURL
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(preparedExportURL),
            waveformSourceID: "original.mp4",
            waveformCacheKey: "runtime-override:original-prepared-export.mov"
        )

        #expect(model.subtitleVideoExportSourceDisplayName == "original.mp4")
        #expect(model.burnedSubtitleVideoExportSource == .fileURL(preparedExportURL))
    }
}
