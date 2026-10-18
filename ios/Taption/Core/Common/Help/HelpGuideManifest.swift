import Foundation

// MARK: - Help guide manifest
//
// The Help guide is ONE linear book. Every page is a step shaped
// "before -> action -> after". This file owns the data model and the loader for
// the bundled manifest (`Resources/HelpGuide/help_guide_manifest.json`). It owns no
// sentences: titles, goals, bodies, callout labels and chip templates are
// localization keys resolved from `Language/screens/help_guide.json`.
//
// Screenshots carry no baked-in text. Callouts are drawn natively from
// normalized (0...1) coordinates, and the "what changed" chips are generated
// from the state metrics captured next to each screenshot.

/// Who the step is for. `beta` steps are filtered out of the public sales build
/// through `HelpGuideAvailabilityFilter.publicOnly`.
nonisolated enum HelpGuideAvailability: String, Codable, Equatable, Sendable {
    case `public`
    case beta
}

nonisolated enum HelpGuideAvailabilityFilter: Equatable, Sendable {
    /// Public and beta steps (the current build).
    case all
    /// Public steps only (the later sales build).
    case publicOnly

    func includes(_ availability: HelpGuideAvailability) -> Bool {
        switch self {
        case .all: return true
        case .publicOnly: return availability == .public
        }
    }
}

nonisolated enum HelpGuideActionKind: String, Codable, Equatable, Sendable {
    case tap
    case menu
    case gesture
    case shortcut
    case none
}

/// A captured state metric. The manifest stores integers (flags are 0/1) and
/// strings only, so a capture run can be diffed and decoded without ambiguity.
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

/// A numbered marker drawn over the screenshot. `x`/`y` are fractions of the
/// image (0...1, origin top-left), so the same callout sits correctly at any
/// rendered size.
nonisolated struct HelpGuideCallout: Codable, Equatable, Hashable, Sendable {
    let number: Int
    let x: Double
    let y: Double
    let labelKey: String
    /// The image the target is visible in. `nil` means both (the control is on
    /// screen before and after the action); a popup that only exists afterwards
    /// is `.after`, so its marker is never drawn over a screen without it.
    let side: HelpGuideCalloutSide?

    init(number: Int, x: Double, y: Double, labelKey: String, side: HelpGuideCalloutSide? = nil) {
        self.number = number
        self.x = x
        self.y = y
        self.labelKey = labelKey
        self.side = side
    }

    func isShown(afterAction: Bool) -> Bool {
        switch side {
        case nil: return true
        case .before?: return !afterAction
        case .after?: return afterAction
        }
    }
}

nonisolated enum HelpGuideCalloutSide: String, Codable, Equatable, Hashable, Sendable {
    case before
    case after
}

nonisolated struct HelpGuideStepMetrics: Codable, Equatable, Sendable {
    var before: [String: HelpGuideMetricValue]
    var after: [String: HelpGuideMetricValue]

    static let empty = HelpGuideStepMetrics(before: [:], after: [:])

    init(
        before: [String: HelpGuideMetricValue] = [:],
        after: [String: HelpGuideMetricValue] = [:]
    ) {
        self.before = before
        self.after = after
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        before = try container.decodeIfPresent([String: HelpGuideMetricValue].self, forKey: .before) ?? [:]
        after = try container.decodeIfPresent([String: HelpGuideMetricValue].self, forKey: .after) ?? [:]
    }
}

nonisolated enum HelpGuideChipFormat: String, Codable, Equatable, Sendable {
    /// Integers shown as numbers.
    case number
    /// 0/1 integers shown as localized on/off.
    case flag
    /// Strings shown quoted-free, line breaks as a return glyph.
    case text
}

/// Declares which captured metric becomes a "what changed" chip.
nonisolated struct HelpGuideChangeChipSpec: Codable, Equatable, Hashable, Sendable {
    let metric: String
    /// `nil` infers `.number` / `.text` from the captured values.
    let format: HelpGuideChipFormat?
    /// `nil` uses `help.guidebook.metric.<metric>`.
    let labelKey: String?
    /// Show the chip even when before == after (default: hidden).
    let showsWhenUnchanged: Bool

    init(
        metric: String,
        format: HelpGuideChipFormat? = nil,
        labelKey: String? = nil,
        showsWhenUnchanged: Bool = false
    ) {
        self.metric = metric
        self.format = format
        self.labelKey = labelKey
        self.showsWhenUnchanged = showsWhenUnchanged
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        metric = try container.decode(String.self, forKey: .metric)
        format = try container.decodeIfPresent(HelpGuideChipFormat.self, forKey: .format)
        labelKey = try container.decodeIfPresent(String.self, forKey: .labelKey)
        showsWhenUnchanged = try container.decodeIfPresent(Bool.self, forKey: .showsWhenUnchanged) ?? false
    }

    var resolvedLabelKey: String {
        labelKey ?? HelpGuideCopyKeys.metricLabel(metric)
    }
}

