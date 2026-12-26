import Combine
import Foundation
import SwiftUI
import Testing
@testable import Taption

@MainActor
struct EditorLeafStoreInvalidationTests {
    @Test func highChurnLeafMutationsDoNotFireRootContentViewModelObjectWillChange() {
        let model = ContentViewModel(previewMode: false)
        var rootEmissions = 0
        let cancellable = model.objectWillChange.sink { _ in
            rootEmissions += 1
        }
        defer { cancellable.cancel() }

        let findingID = UUID()
        let finding = SubtitleLintFinding(kind: .tooFast, observed: 32, limit: 20)

        model.statusMessage = "PERF20X1226 leaf status test"
        model.subtitleLintFindings = [findingID: [finding]]
        model.isProjectExportPopupPresented = true
        model.isSRTExportPresented = true

        #expect(rootEmissions == 0)
        #expect(model.statusMessage == "PERF20X1226 leaf status test")
        #expect(model.subtitleLintFindings == [findingID: [finding]])
        #expect(model.isProjectExportPopupPresented == true)
        #expect(model.isSRTExportPresented == true)
    }

    @Test func publishedKeyPathPrewarmIncludesWave2LeafStores() {
        PublishedKeyPathPrewarm.run()
        let registered = Set(PublishedKeyPathPrewarm.keyPaths)
        for keyPath in EditorStatusMessageStore.publishedKeyPathsForPrewarm() {
            #expect(registered.contains(keyPath))
        }
        for keyPath in EditorSubtitleLintStore.publishedKeyPathsForPrewarm() {
            #expect(registered.contains(keyPath))
        }
        for keyPath in EditorExportPresentationStore.publishedKeyPathsForPrewarm() {
            #expect(registered.contains(keyPath))
        }
    }

    @Test func subtitleEditorPanelViewAndWaveformPanelViewEquatableShortCircuit() {
        let model = ContentViewModel(previewMode: false)
        let nav = EditorTextInputNavigationController()
        let seg = SubtitleSegment(index: 1, start: 0, end: 1, text: "A")
        let lint = [seg.id: [SubtitleLintFinding(kind: .tooFast, observed: 30, limit: 20)]]

        func makeSubtitlePanel(revision: Int, findings: [UUID: [SubtitleLintFinding]]) -> SubtitleEditorPanelView {
            SubtitleEditorPanelView(
                subtitles: [seg],
                subtitlesRevision: revision,
                committedPresentationCoordinator: model.committedSubtitlePresentationCoordinator,
                sourceName: "sample.mov",
                subtitleSourceFilename: "sample.srt",
                isPlaying: false,
                showsPlaybackSelectionChrome: false,
                activeSubtitleID: seg.id,
                selectedSubtitleID: seg.id,
                visibleTarget: nil,
                navigationFocusFrame: nil,
                overlappingSubtitleIDs: [],
                subtitleLintFindings: findings,
                unsavedSubtitleChanges: .empty,
                subtitleStyleSettings: .desktopDefault,
                isPremiumActive: true,
                showsSpeakerIcon: false,
                allowsEditing: true,
                onSelectSubtitle: { _ in },
                onEditText: { _, _ in },
                onRequestTimeTagEdit: { _ in },
                onDeleteRow: { _ in },
                onDeleteSilenceSegment: { _ in },
                onSplitSilenceSegment: { _ in },
                onAddSubtitleFromSilenceSegment: { _ in },
                onCloseSubtitles: {},
                activeEditingSubtitleEditorID: nil,
                focusedSubtitleEditorID: nil,
                suppressRowTextFocus: false,
                allowsActiveAutoScroll: true,
                scrollFollowSource: .none,
                keyboardNavigationController: nav,
                onDismissEditingTouch: {},
                onBeginTextEditing: { _ in },
                onTextFocusChanged: { _, _ in },
                onKeyboardEscapePressed: {}
            )
        }

        let subA = makeSubtitlePanel(revision: 5, findings: [:])
        let subB = makeSubtitlePanel(revision: 5, findings: [:])
        let subRevChanged = makeSubtitlePanel(revision: 6, findings: [:])
        let subLintChanged = makeSubtitlePanel(revision: 5, findings: lint)
        #expect(subA == subB)
        #expect(subA != subRevChanged)
        #expect(subA != subLintChanged)

        func makeWaveformPanel(clipsRevision: Int, selectedClipID: String?) -> WaveformPanelView {
            WaveformPanelView(
                presentationStore: model.waveformPresentationStore,
                clipTrimLivePreviewStore: model.nleClipTrimLivePreviewStore,
                speechRanges: [],
                isPlayheadSnapped: false,
                videoState: model.videoState,
                timelineTotalFrames: 120,
                isPlaying: false,
                followsPlaybackCentered: false,
                playheadVisualState: .normal,
                onRequestFrameJump: {},
                zoomState: .constant(TimelineZoomState()),
                viewportState: .constant(TimelineViewportState()),
                onUserNavigationStarted: {},
                onPlayheadScrubActivityChanged: { _ in },
                onScrubToFrame: nil,
                activeSubtitleText: "A",
                playTimePublisher: model.playTimePublisher,
                canonicalLaneViewportWidth: 900,
                nleTimelineClips: [],
                nleTimelineClipsRevision: clipsRevision,
                selectedNLEClipID: selectedClipID
            )
        }

        let wavA = makeWaveformPanel(clipsRevision: 3, selectedClipID: "clip_1")
        let wavB = makeWaveformPanel(clipsRevision: 3, selectedClipID: "clip_1")
        let wavRevChanged = makeWaveformPanel(clipsRevision: 4, selectedClipID: "clip_1")
        let wavSelChanged = makeWaveformPanel(clipsRevision: 3, selectedClipID: "clip_2")
        #expect(wavA == wavB)
        #expect(wavA != wavRevChanged)
        #expect(wavA != wavSelChanged)
    }
}
