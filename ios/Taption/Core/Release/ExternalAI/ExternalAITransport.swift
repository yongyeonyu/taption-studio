import Foundation

/// The one transport protocol for external AI (`FEAT-028`, `FEAT-031`
/// `AIASST1128` decision 1): the app-owned relay and the user's own key are
/// two implementations of it. Phase 1 admits only the connection check; task
/// requests join this protocol in the phase that ships them.
///
/// An implementation owns the HTTPS request, its credential header and the
/// mapping of provider errors to `ExternalAITransportFailure`. It is the only
/// kind of file allowed to name a provider host. It never logs the key, the
/// request body or the provider's error message.
nonisolated protocol ExternalAITransport: Sendable {
    var provider: AIProviderID { get }

    /// One minimal request that proves the credential and the model work.
    /// It sends no subtitle text, media or project data.
    func checkConnection() async -> ExternalAIConnectionCheckOutcome
}

nonisolated enum ExternalAIConnectionCheckOutcome: Equatable, Sendable {
    case connected(modelID: String)
    case failed(ExternalAITransportFailure)
}

/// The small typed failure set every transport maps into. It carries no
/// provider text, so nothing user- or provider-written reaches the UI or a log.
nonisolated enum ExternalAITransportFailure: String, CaseIterable, Equatable, Sendable {
    case missingCredential
    case credentialUnreadable
    case invalidCredential
    case permissionDenied
    case billing
    case modelUnavailable
    case rateLimited
    case providerUnavailable
    case offline
    case timedOut
    case cancelled
    case unexpectedResponse
}

/// Seam for the HTTP call so tests inject a fake; no test touches the network.
nonisolated protocol ExternalAIHTTPClient: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// Ephemeral session: no URL cache, no cookies, no credential storage, so the
/// key and responses never land on disk through `URLSession`.
nonisolated struct ExternalAIEphemeralHTTPClient: ExternalAIHTTPClient {
    private let session: URLSession

    init(timeout: TimeInterval = 20) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

extension ExternalAITransportFailure {
    /// Maps a thrown transport error to the typed set.
    nonisolated static func from(thrown error: Error) -> ExternalAITransportFailure {
        if error is CancellationError { return .cancelled }
        guard let urlError = error as? URLError else { return .unexpectedResponse }
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut:
            return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .internationalRoamingOff, .cannotFindHost, .cannotConnectToHost,
             .dnsLookupFailed:
            return .offline
        default:
            return .providerUnavailable
        }
    }
}
