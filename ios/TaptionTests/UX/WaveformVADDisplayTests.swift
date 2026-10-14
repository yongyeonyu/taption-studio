import Combine
import SwiftUI
import UIKit
import XCTest
@testable import Taption

@MainActor
final class WaveformVADDisplayTests: XCTestCase {
    func testVADVisibilityAndEveryBoundaryInvalidateOnlyVisibleContent() {
        let fixture = Fixture()
        func identity(_ ranges: [WaveformSpeechRange], visible: Bool = true) -> WaveformPanelRenderIdentity {
            WaveformPanelRenderIdentity(
                cache: fixture.store.state.cache, loadState: fixture.store.state.loadState,
                timelineTotalFrames: 120, timelineDuration: 4,
                paletteIdentity: "blue", usesWhiteMode: false,
                speechRanges: visible ? ranges : []
            )
        }
        let ranges = [.init(start: 0.2, end: 0.4), WaveformSpeechRange(start: 0.8, end: 1.2),
                      .init(start: 2.0, end: 2.4)]
        let shifted = [.init(start: 0.2, end: 0.4), WaveformSpeechRange(start: 0.9, end: 1.1),
                       .init(start: 2.0, end: 2.4)]
        let off = identity(ranges, visible: false)
        let on = identity(ranges)
        let changed = identity(shifted)
        XCTAssertNotEqual(off, on)
        XCTAssertNotEqual(on, changed, "Do not sample only the count or first/last ranges")
        XCTAssertEqual(off, identity(shifted, visible: false))
        XCTAssertEqual(on, identity(ranges))
        XCTAssertEqual(off.contentFingerprint, on.contentFingerprint)
        XCTAssertEqual(on.contentFingerprint, changed.contentFingerprint)

        func page(_ identity: WaveformPanelRenderIdentity, frame: Int = 0)
            -> TimelineLiveSurfaceMaterializationIdentity {
            .init(materializationFrame: frame, committedFrame: frame, totalFrames: 120,
                  ownerIdentity: nil, contentInvalidationID: AnyHashable(identity),
                  activeSubtitleText: "", documentVersion: 1)
        }
        for (before, after) in [(off, on), (on, off), (on, changed)] {
            XCTAssertTrue(TimelineLiveSurfacePresentationPolicy.shouldRefreshMaterializedContent(
                isLiveTranslationActive: true, currentIdentity: page(after), materializedIdentity: page(before)))
        }
        // Discriminating negative control: navigation with unchanged VAD must
        // remain a transform, never a waveform re-materialization.
        XCTAssertFalse(TimelineLiveSurfacePresentationPolicy.shouldRefreshMaterializedContent(
            isLiveTranslationActive: true, currentIdentity: page(on, frame: 45), materializedIdentity: page(on)))
    }

