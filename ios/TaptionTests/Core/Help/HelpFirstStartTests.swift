import Foundation
import Testing
@testable import Taption

/// The first start, Help's chapter progress and the sample's isolation, as pure checks.
struct HelpFirstStartTests {
    // MARK: First-start policy

    @Test func aFreshInstallOnHomeShowsTheWelcomeOnceTheSplashIsGone() {
        var context = HelpFirstStartPolicy.Context()
        #expect(HelpFirstStartPolicy.decision(context) == .showWelcome)
        context.isSplashComplete = false
        #expect(HelpFirstStartPolicy.decision(context) == .none)
    }

    @Test func existingReadersAndProjectsNeverGetTheWelcome() {
        var seen = HelpFirstStartPolicy.Context()
        seen.hasSeenPractice = true
        #expect(HelpFirstStartPolicy.decision(seen) == .none)
        var inProject = HelpFirstStartPolicy.Context()
        inProject.isHomeScreen = false
        #expect(HelpFirstStartPolicy.decision(inProject) == .none)
    }

    /// `AISS_SUPPRESS_CORE_TUTORIAL=1` stops every automatic presentation, even a forced tour.
    @Test func automationCanSuppressEverythingAndCaptureCanForceTheTour() {
        var context = HelpFirstStartPolicy.Context()
        context.isSuppressedForAutomation = true
        context.forcesTour = true
        #expect(HelpFirstStartPolicy.decision(context) == .none)
        var forced = HelpFirstStartPolicy.Context()
        forced.forcesTour = true
        forced.isCaptureRequested = true
        forced.hasSeenPractice = true
        #expect(HelpFirstStartPolicy.decision(forced) == .showTour)
        var capture = HelpFirstStartPolicy.Context()
        capture.isCaptureRequested = true
        #expect(HelpFirstStartPolicy.decision(capture) == .none)
    }

    @Test func nothingIsShownOverSomethingAlreadyShown() {
        for keyPath in [\HelpFirstStartPolicy.Context.isWelcomePresented, \.isPracticePresented, \.isTourPresented] {
            var context = HelpFirstStartPolicy.Context()
            context[keyPath: keyPath] = true
            #expect(HelpFirstStartPolicy.decision(context) == .none)
        }
        var preview = HelpFirstStartPolicy.Context()
        preview.isPreview = true
        #expect(HelpFirstStartPolicy.decision(preview) == .none)
    }

    /// The sample choice counts as seen only once the sample really opened.
    @Test func theWelcomeIsSeenAfterOwnVideoOrAnOpenedSample() {
        #expect(HelpFirstStartPolicy.marksSeen(after: .startWithOwnVideo, didOpenSample: false))
        #expect(HelpFirstStartPolicy.marksSeen(after: .learnOnSample, didOpenSample: true))
        #expect(!HelpFirstStartPolicy.marksSeen(after: .learnOnSample, didOpenSample: false))
    }

    // MARK: Progress store

