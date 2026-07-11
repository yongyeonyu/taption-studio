import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner P1 ("저장을 하면 프로젝트 메뉴에서 이름이 아직도 41 이런식인데? 클립 수로 표시되는데
/// 파일이름으로 수정"): after opening a multiclip timeline and saving, the Project
/// menu / Recent list showed the CLIP COUNT ("N clips") instead of the media file
/// name.
///
/// Root cause: the batch open (`replaceNLETimelineWithBatchMedia`) never captured
/// `primaryMediaDisplayName`, so on save the recent-entry name fell back to
/// `videoState.sourceName` — which a multiclip sets to the "N clips" timeline
/// SOURCE label. These tests pin the fix: the batch open now captures the primary
/// clip's file name; the saved-project name (`savedProjectDisplayName`, the exact
/// string handed to `recordProject(displayName:)` on save) resolves to the file
/// name — never "N clips" — for a fresh multiclip open, for the empty-title-holder
/// fallback (a reopened project), and for a single-file open; and the "N clips"
/// timeline SOURCE label is still produced where it legitimately belongs.
///
/// The batch open + save FCPXML file-writing are async / disk paths; following the
/// same convention as `MediaAttachAutoAnalysisTests`, the naming contract is pinned
/// at the model-state level (`savedProjectDisplayName` feeds the Recent entry
/// verbatim). The end-to-end file-writing save is covered by device verification.
@MainActor
struct SavedProjectNameTests {
    private func makeBatchDraft(fileName: String) -> ContentViewModel.NLEBatchMediaOpenDraft {
        let url = URL(fileURLWithPath: "/tmp/\(fileName)")
        return ContentViewModel.NLEBatchMediaOpenDraft(
            source: .file(url),
            displayName: fileName,
            metadata: VideoFileMetadata(
                duration: 2,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                details: .empty,
                sourceTimecode: nil
            ),
            runtimeAsset: AVURLAsset(url: url)
        )
    }

    private func makeModel() -> ContentViewModel {
        let suiteName = "SavedProjectNameTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                let requestID = request.requestID
                let durationHint = request.durationHint
                return Task.detached(priority: .utility) {
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                    }
                    return WaveformAsyncLoadResult(
                        requestID: requestID,
                        waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
                        cache: .empty,
                        elapsedMilliseconds: 0,
                        isCancelled: true,
                        cacheHit: false,
                        cacheSource: "cancelled"
                    )
                }
            },
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { _, _ in }
        )
    }

    // MARK: - Multiclip open captures the primary file name (not the clip count)

    @Test func multiclipBatchOpenCapturesPrimaryFileNameAndKeepsNClipsSourceLabel() {
        let model = makeModel()

        let didReplace = model.replaceNLETimelineWithBatchMedia(
            [makeBatchDraft(fileName: "clip_one.mov"), makeBatchDraft(fileName: "clip_two.mov")],
            reason: "test_batch_open"
        )

        #expect(didReplace)
        #expect(model.nleTimelineClips.count == 2)
        // Fix: the primary (first) clip's real file name is captured as the media title.
        #expect(model.primaryMediaDisplayName == "clip_one.mov")
        // The saved-project / Recent name resolves to the file name, NOT "2 clips".
        #expect(model.savedProjectDisplayName == "clip_one.mov")
        // The timeline SOURCE label legitimately stays "N clips" for a multiclip.
        #expect(model.videoState.sourceName == "2 clips")

        model.cancelWaveformLoad(resetState: true)
    }

    // MARK: - Saved-project name never falls back to "N clips"

    @Test func savedProjectNameFallsBackToPrimaryClipFileNameWhenTitleHolderEmpty() {
        let model = makeModel()
        _ = model.replaceNLETimelineWithBatchMedia(
            [makeBatchDraft(fileName: "reel_A.mov"), makeBatchDraft(fileName: "reel_B.mov")],
            reason: "test_batch_open"
        )
        // Simulate a reopened multiclip project whose captured title is empty
        // (e.g. an FCPXML reopened before the media re-attaches): the save must
        // still resolve to the primary clip's file name, never the "N clips" label.
        model.primaryMediaDisplayName = ""

        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.nleTimelineClips.first?.displayName == "reel_A.mov")
        #expect(model.savedProjectDisplayName == "reel_A.mov")

        model.cancelWaveformLoad(resetState: true)
    }

    // MARK: - Album (Photos) video saves by its video name, not the ph:// URL

    @Test func albumVideoUsesVideoNameForProjectFileNameNotPhURL() {
        let model = makeModel()
        // A Photos-album video: `selectedVideoURL` is a `ph://` identifier URL
        // whose last path component is encoded gibberish, and the video's real
        // name is captured in `primaryMediaDisplayName`. The save FILENAME
        // candidate must resolve to the video name, never the ph:// component or
        // the "N clips" label (owner: album videos must save by video name too).
        model.primaryMediaDisplayName = "Family Trip.mov"
        model.selectedVideoURL = URL(string: "ph:///C44AF739%2D127D%2F001")

        #expect(model.localProjectNameCandidate == "Family Trip.mov")

        model.cancelWaveformLoad(resetState: true)
    }

    // MARK: - Single-file open uses the file name

    @Test func singleFileOpenUsesFileNameForSavedProjectName() {
        let model = makeModel()

        model.loadVideo(from: URL(fileURLWithPath: "/tmp/single_movie.mp4"))

        // Single-file open captures the file name and saves under it (no "N clips").
        #expect(model.primaryMediaDisplayName == "single_movie.mp4")
        #expect(model.savedProjectDisplayName == "single_movie.mp4")

        model.cancelWaveformLoad(resetState: true)
    }
}