    /// Exercise the shipping retained Canvas, including the panel's actual
    /// invalidation wiring. Keep the interaction gate active just as a settings
    /// touch does; moving the playhead would otherwise conceal the stale page.
    func testDisplayToggleAndLateResultsUpdateRetainedWaveformWithoutNavigation() async throws {
        XCTAssertFalse(TimelineWaveformGPUScenePolicy.isEnabled)
        XCTAssertTrue(TimelineRenderSpinePolicy.isEnabled)
        XCTAssertTrue(TimelineRetainedContentPresentationPolicy.isProven)
        let model = Fixture()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 180))
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            window.windowScene = scene
        }
        let host = UIHostingController(rootView: Panel(model: model))
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 180)
        let gate = BackgroundAnalysisInteractionGate.shared
        gate.setActive(true, for: .scrub, source: "VAD014V463-test")
        defer {
            gate.setActive(false, for: .scrub, source: "VAD014V463-test")
            window.isHidden = true
            window.rootViewController = nil
        }

        let hidden = await capture(host, name: "vad-off")
        model.settings = model.settings.updatingShowsVADRegions(true)
        let shown = await capture(host, name: "vad-on")
        XCTAssertGreaterThan(redPixels(shown), redPixels(hidden) + 500,
                             "Turning VAD on must repaint the already-mounted waveform")
        model.settings = model.settings.updatingShowsVADRegions(false)
        let hiddenAgain = await capture(host, name: "vad-off-again")
        XCTAssertLessThan(redPixels(hiddenAgain), redPixels(shown) / 4)
        XCTAssertEqual(model.ranges, Fixture.originalRanges)

        model.ranges = []
        model.settings = model.settings.updatingShowsVADRegions(true)
        let awaiting = await capture(host, name: "vad-awaiting")
        model.ranges = Fixture.originalRanges
        let arrived = await capture(host, name: "vad-arrived")
        XCTAssertGreaterThan(redPixels(arrived), redPixels(awaiting) + 500,
                             "An asynchronous VAD result must invalidate the retained page")
        model.ranges = [.init(start: 2.4, end: 3.2)]
        let moved = await capture(host, name: "vad-moved")
        XCTAssertGreaterThan(redPixels(arrived, leftHalf: true), redPixels(moved, leftHalf: true) + 500,
                             "Equal range counts with different boundaries must repaint")
        XCTAssertGreaterThan(redPixels(moved, leftHalf: false), redPixels(arrived, leftHalf: false) + 500)
        XCTAssertEqual(model.viewport.contentOffsetX, 0)
        XCTAssertEqual(model.store.publishLedger.publishCount, 0)
    }

    private func capture<V: View>(_ host: UIHostingController<V>, name: String) async -> UIImage {
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        // Allow SwiftUI reconciliation and Canvas rendering; no navigation or
        // media/cache revision changes are allowed to trigger a refresh.
        try? await Task.sleep(for: .milliseconds(350))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return image
    }

    private func redPixels(_ image: UIImage, leftHalf: Bool? = nil) -> Int {
        guard let cg = image.cgImage else { return 0 }
        let width = cg.width, height = cg.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        var count = 0
        for y in 0..<height {
            for x in 0..<width {
                if let leftHalf, (x < width / 2) != leftHalf { continue }
                let i = (y * width + x) * 4
                if Int(bytes[i]) > Int(bytes[i + 1]) + 15,
                   Int(bytes[i]) > Int(bytes[i + 2]) + 10 { count += 1 }
            }
        }
        return count
    }

    @MainActor
    private final class Fixture: ObservableObject {
        static let originalRanges = [WaveformSpeechRange(start: 0.6, end: 1.4)]
        @Published var settings = EditorInterfaceSettings()
        @Published var ranges = originalRanges
        @Published var zoom = TimelineZoomState()
        @Published var viewport = TimelineViewportState()
        let store: WaveformPresentationStore
        let trim = NLEClipTrimLivePreviewStore()
        let time = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()

        init() {
            let peaks = (0..<400).map { Float(($0 % 20) + 1) / 25 }
            let cache = WaveformLowResolutionCache.build(peaks: peaks, duration: 4, fps: 30,
                                                        sourceID: "VAD014V463", maxLevels: 4)
            store = WaveformPresentationStore(state: .init(peaks: peaks, cache: cache,
                loadState: .loaded(requestID: UUID(), peakCount: peaks.count, cacheLevelCount: cache.levels.count)))
            settings = settings.updatingShowsVADRegions(false)
        }
    }

    private struct Panel: View {
        @ObservedObject var model: Fixture

        var body: some View {
            WaveformPanelView(
                presentationStore: model.store, clipTrimLivePreviewStore: model.trim,
                speechRanges: model.ranges, isPlayheadSnapped: false,
                // Center the fixed playhead in the four-second fixture so both
                // halves of the source are on screen without any navigation.
                videoState: .init(currentTime: 2, duration: 4, currentFrame: 60, totalFrames: 120,
                                  fps: 30, resolution: CGSize(width: 160, height: 90), sourceName: "VAD014V463"),
                timelineTotalFrames: 120, isPlaying: false, followsPlaybackCentered: false,
                playheadVisualState: .normal, onRequestFrameJump: {}, zoomState: $model.zoom,
                viewportState: $model.viewport, onUserNavigationStarted: {},
                onPlayheadScrubActivityChanged: { _ in }, onScrubToFrame: nil,
                activeSubtitleText: "", playTimePublisher: model.time
            )
            .environment(\.editorInterfaceSettings, model.settings)
        }
    }
}
