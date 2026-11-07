import AVFoundation
import CoreGraphics
import Foundation
import Testing
import FinalierProjectFormatKit
@testable import Taption

/// Chapter start states are real `.finalier` packages written by the
/// production store. These tests build them into a temporary directory and read
/// them back through the production open path.
@MainActor
struct HelpStartStateTests {
    private typealias Variant = HelpTutorialSampleMedia.Variant
    private static let english = Variant(language: .english, shape: .landscape)

    private static func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("help-start-states-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func cleanUp(_ directory: URL) {
        if let entries = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ) {
            for entry in entries where entry.pathExtension == HelpStartStateCatalog.packageExtension {
                FinalierProjectPaths.removeState(for: entry)
            }
        }
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Catalog

    @Test func catalogHasOneStateForEveryChapterInOrder() throws {
        #expect(HelpStartStateCatalog.ids == (1...12).map { "start-ch\($0)" })
        #expect(HelpStartStateCatalog.all.map(\.chapterID).count == 12)
        #expect(Set(HelpStartStateCatalog.all.map(\.fileName)).count == 12)
        #expect(HelpStartStateCatalog.all.filter { !$0.opensProject }.map(\.id) == ["start-ch1"])
        // The marker the Home chapter relies on: no project, nothing to analyse.
        let home = try #require(HelpStartStateCatalog.recipe(id: "start-ch1"))
        #expect(!home.hasSubtitles && !home.hasAnalysis && home.selectedSubtitleNumber == nil)
    }

