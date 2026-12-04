import Foundation

/// User-key transport for the Claude API (`FEAT-028` Phase 1). This is the
/// only app source file allowed to name the Claude API host
/// (`audit_external_ai_subtitle_review_policy.py`).
///
/// The connection check reads one model's metadata (`GET /v1/models/{id}`),
/// which proves the key and the model access without generating tokens. It
/// sends no subtitle text, media or project data.
nonisolated struct ExternalAIClaudeTransport: ExternalAITransport {
    static let defaultModelID = "claude-opus-5-5"
    static let apiVersion = "2026-10-21"
    static let baseURL = URL(string: "https://api.anthropic.com")!

    let provider: AIProviderID = .claude
    let modelID: String
    private let credentials: any ExternalAICredentialStoring
    private let http: any ExternalAIHTTPClient

    init(
        credentials: any ExternalAICredentialStoring,
        http: any ExternalAIHTTPClient = ExternalAIEphemeralHTTPClient(),
        modelID: String = Self.defaultModelID
    ) {
        self.credentials = credentials
        self.http = http
        self.modelID = modelID
    }

    func checkConnection() async -> ExternalAIConnectionCheckOutcome {
        let key: String
        switch storedKey() {
        case .success(let stored): key = stored
        case .failure(let failure): return .failed(failure)
        }
        if Task.isCancelled { return .failed(.cancelled) }

        let request = connectionCheckRequest(key: key)
        do {
            let (data, response) = try await http.data(for: request)
            if Task.isCancelled { return .failed(.cancelled) }
            return Self.outcome(data: data, response: response, expectedModelID: modelID)
        } catch {
            return .failed(.from(thrown: error))
        }
    }

    func storedKey() -> Result<String, ExternalAITransportFailure> {
        do {
            guard let stored = try credentials.readKey(for: provider) else {
                return .failure(.missingCredential)
            }
            return .success(stored)
        } catch {
            return .failure(.credentialUnreadable)
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await http.data(for: request)
    }

    func connectionCheckRequest(key: String) -> URLRequest {
        let url = Self.baseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("models")
            .appendingPathComponent(modelID)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.httpShouldHandleCookies = false
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "accept")
        return request
    }

    static func outcome(
        data: Data,
        response: URLResponse,
        expectedModelID: String
    ) -> ExternalAIConnectionCheckOutcome {
        guard let http = response as? HTTPURLResponse else {
            return .failed(.unexpectedResponse)
        }
        if (200..<300).contains(http.statusCode) {
            guard let model = try? JSONDecoder().decode(ModelPayload.self, from: data),
                  model.id == expectedModelID else {
                return .failed(.unexpectedResponse)
            }
            return .connected(modelID: model.id)
        }
        let errorType = (try? JSONDecoder().decode(ErrorPayload.self, from: data))?.error.type
        return .failed(failure(statusCode: http.statusCode, errorType: errorType))
    }

    /// Error type first, status code as the fallback. The provider's message
    /// text is never read into the outcome.
    static func failure(statusCode: Int, errorType: String?) -> ExternalAITransportFailure {
        switch errorType {
        case "authentication_error": return .invalidCredential
        case "permission_error": return .permissionDenied
        case "billing_error": return .billing
        case "not_found_error": return .modelUnavailable
        case "rate_limit_error": return .rateLimited
        case "overloaded_error", "api_error": return .providerUnavailable
        default: break
        }
        switch statusCode {
        case 401: return .invalidCredential
        case 402: return .billing
        case 403: return .permissionDenied
        case 404: return .modelUnavailable
        case 408: return .timedOut
        case 429: return .rateLimited
        case 500...599: return .providerUnavailable
        default: return .unexpectedResponse
        }
    }

    private struct ModelPayload: Decodable {
        let id: String
    }

    private struct ErrorPayload: Decodable {
        struct Detail: Decodable {
            let type: String
        }

        let error: Detail
    }
}
