import Foundation

/// Transient menu comparison only. Preference stores and project documents
/// remain the owners of the actual settings and generated data.
struct AutoCaptionMenuSettingsSnapshot: Equatable {
    struct Entry: Equatable {
        let key: String
        let title: String
        let value: String

        init(_ key: String, _ title: String, _ value: String) {
            self.key = key
            self.title = title
            self.value = value
        }

        init(_ key: String, _ title: String, _ enabled: Bool) {
            self.init(key, title, enabled
                ? AppUIStrings.commonOnAccessibilityValue : AppUIStrings.commonOffAccessibilityValue)
        }
    }

    struct Change: Equatable {
        let key: String
        let title: String
        let before: String
        let after: String
    }

    let entries: [Entry]

    func report(since baseline: Self, localization: AppUILocalization) -> AutoCaptionMenuSaveReport {
        let previous = Dictionary(uniqueKeysWithValues: baseline.entries.map { ($0.key, $0.value) })
        let changes = entries.compactMap { entry -> Change? in
            guard let before = previous[entry.key], before != entry.value else { return nil }
            return Change(key: entry.key, title: entry.title, before: before, after: entry.value)
        }
        let details = changes.map { change in
            localization.text(AppUIStrings.autoCaptionSettingsChangeTemplate, replacements: [
                "{setting}": localization.text(change.title),
                "{before}": localization.text(change.before),
                "{after}": localization.text(change.after)
            ])
        }.joined(separator: " · ")
        let message = changes.isEmpty
            ? localization.text(AppUIStrings.autoCaptionSettingsNoChangesMessage)
            : localization.text(AppUIStrings.autoCaptionSettingsSavedTemplate,
                replacements: ["{changes}": details])
        return AutoCaptionMenuSaveReport(changes: changes, message: message)
    }
}

struct AutoCaptionMenuSaveReport {
    let changes: [AutoCaptionMenuSettingsSnapshot.Change]
    let message: String
}
