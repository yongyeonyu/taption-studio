import Foundation

/// One concrete recognition engine Auto Caption can run.
///
/// Owner 2026-11-30 20:02: Whisper and Deepgram are both engines of the same
/// 자동 자막 action, and the user picks which one runs. AssemblyAI is not an
/// engine of this product decision and must never be added here.
nonisolated enum STTEngineRoute: String, CaseIterable, Codable, Sendable {
    /// The on-device WhisperKit/Apple Speech route that already ships. It is
    /// the offline engine and never uploads audio.
    case whisper
    /// Deepgram through FINALiER's own relay. The app holds no provider key;
    /// the relay adds `DEEPGRAM_API_KEY` server-side.
    case deepgram

    var displayName: String {
        switch self {
        case .whisper:
            return "Whisper"
        case .deepgram:
            return "Deepgram"
        }
    }

    /// True only for the engine that still works with no network.
    var runsOnDevice: Bool {
        self == .whisper
    }

    /// True only for the engine that sends extracted audio off the device.
    /// Every send needs the owner's per-send summary confirmation.
    var sendsAudioOffDevice: Bool {
        self == .deepgram
    }
}

/// What one Auto Caption start may run, and in which order.
nonisolated struct STTEngineRunPlan: Equatable, Sendable {
    /// Why Deepgram can or cannot be part of this run. Diagnostics and copy
    /// selection only; it never changes the subtitle document.
    enum Availability: String, Equatable, Sendable {
        /// The relay base URL is configured in this build.
        case deepgramAvailable = "deepgram_available"
        /// No relay URL in this build, so only the on-device engine can run.
        case deepgramUnavailable = "deepgram_unavailable"
    }

    let preference: EditorInterfaceSettings.SpeechRecognitionEngine
    let primary: STTEngineRoute
    /// The engine that continues after a failure, or nil when this run has no
    /// second route. A pinned engine that fails always announces this fallback.
    let fallback: STTEngineRoute?
    let availability: Availability

    var primaryRequiresSendConsent: Bool {
        primary.sendsAudioOffDevice
    }

    var fallbackRequiresSendConsent: Bool {
        fallback?.sendsAudioOffDevice == true
    }

    /// True whenever the plan chose a second route, so the caller knows a
    /// failure must be surfaced rather than swallowed.
    var hasFallback: Bool {
        fallback != nil
    }

    /// The engine order as one diagnostics string, e.g. `whisper>deepgram`.
    var routeOrderLabel: String {
        [primary.rawValue, fallback?.rawValue]
            .compactMap { $0 }
            .joined(separator: ">")
    }
}

/// What happens after an engine failed inside a started run.
nonisolated enum STTEngineFallbackDecision: Equatable, Sendable {
    case stop
    /// Continue with `engine`. `announcesFirst` is always true for a single
    /// engine failure: the owner asked for a visible notice before the
    /// automatic fallback, never a silent switch.
    case switchEngine(_ engine: STTEngineRoute, announcesFirst: Bool)
}

/// Pure routing rules for the Settings engine choice.
///
/// The rules keep the owner's three statements separate:
/// 1. `auto` runs the on-device engine first and only then the server engine.
/// 2. A pinned engine stays pinned.
/// 3. A pinned engine's failure is shown to the user before the automatic
///    fallback runs, and the server engine additionally needs the send
///    confirmation that the external AI policy already requires.
nonisolated enum STTEngineRoutingPolicy {
    static func plan(
        preference: EditorInterfaceSettings.SpeechRecognitionEngine,
        deepgramAvailable: Bool
    ) -> STTEngineRunPlan {
        let availability: STTEngineRunPlan.Availability = deepgramAvailable
            ? .deepgramAvailable
            : .deepgramUnavailable
        switch preference {
        case .auto:
            return STTEngineRunPlan(
                preference: preference,
                primary: .whisper,
                fallback: deepgramAvailable ? .deepgram : nil,
                availability: availability
            )
        case .whisper:
            // Pinning Whisper still guarantees an automatic second attempt,
            // because the whole point of the menu is that a failure never
            // leaves the user without captions.
            return STTEngineRunPlan(
                preference: preference,
                primary: .whisper,
                fallback: deepgramAvailable ? .deepgram : nil,
                availability: availability
            )
        case .deepgram:
            guard deepgramAvailable else {
                // The pinned engine cannot run at all. Falling back to the
                // on-device engine is the only honest route, and the caller
                // announces it before starting.
                return STTEngineRunPlan(
                    preference: preference,
                    primary: .whisper,
                    fallback: nil,
                    availability: availability
                )
            }
            return STTEngineRunPlan(
                preference: preference,
                primary: .deepgram,
                fallback: .whisper,
                availability: availability
            )
        }
    }

    /// The continuation after `failed` stopped a run started with `plan`.
    ///
    /// A cancelled run is not a failure and never continues; the caller passes
    /// only real failures here.
    static func fallback(
        after failed: STTEngineRoute,
        plan: STTEngineRunPlan
    ) -> STTEngineFallbackDecision {
        guard let next = plan.fallback, next != failed else { return .stop }
        return .switchEngine(next, announcesFirst: true)
    }

    /// `true` when the pinned engine could not even start because this build
    /// has no relay, so Settings must say so instead of pretending Deepgram ran.
    static func pinnedEngineUnavailable(
        preference: EditorInterfaceSettings.SpeechRecognitionEngine,
        deepgramAvailable: Bool
    ) -> Bool {
        preference == .deepgram && !deepgramAvailable
    }
}
