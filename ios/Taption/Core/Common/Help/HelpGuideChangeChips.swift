import Foundation

// MARK: - "What changed" chips
//
// A chip is a before -> after fact taken from the metrics captured with the
// screenshots (for example `playheadFrame 150 -> 151`). Numbers are never typed
// into copy: they come from the capture, so the page cannot drift from the app.

/// Looks up a localization key. Returns `nil` when the key has no copy.
typealias HelpGuideLocalize = (String) -> String?

nonisolated struct HelpGuideChangeChip: Equatable, Identifiable, Sendable {
    enum Direction: String, Equatable, Sendable {
        case increased
        case decreased
        case changed
        case unchanged
    }

    let metric: String
    let labelKey: String
    let before: HelpGuideMetricValue?
    let after: HelpGuideMetricValue
    let format: HelpGuideChipFormat
    let direction: Direction

    var id: String { metric }

    // Template keys (help_guide.json).
    static let changeTemplateKey = "help.guidebook.chip.change"
    static let setTemplateKey = "help.guidebook.chip.set"
    static let unchangedTemplateKey = "help.guidebook.chip.unchanged"
    static let changeAccessibilityTemplateKey = "help.guidebook.chip.change.a11y"
    static let setAccessibilityTemplateKey = "help.guidebook.chip.set.a11y"
    static let unchangedAccessibilityTemplateKey = "help.guidebook.chip.unchanged.a11y"
    static let flagOnKey = "help.guidebook.chip.on"
    static let flagOffKey = "help.guidebook.chip.off"

    private static let returnGlyph = "\u{21B5}"

    /// Optional copy for an enumerated string value, for example
    /// `help.guidebook.value.editMode.text`.
    static func valueKey(metric: String, value: String) -> String {
        "help.guidebook.value.\(metric).\(value)"
    }

    func displayValue(_ value: HelpGuideMetricValue, localize: HelpGuideLocalize) -> String {
        switch (format, value) {
        case (.flag, .int(let number)):
            let key = number == 0 ? Self.flagOffKey : Self.flagOnKey
            return localize(key) ?? String(number)
        case (_, .int(let number)):
            return String(number)
        case (_, .string(let text)):
            // Enumerated states (for example editMode "text") may carry copy.
            if let named = localize(Self.valueKey(metric: metric, value: text)) {
                return named
            }
            return text.replacingOccurrences(of: "\n", with: Self.returnGlyph)
        }
    }

    /// Visible chip text, for example "Playhead frame 150 → 151".
    func text(localize: HelpGuideLocalize) -> String {
        compose(
            changeKey: Self.changeTemplateKey,
            setKey: Self.setTemplateKey,
            unchangedKey: Self.unchangedTemplateKey,
            localize: localize
        )
    }

    /// Spoken form, for example "Playhead frame: from 150 to 151".
    func accessibilityText(localize: HelpGuideLocalize) -> String {
        compose(
            changeKey: Self.changeAccessibilityTemplateKey,
            setKey: Self.setAccessibilityTemplateKey,
            unchangedKey: Self.unchangedAccessibilityTemplateKey,
            localize: localize
        )
    }

    private func compose(
        changeKey: String,
        setKey: String,
        unchangedKey: String,
        localize: HelpGuideLocalize
    ) -> String {
        let label = localize(labelKey) ?? metric
        let afterText = displayValue(after, localize: localize)
        let beforeText = before.map { displayValue($0, localize: localize) }
        let templateKey: String
        switch (direction, beforeText) {
        case (.unchanged, _): templateKey = unchangedKey
        case (_, .some): templateKey = changeKey
        case (_, .none): templateKey = setKey
        }
        // A missing template degrades to bare values, never to an empty chip.
        let template = localize(templateKey) ?? "{label} {before} {after}"
        return HelpGuideTokenResolver.resolve(template, tokens: [
            "{label}": label,
            "{before}": beforeText ?? "",
            "{after}": afterText
        ])
        .trimmingCharacters(in: .whitespaces)
    }
}

nonisolated enum HelpGuideChangeChipBuilder {
    /// Chips for a step, in `changeChipSpecs` order. A spec without a captured
    /// `after` value, or whose value did not change (unless the spec asks to
    /// show it), produces no chip.
    static func chips(for step: HelpGuideStep) -> [HelpGuideChangeChip] {
        step.changeChipSpecs.compactMap { chip(for: $0, metrics: step.metrics) }
    }

    static func chip(
        for spec: HelpGuideChangeChipSpec,
        metrics: HelpGuideStepMetrics
    ) -> HelpGuideChangeChip? {
        guard let after = metrics.after[spec.metric] else { return nil }
        let before = metrics.before[spec.metric]
        let direction = direction(before: before, after: after)
        if direction == .unchanged && !spec.showsWhenUnchanged { return nil }
        return HelpGuideChangeChip(
            metric: spec.metric,
            labelKey: spec.resolvedLabelKey,
            before: before,
            after: after,
            format: spec.format ?? inferredFormat(before: before, after: after),
            direction: direction
        )
    }

    static func direction(
        before: HelpGuideMetricValue?,
        after: HelpGuideMetricValue
    ) -> HelpGuideChangeChip.Direction {
        guard let before else { return .changed }
        if before == after { return .unchanged }
        if case .int(let old) = before, case .int(let new) = after {
            return new > old ? .increased : .decreased
        }
        return .changed
    }

    private static func inferredFormat(
        before: HelpGuideMetricValue?,
        after: HelpGuideMetricValue
    ) -> HelpGuideChipFormat {
        if case .string = after { return .text }
        if let before, case .string = before { return .text }
        return .number
    }
}
