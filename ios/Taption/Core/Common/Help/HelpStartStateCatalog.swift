import Foundation

// MARK: - Chapter start states
//
// Every Help chapter is captured from a known project: the bundled example
// video (`HelpTutorialSampleMedia`) plus, where the chapter needs captions, the
// canonical reference subtitles. This file is the single list of those start
// states. It is data only: the DEBUG builder (`HelpStartStateBuilder`) turns a
// recipe into a `.finalier` package, and the UI tests launch a recipe through
// `AISS_HELP_START_STATE`.
//
// Analysis in a start state (speech ranges, cut boundaries) is the render
// pipeline's ground truth for the example video, not the output of the app's
// analyzers. The chapters that demonstrate the analyzers (Create captions)
// start from a state without analysis and record what the app itself finds.

/// A captured state metric (`HelpStartStateSeam.helpCaptureMetrics`). Integers
/// (flags are 0/1) and strings only, so a capture can be diffed without ambiguity.
nonisolated enum HelpGuideMetricValue: Codable, Equatable, Hashable, Sendable {
    case int(Int)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            throw DecodingError.typeMismatch(
                HelpGuideMetricValue.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "A metric value must be an integer or a string."
                )
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        }
    }
}

nonisolated struct HelpStartStateRecipe: Equatable, Sendable {
    let id: String
    /// Owning chapter id of the former guide (`ch01-start` ... `ch12-...`), kept as the state's label.
    let chapterID: String
    /// English description for reviewers (not shipped copy).
    let summary: String
    /// False for the Home state: no project is opened.
    let opensProject: Bool
    /// Canonical reference subtitles are part of the project.
    let hasSubtitles: Bool
    /// Speech ranges (VAD) and cut boundaries are present and analysis is on.
    let hasAnalysis: Bool
    /// The two narrators (`cueSpeakerIDs`) assigned to the reference subtitles.
    let hasSpeakers: Bool
    /// Non-default caption style applied to the project.
    let hasCustomStyle: Bool
    /// Playhead frame stored in the project.
    let playheadFrame: Int
    /// 1-based subtitle selected by the launch seam after the project opens.
    let selectedSubtitleNumber: Int?

    var fileName: String { "\(id).\(HelpStartStateCatalog.packageExtension)" }
}