/// Whether the screenshots and metrics of a step come from a real capture run.
nonisolated enum HelpGuideCaptureStatus: String, Codable, Equatable, Sendable {
    /// Authored skeleton or placeholder values. Never presented as measured.
    case placeholder
    /// Screenshots and metrics were captured from the real app.
    case captured
    /// The step cannot be driven in the simulator (hardware keyboard, microphone,
    /// system pickers, hardware decoder). It passes the ship gate only once real
    /// device before/after screenshots, callouts and metrics are supplied; every
    /// other rule stays enforced, so a `deviceOnly` step without them still fails.
    case deviceOnly
}

nonisolated struct HelpGuideChapter: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let titleKey: String
}

nonisolated struct HelpGuideStep: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let chapterID: String
    let availability: HelpGuideAvailability
    let actionKind: HelpGuideActionKind
    /// `KeyboardShortcutCatalog.Shortcut.id` values shown in the action row.
    let shortcutIDs: [String]
    /// `HelpGestureAnimationPolicy` spec id (touch-widget slide id) for gesture steps.
    let gestureSpecID: String?
    /// Capture start-state id (documented in the HLP015G503 H0 manifest).
    let startStateID: String?
    /// Asset-catalog image names; `nil` until captured.
    let beforeImage: String?
    let afterImage: String?
    let callouts: [HelpGuideCallout]
    let metrics: HelpGuideStepMetrics
    /// Metrics the capture run must record for this step.
    let metricsToCapture: [String]
    let changeChipSpecs: [HelpGuideChangeChipSpec]
    let captureStatus: HelpGuideCaptureStatus

    init(
        id: String,
        chapterID: String,
        availability: HelpGuideAvailability = .public,
        actionKind: HelpGuideActionKind = .none,
        shortcutIDs: [String] = [],
        gestureSpecID: String? = nil,
        startStateID: String? = nil,
        beforeImage: String? = nil,
        afterImage: String? = nil,
        callouts: [HelpGuideCallout] = [],
        metrics: HelpGuideStepMetrics = .empty,
        metricsToCapture: [String] = [],
        changeChipSpecs: [HelpGuideChangeChipSpec] = [],
        captureStatus: HelpGuideCaptureStatus = .placeholder
    ) {
        self.id = id
        self.chapterID = chapterID
        self.availability = availability
        self.actionKind = actionKind
        self.shortcutIDs = shortcutIDs
        self.gestureSpecID = gestureSpecID
        self.startStateID = startStateID
        self.beforeImage = beforeImage
        self.afterImage = afterImage
        self.callouts = callouts
        self.metrics = metrics
        self.metricsToCapture = metricsToCapture
        self.changeChipSpecs = changeChipSpecs
        self.captureStatus = captureStatus
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        chapterID = try container.decode(String.self, forKey: .chapterID)
        availability = try container.decodeIfPresent(HelpGuideAvailability.self, forKey: .availability) ?? .public
        actionKind = try container.decodeIfPresent(HelpGuideActionKind.self, forKey: .actionKind) ?? .none
        shortcutIDs = try container.decodeIfPresent([String].self, forKey: .shortcutIDs) ?? []
        gestureSpecID = try container.decodeIfPresent(String.self, forKey: .gestureSpecID)
        startStateID = try container.decodeIfPresent(String.self, forKey: .startStateID)
        beforeImage = try container.decodeIfPresent(String.self, forKey: .beforeImage)
        afterImage = try container.decodeIfPresent(String.self, forKey: .afterImage)
        callouts = try container.decodeIfPresent([HelpGuideCallout].self, forKey: .callouts) ?? []
        metrics = try container.decodeIfPresent(HelpGuideStepMetrics.self, forKey: .metrics) ?? .empty
        metricsToCapture = try container.decodeIfPresent([String].self, forKey: .metricsToCapture) ?? []
        changeChipSpecs = try container.decodeIfPresent([HelpGuideChangeChipSpec].self, forKey: .changeChipSpecs) ?? []
        captureStatus = try container.decodeIfPresent(HelpGuideCaptureStatus.self, forKey: .captureStatus) ?? .placeholder
    }

    /// Copy keys, derived from the id so the manifest never repeats sentences.
    var titleKey: String { HelpGuideCopyKeys.title(stepID: id) }
    var goalKey: String { HelpGuideCopyKeys.goal(stepID: id) }
    var bodyKey: String { HelpGuideCopyKeys.body(stepID: id) }
}