    private func freshDefaults() throws -> UserDefaults {
        let name = "HelpTourProgressStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func progressPersistsKnownStepsAndIgnoresUnknownOnes() throws {
        let defaults = try freshDefaults()
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults).isEmpty)
        HelpTourProgressStore.markCompleted("scrub", defaults: defaults)
        HelpTourProgressStore.markCompleted("noSuchStep", defaults: defaults)
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults) == ["scrub"])
        // A stored id the catalog no longer knows is dropped on read.
        defaults.set(["scrub", "retiredStep"], forKey: HelpTourProgressStore.completedKey)
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults) == ["scrub"])
        HelpTourProgressStore.reset(defaults: defaults)
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults).isEmpty)
    }

    @Test func chaptersFollowTheCatalogOrderWithDoneCounts() {
        let steps = HelpTourCatalog.practice
        let chapters = HelpTourProgressStore.chapters(steps: steps, completed: ["scrub", "pinch", "zoomIn"])
        #expect(chapters.map(\.chapter) == HelpTourChapter.allCases.filter { chapter in steps.contains { $0.chapter == chapter } })
        #expect(chapters.first?.chapter == .navigation)
        #expect(chapters.first?.doneCount == 1)
        let zoom = try? #require(chapters.first { $0.chapter == .zoom })
        #expect(zoom?.doneCount == 2)
        #expect(zoom?.total == steps.filter { $0.chapter == .zoom }.count)
        #expect(chapters.allSatisfy { !$0.isComplete })
        #expect(HelpTourProgressStore.resumeChapter(in: chapters)?.chapter == .navigation)
    }

    @Test func aCompleteChapterStartsOverAndResumeSkipsIt() {
        let navigation = HelpTourCatalog.practice.filter { $0.chapter == .navigation }
        let done = Set(navigation.map(\.id))
        #expect(HelpTourProgressStore.firstIncompleteIndex(in: navigation, completed: done) == 0)
        #expect(HelpTourProgressStore.firstIncompleteIndex(in: navigation, completed: ["scrub", "slowSearch"]) == 2)
        let chapters = HelpTourProgressStore.chapters(steps: HelpTourCatalog.practice, completed: done)
        #expect(chapters.first?.isComplete == true)
        #expect(HelpTourProgressStore.resumeChapter(in: chapters)?.chapter == .zoom)
        let everything = Set(HelpTourCatalog.practice.map(\.id))
        let all = HelpTourProgressStore.chapters(steps: HelpTourCatalog.practice, completed: everything)
        #expect(HelpTourProgressStore.resumeChapter(in: all) == nil)
    }

    /// With a hardware keyboard the keyboard chapter has no steps, so it has no row.
    @Test func chapterRowsFollowTheDeviceFilter() {
        let available = HelpTourCatalog.available(HelpTourCatalog.practice, isPad: true, hasHardwareKeyboard: true)
        let chapters = HelpTourProgressStore.chapters(steps: available, completed: [])
        #expect(!chapters.contains { $0.chapter == .keyboard })
        #expect(HelpTourCatalog.available(HelpTourCatalog.firstRun, isPad: false, hasHardwareKeyboard: true).count == 5)
    }

    // MARK: Sample isolation

    @Test func theSampleDirectoryIsRecognisedByPath() {
        let base = URL(fileURLWithPath: "/tmp/base", isDirectory: true)
        let inside = HelpPracticeSampleLocation.directory(in: base).appendingPathComponent("finalier_sample_intro.mp4")
        #expect(HelpPracticeSampleLocation.contains(inside, base: base))
        #expect(HelpPracticeSampleLocation.contains(HelpPracticeSampleLocation.directory(in: base), base: base))
        #expect(!HelpPracticeSampleLocation.contains(base.appendingPathComponent("HelpPracticeOther/a.mp4"), base: base))
        #expect(!HelpPracticeSampleLocation.contains(nil, base: base))
    }

    /// Fails without the guard in `RecentProjectStore.recordMediaSession`: the sample
    /// copy in the `HelpPractice` temp directory must never become a recent entry.
    @Test func theSampleMediaSessionIsNotRecordedAsRecent() throws {
        let name = "HelpPracticeIsolation.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = RecentProjectStore(defaults: defaults, limit: 5)
        let directory = HelpPracticeSampleLocation.directory()
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let video = directory.appendingPathComponent("finalier_sample_intro.mp4")
        let subtitles = directory.appendingPathComponent("finalier_sample_intro_reference.srt")
        try Data().write(to: video)
        try "1\n00:00:00,000 --> 00:00:01,000\nhi\n".write(to: subtitles, atomically: true, encoding: .utf8)

        let entries = store.recordMediaSession(
            subtitleURL: subtitles,
            videoURL: video,
            photoLibraryVideoIdentifier: nil,
            displayName: "sample",
            autosaveContext: nil
        )
        #expect(entries.isEmpty)
        #expect(store.load().isEmpty)

        // The same call for a reader's own files still records.
        let own = FileManager.default.temporaryDirectory.appendingPathComponent("Own.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: own) }
        let ownVideo = own.appendingPathComponent("mine.mp4")
        let ownSubtitles = own.appendingPathComponent("mine.srt")
        try Data().write(to: ownVideo)
        try "x".write(to: ownSubtitles, atomically: true, encoding: .utf8)
        let recorded = store.recordMediaSession(
            subtitleURL: ownSubtitles,
            videoURL: ownVideo,
            photoLibraryVideoIdentifier: nil,
            displayName: "mine",
            autosaveContext: nil
        )
        #expect(recorded.count == 1)
    }
}