    @Test func referenceCuesAreTheEighteenFrameExactLinesOfTheBundledSubtitles() throws {
        let url = try #require(HelpTutorialSampleMedia.bundledReferenceSubtitleURL(variant: Self.english))
        let cues = HelpStartStateCatalog.referenceCues(srt: try String(contentsOf: url, encoding: .utf8))
        #expect(cues.count == 18)
        #expect(cues.first == .init(
            text: "Good morning! I'm out by the lake before sunrise.",
            startFrame: 15, endFrame: 131
        ))
        #expect(cues[1].startFrame == 154 && cues[1].endFrame == 230)
        #expect(HelpStartStateCatalog.cueSpeakerIDs.count == cues.count)
        for variant in Variant.all {
            let url = try #require(HelpTutorialSampleMedia.bundledReferenceSubtitleURL(variant: variant))
            let text = try String(contentsOf: url, encoding: .utf8)
            let cues = HelpStartStateCatalog.referenceCues(srt: text)
            #expect(cues.count == 18, "\(variant)")
            var previousEnd = 0
            for cue in cues {
                #expect(cue.startFrame >= previousEnd && cue.endFrame > cue.startFrame)
                #expect(cue.endFrame <= variant.totalFrames)
                previousEnd = cue.endFrame
            }
            // Same cues as the app's own SRT parser reads.
            #expect(SRTParser.parse(text).map(\.text) == cues.map(\.text), "\(variant)")
        }
    }

    @Test func srtCueParserRejectsBlocksWithoutTimesOrText() {
        let srt = "1\nnonsense\n\n2\n00:00:01,000 --> 00:00:02,000\n\n3\n00:00:01,000 --> 00:00:02,500\nOK\n"
        let cues = HelpStartStateCatalog.referenceCues(srt: srt, fps: 30)
        #expect(cues == [.init(text: "OK", startFrame: 30, endFrame: 75)])
    }

    // MARK: Packages

    @Test func everyStartStatePackageOpensWithTheRecipeContent() throws {
        for variant in Variant.all {
            try checkStartStatePackages(variant: variant)
        }
    }

    private func checkStartStatePackages(variant: Variant) throws {
        let directory = try Self.temporaryDirectory()
        defer { Self.cleanUp(directory) }
        let urls = try HelpStartStateBuilder.buildAll(into: directory, variant: variant)
        #expect(urls.count == 11)

        for recipe in HelpStartStateCatalog.all where recipe.opensProject {
            let url = directory.appendingPathComponent(recipe.fileName)
            let opened = try FinalierProjectStore.open(url: url)
            let decoded = opened.decoded
            #expect(decoded.timeline.clips.count == 1, "\(recipe.id) clips")
            #expect(decoded.timeline.totalFrames == variant.totalFrames, "\(variant) \(recipe.id) frames")
            #expect(decoded.timeline.fps.numerator == HelpStartStateCatalog.framesPerSecond
                && decoded.timeline.fps.denominator == 1, "\(recipe.id) fps")

            let records = decoded.subtitles.records
            if recipe.hasSubtitles {
                #expect(records.count == 18, "\(recipe.id) subtitles")
                #expect(records.allSatisfy { !$0.isGap }, "\(recipe.id) gaps")
            } else {
                // The app's own convention for a video-only project: one blank row.
                #expect(records.count == 1 && records[0].text.isEmpty, "\(recipe.id) video-only")
            }
            if recipe.hasSpeakers {
                #expect(records.map(\.speaker) == HelpStartStateCatalog.cueSpeakerIDs, "\(recipe.id) speakers")
                #expect(Set(records.compactMap(\.speaker)) == Set(HelpStartStateCatalog.narratorSpeakerIDs))
            } else {
                #expect(records.allSatisfy { $0.speaker == nil }, "\(recipe.id) speakers")
            }
            #expect(decoded.settings.speechRanges.count == (recipe.hasAnalysis ? 18 : 0), "\(recipe.id) speech")
            #expect(decoded.settings.waveformVADEnabled == recipe.hasAnalysis, "\(recipe.id) vad flag")
            #expect(decoded.timeline.cutEvidence.map(\.frame)
                == (recipe.hasAnalysis ? HelpStartStateCatalog.sceneCutFrames(for: variant) : []),
                "\(variant) \(recipe.id) cuts")
            #expect(decoded.settings.editEnvironment.editor?.lastPlayheadFrame == recipe.playheadFrame,
                    "\(recipe.id) playhead")
            let defaultSize = SubtitleStyleSettings.desktopDefault.fontSize
            let size = decoded.settings.userSettings.subtitleStyle.fontSize
            #expect((size != defaultSize) == recipe.hasCustomStyle, "\(recipe.id) style")

            let media = try #require(decoded.mediaCatalog.records.first, "\(recipe.id) media")
            #expect(media.fileName == variant.videoFileName)
            #expect(opened.unresolvedMediaIDs.isEmpty, "\(recipe.id) media resolves")
            let mediaURL = try #require(opened.mediaURLByID[media.mediaID.uuidString.lowercased()])
            #expect(FileManager.default.fileExists(atPath: mediaURL.path))
        }
    }

    @Test func selectedSubtitleIsStoredForTheSelectedChapterState() throws {
        let directory = try Self.temporaryDirectory()
        defer { Self.cleanUp(directory) }
        let recipe = try #require(HelpStartStateCatalog.recipe(id: "start-ch5"))
        // Cue 3 covers frames 257..<372 (English) and 263..<370 (Korean); the stored
        // playhead sits inside it in both languages.
        for (language, cue) in [(Variant.Language.english, 257..<372), (.korean, 263..<370)] {
            let url = try #require(try HelpStartStateBuilder.build(
                recipe, into: directory, variant: Variant(language: language, shape: .portrait)
            ))
            let workspace = try #require(
                try FinalierProjectStore.open(url: url).decoded.settings.editEnvironment.editor?.workspace
            )
            #expect(workspace.selectedSubtitleID == HelpStartStateBuilder.stableID(3).uuidString)
            #expect(workspace.selectedSubtitleAnchorFrame == cue.lowerBound, "\(language)")
            #expect(cue.contains(recipe.playheadFrame), "\(language)")
        }
    }

    @Test func rebuildingGivesTheSameProjectContent() throws {
        let first = try Self.temporaryDirectory()
        let second = try Self.temporaryDirectory()
        defer { Self.cleanUp(first); Self.cleanUp(second) }
        let id = "start-ch10"
        let one = try #require(try HelpStartStateBuilder.build(id: id, into: first))
        let two = try #require(try HelpStartStateBuilder.build(id: id, into: second))
        let a = try FinalierProjectStore.open(url: one).decoded
        let b = try FinalierProjectStore.open(url: two).decoded
        #expect(a.subtitles == b.subtitles)
        #expect(a.settings.userSettings == b.settings.userSettings)
        #expect(a.settings.speechRanges == b.settings.speechRanges)
        #expect(a.timeline.cutEvidence == b.timeline.cutEvidence)
    }

    @Test func rebuildingOverwritesAnExistingPackage() throws {
        let directory = try Self.temporaryDirectory()
        defer { Self.cleanUp(directory) }
        let id = "start-ch4"
        let url = try #require(try HelpStartStateBuilder.build(id: id, into: directory))
        _ = try HelpStartStateBuilder.build(id: id, into: directory)
        let rebuilt = try FinalierProjectStore.open(url: url)
        #expect(rebuilt.generation.sequence == 1)
        #expect(rebuilt.decoded.subtitles.records.count == 18)
    }

    @Test func homeStateAndUnknownStateAreHandled() throws {
        let directory = try Self.temporaryDirectory()
        defer { Self.cleanUp(directory) }
        #expect(try HelpStartStateBuilder.build(id: "start-ch1", into: directory) == nil)
        #expect(throws: HelpStartStateBuilder.BuildError.unknownState("start-ch99")) {
            _ = try HelpStartStateBuilder.build(id: "start-ch99", into: directory)
        }
        let emptyBundleDirectory = directory.appendingPathComponent("empty.bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyBundleDirectory, withIntermediateDirectories: true)
        let emptyBundle = try #require(Bundle(url: emptyBundleDirectory))
        #expect(throws: HelpStartStateBuilder.BuildError.exampleVideoMissing) {
            _ = try HelpStartStateBuilder.build(id: "start-ch2", into: directory, bundle: emptyBundle)
        }
    }

    /// Generation mode: `TEST_RUNNER_HELP_START_STATE_OUTPUT_DIR=<dir> xcodebuild test
    /// -only-testing:TaptionTests/HelpStartStateTests` writes the twelve states
    /// (eleven packages) into `<dir>` for inspection or for the capture driver.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HELP_START_STATE_OUTPUT_DIR"] != nil))
    func writesStartStatesWhenAnOutputDirectoryIsRequested() throws {
        let path = try #require(ProcessInfo.processInfo.environment["HELP_START_STATE_OUTPUT_DIR"])
        let urls = try HelpStartStateBuilder.buildAll(into: URL(fileURLWithPath: path, isDirectory: true))
        #expect(urls.count == 11)
        for url in urls {
            #expect(FileManager.default.fileExists(
                atPath: url.appendingPathComponent("package.json").path
            ))
        }
    }

    // MARK: Ground truth

    /// The scene-cut frames are the render pipeline's claim. A real decode of the
    /// frames on both sides of each cut must disagree strongly; frames away from
    /// a cut must agree.
    @Test func sceneCutFramesAreRealHardCutsInTheExampleVideo() async throws {
        for variant in Variant.all {
            try await checkHardCuts(variant: variant)
        }
    }

    private func checkHardCuts(variant: Variant) async throws {
        let video = try #require(HelpTutorialSampleMedia.bundledVideoURL(variant: variant))
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 96, height: 54)

        func meanColor(frame: Int) async throws -> [Double] {
            let image = try await generator.image(at: CMTime(value: CMTimeValue(frame), timescale: 30)).image
            let width = 16
            let height = 9
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            #expect(drawn)
            var sums = [0.0, 0.0, 0.0]
            for index in stride(from: 0, to: pixels.count, by: 4) {
                for channel in 0..<3 { sums[channel] += Double(pixels[index + channel]) }
            }
            return sums.map { $0 / Double(width * height) }
        }
        func distance(_ a: [Double], _ b: [Double]) -> Double {
            zip(a, b).map { abs($0 - $1) }.reduce(0, +)
        }

        for cut in HelpStartStateCatalog.sceneCutFrames(for: variant) {
            let before = try await meanColor(frame: cut - 1)
            let after = try await meanColor(frame: cut)
            let neighbours = try await meanColor(frame: cut - 2)
            #expect(distance(before, after) > 12, "\(variant) frame \(cut) is not a hard cut")
            #expect(distance(neighbours, before) < distance(before, after), "\(variant) frame \(cut - 1) already moved")
        }
    }
}

