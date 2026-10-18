import Foundation

// MARK: - Ship gate
//
// A step is shippable only when it was really captured: a before and an after
// screenshot that exist in the asset catalog, numbered callouts whose labels
// exist in Korean and English, every metric the capture run must record, and
// shortcut / gesture ids that resolve. A build for the App Store channel shows
// the guide only when nothing is wrong; otherwise Help keeps the previous
// layout. The same invariants are checked in the repository by
// `ios/Scripts/check_help_guide_ship_gate.py` for release closeout.

nonisolated struct HelpGuideShipViolation: Equatable, Hashable, Sendable {
    enum Rule: String, Sendable {
        case placeholderStatus
        case missingBeforeImage
        case missingAfterImage
        case missingImageAsset
        case missingCallouts
        case missingCalloutLabel
        case missingMetric
        case unresolvedShortcut
        case unresolvedGesture
        case missingStartState
        case missingChipLabel
    }

    let stepID: String
    let rule: Rule
    let detail: String
}

/// Everything the gate needs from the running app, injectable for tests.
nonisolated struct HelpGuideShipGateContext: Sendable {
    var imageExists: @Sendable (String) -> Bool
    var knownShortcutIDs: Set<String>
    var gestureSpecExists: @Sendable (String) -> Bool
    /// Localized text for a key, or `nil` when the language has no copy.
    var copy: @Sendable (HelpLanguage, String) -> String?
    /// Languages whose callout and chip labels must be authored.
    var requiredLanguages: [HelpLanguage]

    init(
        imageExists: @escaping @Sendable (String) -> Bool,
        knownShortcutIDs: Set<String>,
        gestureSpecExists: @escaping @Sendable (String) -> Bool,
        copy: @escaping @Sendable (HelpLanguage, String) -> String?,
        requiredLanguages: [HelpLanguage] = [.korean, .english]
    ) {
        self.imageExists = imageExists
        self.knownShortcutIDs = knownShortcutIDs
        self.gestureSpecExists = gestureSpecExists
        self.copy = copy
        self.requiredLanguages = requiredLanguages
    }
}

nonisolated enum HelpGuideShipGate {
    static func violations(
        in manifest: HelpGuideManifest,
        filter: HelpGuideAvailabilityFilter = .all,
        context: HelpGuideShipGateContext
    ) -> [HelpGuideShipViolation] {
        manifest.steps
            .filter { filter.includes($0.availability) }
            .flatMap { violations(in: $0, context: context) }
    }

    static func violations(
        in step: HelpGuideStep,
        context: HelpGuideShipGateContext
    ) -> [HelpGuideShipViolation] {
        var found: [HelpGuideShipViolation] = []
        func add(_ rule: HelpGuideShipViolation.Rule, _ detail: String = "") {
            found.append(HelpGuideShipViolation(stepID: step.id, rule: rule, detail: detail))
        }

        if step.captureStatus == .placeholder { add(.placeholderStatus) }
        if step.startStateID?.isEmpty ?? true { add(.missingStartState) }

        for (name, image, rule) in [
            ("before", step.beforeImage, HelpGuideShipViolation.Rule.missingBeforeImage),
            ("after", step.afterImage, .missingAfterImage)
        ] {
            guard let image, !image.isEmpty else {
                add(rule, name)
                continue
            }
            if !context.imageExists(image) { add(.missingImageAsset, "\(name): \(image)") }
        }

        if step.callouts.isEmpty { add(.missingCallouts) }
        for callout in step.callouts {
            for language in context.requiredLanguages
            where !hasCopy(callout.labelKey, language, context) {
                add(.missingCalloutLabel, "\(callout.labelKey) [\(language.rawValue)]")
            }
        }

        for metric in step.metricsToCapture {
            if step.metrics.before[metric] == nil { add(.missingMetric, "before.\(metric)") }
            if step.metrics.after[metric] == nil { add(.missingMetric, "after.\(metric)") }
        }
        for spec in step.changeChipSpecs {
            for language in context.requiredLanguages
            where !hasCopy(spec.resolvedLabelKey, language, context) {
                add(.missingChipLabel, "\(spec.resolvedLabelKey) [\(language.rawValue)]")
            }
        }

        for shortcutID in step.shortcutIDs where !context.knownShortcutIDs.contains(shortcutID) {
            add(.unresolvedShortcut, shortcutID)
        }
        if let gestureID = step.gestureSpecID, !context.gestureSpecExists(gestureID) {
            add(.unresolvedGesture, gestureID)
        }
        return found
    }

    private static func hasCopy(
        _ key: String,
        _ language: HelpLanguage,
        _ context: HelpGuideShipGateContext
    ) -> Bool {
        guard let text = context.copy(language, key) else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text != key
    }

    // MARK: Enforcement

    /// Only a build for the public channel refuses an unfinished guide. Internal
    /// builds keep showing placeholders so the guide can be reviewed.
    static func isEnforced(channel: AppChannel) -> Bool {
        channel == .release
    }

    /// The manifest Help may present: `manifest` itself when the gate does not
    /// apply or finds nothing, otherwise `nil` (Help keeps the previous layout).
    static func presentableManifest(
        _ manifest: HelpGuideManifest?,
        channel: AppChannel,
        context: @autoclosure () -> HelpGuideShipGateContext,
        filter: HelpGuideAvailabilityFilter = .all
    ) -> HelpGuideManifest? {
        guard let manifest else { return nil }
        guard isEnforced(channel: channel) else { return manifest }
        return violations(in: manifest, filter: filter, context: context()).isEmpty ? manifest : nil
    }
}
