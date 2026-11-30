import Foundation

/// English source copy for the external AI connection section. Every value has
/// an entry with authored Korean in `Language/screens/settings.json`.
extension AppUIStrings {
    static let settingsAIProviderClaudeTitle = "Claude"
    static let settingsAIProviderClaudeDetail = "Connects with your own Claude API key. No feature uses the connection yet."
    static let settingsAIProviderMuseTitle = "Muse"
    static let settingsAIProviderPickleTitle = "Pickle"
    static let settingsAIProviderPlannedDetail = "Planned. It cannot be connected yet."

    static let settingsAIConnectionSectionTitle = "External AI Connection"
    static let settingsAIConnectionSectionDetail = "Connect your own AI account with an API key. The provider bills API use separately from a chat subscription. Only subtitle text is ever sent, never video, audio or project files, and only for a project you allow."
    static let settingsAIConnectionPhaseDetail = "This version only checks the connection. No subtitle text is sent."
    static let settingsAIConnectionKeyStorageDetail = "The key is stored in iCloud Keychain and syncs to your devices signed in to the same Apple Account."
    static let settingsAIConnectionComingLaterTitle = "Coming later"
    static let settingsAIConnectionKeySavedTitle = "Key saved"
    static let settingsAIConnectionNoKeyTitle = "No key"
    static let settingsAIConnectionKeyFieldTitle = "Claude API key"
    static let settingsAIConnectionSaveKeyTitle = "Save Key"
    static let settingsAIConnectionReplaceKeyTitle = "Replace Key"
    static let settingsAIConnectionDeleteKeyTitle = "Delete Key"
    static let settingsAIConnectionCheckTitle = "Check Connection"
    static let settingsAIConnectionCheckingMessage = "Checking…"
    static let settingsAIConnectionConnectedTemplate = "Connected: {value1}"

    static let settingsAIConnectionInvalidKeyMessage = "Enter the key as one line without spaces."
    static let settingsAIConnectionSaveFailedMessage = "Could not save the key to the Keychain."
    static let settingsAIConnectionDeleteFailedMessage = "Could not delete the key from the Keychain."

    static let settingsAIConnectionFailureMissingKeyMessage = "Enter an API key first."
    static let settingsAIConnectionFailureUnreadableKeyMessage = "The saved key could not be read. Unlock the device and try again."
    static let settingsAIConnectionFailureInvalidKeyMessage = "The provider rejected the key. Check it and enter it again."
    static let settingsAIConnectionFailurePermissionMessage = "This key does not have permission for this request."
    static let settingsAIConnectionFailureBillingMessage = "The provider reported a billing problem with your API account."
    static let settingsAIConnectionFailureModelMessage = "This account cannot use the model."
    static let settingsAIConnectionFailureRateLimitedMessage = "Too many requests. Wait a moment and try again."
    static let settingsAIConnectionFailureUnavailableMessage = "The provider is unavailable right now. Try again later."
    static let settingsAIConnectionFailureOfflineMessage = "No internet connection."
    static let settingsAIConnectionFailureTimedOutMessage = "The provider did not respond in time."
    static let settingsAIConnectionFailureCancelledMessage = "Connection check cancelled."
    static let settingsAIConnectionFailureUnexpectedMessage = "The provider sent an unexpected response."

    static let settingsAIConnectionProjectConsentTitle = "Allow External AI for This Project"
    static let settingsAIConnectionProjectConsentDetail = "Off by default. This choice stays on this device and is not saved in the project file."
    static let settingsAIConnectionNoProjectMessage = "Open a saved project to choose."
}

extension ExternalAITransportFailure {
    var settingsMessageSource: String {
        switch self {
        case .missingCredential: return AppUIStrings.settingsAIConnectionFailureMissingKeyMessage
        case .credentialUnreadable: return AppUIStrings.settingsAIConnectionFailureUnreadableKeyMessage
        case .invalidCredential: return AppUIStrings.settingsAIConnectionFailureInvalidKeyMessage
        case .permissionDenied: return AppUIStrings.settingsAIConnectionFailurePermissionMessage
        case .billing: return AppUIStrings.settingsAIConnectionFailureBillingMessage
        case .modelUnavailable: return AppUIStrings.settingsAIConnectionFailureModelMessage
        case .rateLimited: return AppUIStrings.settingsAIConnectionFailureRateLimitedMessage
        case .providerUnavailable: return AppUIStrings.settingsAIConnectionFailureUnavailableMessage
        case .offline: return AppUIStrings.settingsAIConnectionFailureOfflineMessage
        case .timedOut: return AppUIStrings.settingsAIConnectionFailureTimedOutMessage
        case .cancelled: return AppUIStrings.settingsAIConnectionFailureCancelledMessage
        case .unexpectedResponse: return AppUIStrings.settingsAIConnectionFailureUnexpectedMessage
        }
    }
}

extension ExternalAIKeyMessage {
    var settingsMessageSource: String {
        switch self {
        case .invalidKey: return AppUIStrings.settingsAIConnectionInvalidKeyMessage
        case .saveFailed: return AppUIStrings.settingsAIConnectionSaveFailedMessage
        case .deleteFailed: return AppUIStrings.settingsAIConnectionDeleteFailedMessage
        case .readFailed: return AppUIStrings.settingsAIConnectionFailureUnreadableKeyMessage
        }
    }
}