nonisolated enum HelpStartStateCatalog {
    static let packageExtension = "finalier"

    // MARK: Launch environment (DEBUG, internal channel only)

    /// Start-state id to open at launch.
    static let launchStateKey = "AISS_HELP_START_STATE"
    /// Directory that holds (or receives) the start-state packages.
    static let launchDirectoryKey = "AISS_HELP_START_STATE_DIR"
    /// Build the package first when it does not exist.
    static let launchBuildKey = "AISS_HELP_START_STATE_BUILD"
    /// File the app rewrites with the reported capture metrics (JSON).
    static let captureStatePathKey = "AISS_HELP_CAPTURE_STATE_PATH"

    // MARK: Example video facts

    static let framesPerSecond = HelpTutorialSampleMedia.framesPerSecond
    /// Hard scene changes of the example video (render pipeline ground truth,
    /// `finalier_sample.provenance.json`). Both shapes of a language share them.
    static func sceneCutFrames(for variant: HelpTutorialSampleMedia.Variant) -> [Int] {
        switch variant.language {
        case .english: [243, 482, 709, 955, 1207, 1346, 1553, 1788]
        case .korean: [250, 474, 732, 992, 1272, 1393, 1615, 1902]
        }
    }
    /// Speaker slots of the two narrators (Jessica `00`, Brian `01`).
    static let narratorSpeakerIDs = ["00", "01"]
    /// The narrator of each reference cue, in order (the script's speaker per line;
    /// the same in both languages).
    static let cueSpeakerIDs = [
        "00", "00", "00", "00", "00", "00",
        "01", "01", "01", "01", "01", "01",
        "00", "01", "00", "01", "00",
        "00"
    ]

    // MARK: Recipes

    private static func recipe(
        _ chapter: Int,
        _ chapterID: String,
        _ summary: String,
        opensProject: Bool = true,
        subtitles: Bool = true,
        analysis: Bool = true,
        speakers: Bool = false,
        style: Bool = false,
        playhead: Int = 0,
        selected: Int? = nil
    ) -> HelpStartStateRecipe {
        HelpStartStateRecipe(
            id: "start-ch\(chapter)",
            chapterID: chapterID,
            summary: summary,
            opensProject: opensProject,
            hasSubtitles: subtitles,
            hasAnalysis: analysis,
            hasSpeakers: speakers,
            hasCustomStyle: style,
            playheadFrame: playhead,
            selectedSubtitleNumber: selected
        )
    }

    static let all: [HelpStartStateRecipe] = [
        recipe(1, "ch01-start", "Home screen, no project, Help closed.",
               opensProject: false, subtitles: false, analysis: false),
        recipe(2, "ch02-timeline", "Example video with the reference subtitles, speech ranges and cuts; playhead at frame 0."),
        recipe(3, "ch03-captions", "Example video with the reference subtitles but no speech ranges and no cuts; no model.",
               analysis: false),
        recipe(4, "ch04-edit", "Reference subtitles with speech ranges and cut boundaries."),
        recipe(5, "ch05-widget", "Chapter 4 state with the third subtitle selected and the playhead inside it.",
               playhead: 300, selected: 3),
        recipe(6, "ch06-keyboard", "Chapter 4 state; the simulator keyboard acts as the hardware keyboard."),
        recipe(7, "ch07-clips", "Reference subtitles; one clip with the eight scene cuts detected."),
        recipe(8, "ch08-markers", "Reference subtitles; no markers.", analysis: false),
        recipe(9, "ch09-style", "Reference subtitles with the two narrators assigned; default style.",
               speakers: true),
        recipe(10, "ch10-export", "Styled reference subtitles with the two narrators assigned.",
               speakers: true, style: true),
        recipe(11, "ch11-advanced", "Styled reference subtitles with the two narrators assigned, saved.",
               speakers: true, style: true),
        recipe(12, "ch12-support", "Reference subtitles open in the editor; no popup.", analysis: false)
    ]

    static func recipe(id: String) -> HelpStartStateRecipe? {
        all.first { $0.id == id }
    }

    static var ids: [String] { all.map(\.id) }

    /// Reference subtitles converted to whole frames at the example video's rate.
    struct ReferenceCue: Equatable, Sendable {
        let text: String
        let startFrame: Int
        let endFrame: Int
    }

    /// Parses SRT text into frame-exact cues (`round(seconds * fps)`).
    static func referenceCues(srt: String, fps: Int = framesPerSecond) -> [ReferenceCue] {
        let normalized = srt.replacingOccurrences(of: "\r\n", with: "\n")
        return normalized.components(separatedBy: "\n\n").compactMap { block in
            let lines = block
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard let timeIndex = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let parts = lines[timeIndex].components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = seconds(parts[0]), let end = seconds(parts[1]) else { return nil }
            let text = lines.dropFirst(timeIndex + 1).joined(separator: "\n")
            guard !text.isEmpty else { return nil }
            return ReferenceCue(
                text: text,
                startFrame: Int((start * Double(fps)).rounded()),
                endFrame: Int((end * Double(fps)).rounded())
            )
        }
    }

    /// `HH:MM:SS,mmm` -> seconds.
    private static func seconds(_ value: String) -> Double? {
        let clean = value.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = clean.split(separator: ":")
        guard parts.count == 3,
              let hours = Double(parts[0]), let minutes = Double(parts[1]), let secs = Double(parts[2])
        else { return nil }
        return hours * 3600 + minutes * 60 + secs
    }
}
