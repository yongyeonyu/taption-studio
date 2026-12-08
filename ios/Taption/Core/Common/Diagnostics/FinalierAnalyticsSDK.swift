import Foundation
import PostHog

/// Starts the PostHog SDK once at launch and installs it as the
/// `FinalierAnalytics` sink (PHG1208A01). App target only: the unit-test host
/// does not compile this file and does not link the SDK.
///
/// The SDK is not started without a project key, under XCTest or in a UI-test
/// or automation launch. Everything it could collect by itself is off; `beforeSend`
/// keeps the five FINALiER events and drops every property that is not on
/// the allowlist.
nonisolated enum FinalierAnalyticsSDK {
    static func start(
        info: [String: Any]? = Bundle.main.infoDictionary,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard
    ) -> (started: Bool, isFirstOpen: Bool) {
        guard FinalierAnalytics.shouldStartSDK(environment: environment) else { return (false, false) }
        guard let config = FinalierAnalytics.Config.read(from: info) else {
            AutomationLogger.shared.log("analytics_start_skipped", fields: [
                "reason": .string("token_missing")
            ])
            return (false, false)
        }
        let install = FinalierAnalytics.installID(defaults: defaults)
        let settings = FinalierAnalytics.SDKSettings.shipping

        let posthog = PostHogConfig(projectToken: config.token, host: config.hostURLString)
        posthog.captureScreenViews = settings.captureScreenViews
        posthog.captureApplicationLifecycleEvents = settings.captureApplicationLifecycleEvents
        posthog.captureElementInteractions = settings.captureElementInteractions
        posthog.captureSwiftUIElementInteractions = settings.captureElementInteractions
        posthog.sessionReplay = settings.sessionReplay
        posthog.preloadFeatureFlags = settings.preloadFeatureFlags
        posthog.sendFeatureFlagEvent = false
        posthog.personProfiles = settings.createsPersonProfiles ? .identifiedOnly : .never
        posthog.setDefaultPersonProperties = false
        posthog.disableGeoIp = true
        posthog.enableSwizzling = false
        posthog.surveys = false
        posthog.errorTrackingConfig.autoCapture = settings.errorAutoCapture
        if let installUUID = UUID(uuidString: install.id) {
            posthog.getAnonymousId = { _ in installUUID }
        }
        posthog.setBeforeSend { event in
            guard let clean = FinalierAnalytics.sanitized(
                event: event.event,
                properties: event.properties,
                keepingSDKContext: true
            ) else { return nil }
            event.properties = clean
            return event
        }
        PostHogSDK.shared.setup(posthog)

        let channel: String
        #if DEBUG
        channel = "debug"
        #else
        channel = AppEnvironment.current.channel.rawValue
        #endif
        FinalierAnalytics.install(
            sink: { event, properties in
                PostHogSDK.shared.capture(event, properties: properties)
            },
            commonProperties: FinalierAnalytics.commonProperties(
                info: info,
                buildChannel: channel,
                localeIdentifier: Locale.current.identifier
            )
        )
        return (true, install.isNew)
    }
}