nonisolated struct HelpGuideManifest: Codable, Equatable, Sendable {
    static let supportedSchemaVersion = 1

    let schemaVersion: Int
    let chapters: [HelpGuideChapter]
    let steps: [HelpGuideStep]

    /// Structural problems that make the manifest unusable or misleading.
    /// Empty means valid. Used by the loader and by tests.
    func validationIssues() -> [String] {
        var issues: [String] = []
        if schemaVersion != Self.supportedSchemaVersion {
            issues.append("unsupported schemaVersion \(schemaVersion)")
        }
        let chapterIDs = chapters.map(\.id)
        if Set(chapterIDs).count != chapterIDs.count {
            issues.append("duplicate chapter id")
        }
        let stepIDs = steps.map(\.id)
        if Set(stepIDs).count != stepIDs.count {
            issues.append("duplicate step id")
        }
        let known = Set(chapterIDs)
        for step in steps {
            if !known.contains(step.chapterID) {
                issues.append("\(step.id): unknown chapter \(step.chapterID)")
            }
            let numbers = step.callouts.map(\.number)
            if numbers != Array(1..<(numbers.count + 1)) {
                issues.append("\(step.id): callout numbers must be 1...n in order")
            }
            for callout in step.callouts
            where !(0...1).contains(callout.x) || !(0...1).contains(callout.y) {
                issues.append("\(step.id): callout \(callout.number) outside 0...1")
            }
        }
        return issues
    }
}

// MARK: - Localization keys

/// The single naming convention for guide copy in `help_guide.json`.
nonisolated enum HelpGuideCopyKeys {
    static func title(stepID: String) -> String { "help.guidebook.step.\(stepID).title" }
    static func goal(stepID: String) -> String { "help.guidebook.step.\(stepID).goal" }
    static func body(stepID: String) -> String { "help.guidebook.step.\(stepID).body" }
    static func callout(stepID: String, number: Int) -> String {
        "help.guidebook.callout.\(stepID).\(number)"
    }
    static func chapterTitle(chapterID: String) -> String {
        "help.guidebook.chapter.\(chapterID).title"
    }
    static func metricLabel(_ metric: String) -> String { "help.guidebook.metric.\(metric)" }
}

// MARK: - Loader

nonisolated enum HelpGuideManifestError: Error, Equatable, Sendable {
    case resourceMissing
    case unreadable(String)
    case invalid([String])
}

nonisolated enum HelpGuideManifestLoader {
    static let resourceName = "help_guide_manifest"
    static let resourceExtension = "json"
    static let resourceDirectory = "HelpGuide"

    /// Decodes and validates manifest bytes.
    static func decode(_ data: Data) throws -> HelpGuideManifest {
        let manifest: HelpGuideManifest
        do {
            manifest = try JSONDecoder().decode(HelpGuideManifest.self, from: data)
        } catch {
            throw HelpGuideManifestError.unreadable(String(describing: error))
        }
        let issues = manifest.validationIssues()
        guard issues.isEmpty else { throw HelpGuideManifestError.invalid(issues) }
        return manifest
    }

    /// Locates `HelpGuide/help_guide_manifest.json` whether the build kept the folder
    /// structure or flattened the synchronized-group resources.
    static func resourceURL(in bundle: Bundle) -> URL? {
        bundle.url(
            forResource: resourceName,
            withExtension: resourceExtension,
            subdirectory: resourceDirectory
        ) ?? bundle.url(
            forResource: "\(resourceDirectory)/\(resourceName)",
            withExtension: resourceExtension
        ) ?? bundle.url(
            forResource: resourceName,
            withExtension: resourceExtension
        )
    }

    static func load(bundle: Bundle = .main) -> Result<HelpGuideManifest, HelpGuideManifestError> {
        guard let url = resourceURL(in: bundle) else { return .failure(.resourceMissing) }
        do {
            return .success(try decode(try Data(contentsOf: url)))
        } catch let error as HelpGuideManifestError {
            return .failure(error)
        } catch {
            return .failure(.unreadable(String(describing: error)))
        }
    }

    /// The app bundle's manifest, decoded once. `nil` means Help falls back to
    /// the legacy tutorial.
    static let bundled: HelpGuideManifest? = {
        if case .success(let manifest) = load() { return manifest }
        return nil
    }()
}
