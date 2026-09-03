import Foundation

/// Presentation-only model lifecycle state. The model installer and runtime
/// remain outside the Settings and translation views.
nonisolated enum AISettingsModelInstallState: Equatable, Sendable {
    case notAdmitted
    case notInstalled
    case downloading(progress: Double)
    case installed
    case failed
}

nonisolated struct AISettingsModelOption: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let detail: String
    let sizeBytes: Int64?

    init(
        id: String,
        title: String,
        detail: String,
        sizeBytes: Int64? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.sizeBytes = sizeBytes
    }
}

nonisolated struct AISettingsLocalModelPresentation: Equatable, Sendable {
    let installState: AISettingsModelInstallState
    let models: [AISettingsModelOption]
    let selectedModelID: String?
    let errorMessage: String?
    let canManage: Bool

    init(
        installState: AISettingsModelInstallState = .notAdmitted,
        models: [AISettingsModelOption] = [],
        selectedModelID: String? = nil,
        errorMessage: String? = nil,
        canManage: Bool = false
    ) {
        self.installState = installState
        self.models = models
        self.selectedModelID = selectedModelID
        self.errorMessage = errorMessage
        self.canManage = canManage
    }

    static let unavailable = Self()

    var selectedModel: AISettingsModelOption? {
        guard let selectedModelID else { return nil }
        return models.first { $0.id == selectedModelID }
    }

    var canInstall: Bool {
        canManage && installState == .notInstalled && selectedModel != nil
    }

    var canCancel: Bool {
        canManage && {
            if case .downloading = installState { return true }
            return false
        }()
    }

    var canDelete: Bool {
        canManage && installState == .installed
    }
}
