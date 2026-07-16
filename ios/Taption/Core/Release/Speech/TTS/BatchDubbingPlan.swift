import Foundation

/// N12 — the dub options a Batch Studio queue row carries when its "더빙 생성"
/// (generate dubbing) checkbox is on. Portable/serializable so a queued job can
/// persist its dub settings. The Batch Studio queue table lives on the Phase 10
/// branch; this is the option/expansion model it wires to when that lands.
public nonisolated struct BatchDubbingOptions: Codable, Equatable, Sendable {
    public enum Coverage: String, Codable, Sendable {
        case full       // synthesize every row (N6)
        case fillGaps   // only un-recorded rows (N3)
    }

    /// Whether dubbing is generated for this queue row at all.
    public var isEnabled: Bool
    public var coverage: Coverage
    /// Target BCP-47 languages to produce a voiceover track for (N4). Empty means
    /// "source language only" (no translation).
    public var targetLanguages: [String]
    /// Prefer Personal Voice when available (falls back to system regardless).
    public var prefersPersonalVoice: Bool
    /// Apply punctuation prosody (N11).
    public var applyProsody: Bool

    public init(
        isEnabled: Bool = false,
        coverage: Coverage = .full,
        targetLanguages: [String] = [],
        prefersPersonalVoice: Bool = true,
        applyProsody: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.coverage = coverage
        self.targetLanguages = targetLanguages
        self.prefersPersonalVoice = prefersPersonalVoice
        self.applyProsody = applyProsody
    }
}

/// One dub track to produce for a batch item: a language plus its coverage.
public nonisolated struct BatchDubbingTrackSpec: Equatable, Sendable {
    /// nil = the item's source language (no translation).
    public let targetLanguage: String?
    public let coverage: DubbingTrackPlanner.Coverage

    public init(targetLanguage: String?, coverage: DubbingTrackPlanner.Coverage) {
        self.targetLanguage = targetLanguage
        self.coverage = coverage
    }
}

/// Expands a batch row's options into the concrete dub tracks to build. Pure —
/// the Batch Studio runner consumes the specs and calls `DubbingTrackBuilder`.
public nonisolated enum BatchDubbingExpansion {
    /// Produce one `BatchDubbingTrackSpec` per requested language. When no target
    /// languages are set, a single source-language track is produced. Duplicate
    /// languages collapse, preserving first-seen order.
    public static func tracks(
        for options: BatchDubbingOptions,
        recordedSegmentIDs: Set<UUID> = []
    ) -> [BatchDubbingTrackSpec] {
        guard options.isEnabled else { return [] }

        let coverage: DubbingTrackPlanner.Coverage = {
            switch options.coverage {
            case .full: return .full
            case .fillGaps: return .fillGaps(recordedSegmentIDs: recordedSegmentIDs)
            }
        }()

        guard !options.targetLanguages.isEmpty else {
            return [BatchDubbingTrackSpec(targetLanguage: nil, coverage: coverage)]
        }

        var seen = Set<String>()
        var specs: [BatchDubbingTrackSpec] = []
        for language in options.targetLanguages {
            let key = language.lowercased()
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            specs.append(BatchDubbingTrackSpec(targetLanguage: language, coverage: coverage))
        }
        return specs
    }
}
