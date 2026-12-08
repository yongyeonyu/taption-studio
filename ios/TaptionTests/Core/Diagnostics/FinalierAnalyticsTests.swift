import Foundation
import Testing
@testable import Taption

/// PHG1208A01: usage events are anonymous and closed. These tests record what
/// would be handed to the SDK; the test host does not link it.
@Suite(.serialized)
@MainActor
struct FinalierAnalyticsTests {
    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [(event: String, properties: [String: Any])] = []
        var events: [(event: String, properties: [String: Any])] { lock.withLock { stored } }
        func record(_ event: String, _ properties: [String: Any]) {
            lock.withLock { stored.append((event, properties)) }
        }
    }

    private static func installRecorder() -> Recorder {
        FinalierAnalytics.resetForTesting()
        let recorder = Recorder()
        FinalierAnalytics.install(
            sink: { recorder.record($0, $1) },
            commonProperties: FinalierAnalytics.commonProperties(
                info: ["CFBundleShortVersionString": "00.03.80", "CFBundleVersion": "388"],
                buildChannel: "debug",
                localeIdentifier: "ko_KR"
            )
        )
        return recorder
    }

    @Test func aBuildWithoutTheKeyReadsNoConfigAndSendsNothing() {
        #expect(FinalierAnalytics.Config.read(from: nil) == nil)
        #expect(FinalierAnalytics.Config.read(from: ["POSTHOG_API_KEY": ""]) == nil)
        #expect(FinalierAnalytics.Config.read(from: ["POSTHOG_API_KEY": "  "]) == nil)
        #expect(FinalierAnalytics.Config.read(from: ["POSTHOG_API_KEY": "$(POSTHOG_API_KEY)"]) == nil)
        let config = FinalierAnalytics.Config.read(from: ["POSTHOG_API_KEY": "test-key"])
        #expect(config == .init(token: "test-key", host: "us.i.posthog.com"))
        #expect(config?.hostURLString == "https://us.i.posthog.com")

        // No sink installed is what a build without the key runs with.
        FinalierAnalytics.resetForTesting()
        #expect(!FinalierAnalytics.hasSink)
        FinalierAnalytics.appOpen(launchMilliseconds: 10, isFirstOpen: true)
        FinalierAnalytics.screen(.home)
        FinalierAnalytics.feature("export", "finish")
        FinalierAnalytics.perf("export", ms: 5)
        FinalierAnalytics.error(CocoaError(.fileNoSuchFile), feature: "export")
        #expect(!FinalierAnalytics.hasSink)
    }

    @Test func theSDKStaysOffUnderTestsAndAutomation() {
        #expect(FinalierAnalytics.shouldStartSDK(environment: [:]))
        #expect(!FinalierAnalytics.shouldStartSDK(environment: ["XCTestConfigurationFilePath": "/x"]))
        #expect(!FinalierAnalytics.shouldStartSDK(environment: ["AISS_APP_CHANNEL": "release"]))
    }

    @Test func sessionReplayAndAutomaticCollectionAreOff() {
        let settings = FinalierAnalytics.SDKSettings.shipping
        #expect(!settings.sessionReplay)
        #expect(!settings.captureScreenViews)
        #expect(!settings.captureApplicationLifecycleEvents)
        #expect(!settings.captureElementInteractions)
        #expect(!settings.preloadFeatureFlags)
        #expect(!settings.createsPersonProfiles)
        #expect(!settings.errorAutoCapture)
    }

    @Test func onlyAllowlistedClosedValuesSurvive() throws {
        let clean = try #require(FinalierAnalytics.sanitized(event: "feature_used", properties: [
            "feature": "export",
            "action": "finish",
            "result": "ok",
            "size_bucket": "10-100mb",
            "duration_ms": 1200,
            "file_name": "family trip.mov",
            "project_name": "내 프로젝트",
            "$device_name": "대표의 iPad",
            "$screen_name": "Editor",
            "page": "/private/var/mobile/Documents/secret.srt",
            "key": "wedding video.mp4",
            "value": "자막 본문입니다"
        ]))
        #expect(Set(clean.keys) == ["feature", "action", "result", "size_bucket", "duration_ms"])
        #expect(FinalierAnalytics.sanitized(event: "$screen", properties: [:]) == nil)
        #expect(FinalierAnalytics.sanitized(event: "$exception", properties: [:]) == nil)
        #expect(FinalierAnalytics.sanitized(event: "Application Opened", properties: [:]) == nil)

        // The SDK's own context: OS and library stay, the device's given name does not.
        let sdk = try #require(FinalierAnalytics.sanitized(
            event: "perf",
            properties: ["$os_version": "18.1", "$device_name": "대표의 iPad", "$lib": "posthog-ios"],
            keepingSDKContext: true
        ))
        #expect(Set(sdk.keys) == ["$os_version", "$lib"])
    }

    @Test func eventsCarryTheSharedSchemaAndNoUserText() throws {
        let recorder = Self.installRecorder()
        defer { FinalierAnalytics.resetForTesting() }

        FinalierAnalytics.appOpen(launchMilliseconds: 321, isFirstOpen: true)
        FinalierAnalytics.appOpen(launchMilliseconds: 5, isFirstOpen: false)
        FinalierAnalytics.screen(.home)
        FinalierAnalytics.screen(.editor)
        FinalierAnalytics.screen(.editor)
        FinalierAnalytics.screen(.export)
        FinalierAnalytics.exportFinished(
            elapsedMilliseconds: 42_000,
            outputBytes: 52_428_800,
            format: "mp4",
            mediaSeconds: 125
        )
        FinalierAnalytics.feature("help", "open", result: .ok, ["page": "my holiday video.mov"])
        let url = URL(fileURLWithPath: "/private/var/mobile/Documents/우리 가족 여행.mov")
        FinalierAnalytics.error(
            NSError(domain: NSCocoaErrorDomain, code: 260, userInfo: [
                NSFilePathErrorKey: url.path,
                NSLocalizedDescriptionKey: "The file “우리 가족 여행.mov” couldn’t be opened."
            ]),
            feature: "export"
        )

        let events = recorder.events
        #expect(events.map(\.event) == [
            "app_open", "screen_view", "screen_view", "screen_view", "feature_used", "perf", "feature_used", "error"
        ])
        for event in events {
            #expect(event.properties["app"] as? String == "bokki-studio")
            #expect(event.properties["schema"] as? Int == 1)
            #expect(event.properties["$process_person_profile"] as? Bool == false)
            #expect(event.properties["app_version"] as? String == "00.03.80")
            #expect(Set(event.properties.keys).isSubset(of: FinalierAnalytics.allowedPropertyKeys))
        }
        #expect(events[0].properties["launch_ms"] as? Int == 321)
        #expect(events[0].properties["is_first_open"] as? Bool == true)
        #expect(events[1].properties["screen"] as? String == "home")
        #expect(events[2].properties["from_screen"] as? String == "home")
        #expect(events[3].properties["screen"] as? String == "export")
        #expect(events[4].properties["size_bucket"] as? String == "10-100mb")
        #expect(events[4].properties["duration_bucket"] as? String == "1-5m")
        #expect(events[5].properties["duration_ms"] as? Int == 42_000)
        #expect(events[6].properties["page"] == nil)
        #expect(events[7].properties["error_domain"] as? String == NSCocoaErrorDomain)
        #expect(events[7].properties["error_code"] as? Int == 260)

        let everything = try JSONSerialization.data(withJSONObject: events.map(\.properties))
        let text = String(decoding: everything, as: UTF8.self)
        for forbidden in ["우리", "가족", ".mov", "holiday", "/private", "Documents", "couldn"] {
            #expect(!text.contains(forbidden))
        }
    }

    @Test func theInstallIDIsRandomAndStable() throws {
        let suite = "FinalierAnalyticsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = FinalierAnalytics.installID(defaults: defaults)
        let second = FinalierAnalytics.installID(defaults: defaults)
        #expect(first.isNew)
        #expect(!second.isNew)
        #expect(first.id == second.id)
        #expect(UUID(uuidString: first.id) != nil)
    }

    // MARK: - Usage statistics switch (owner decision 2026-12-08)

    private static func sendOneOfEach() {
        FinalierAnalytics.appOpen(launchMilliseconds: 120, isFirstOpen: false)
        FinalierAnalytics.screen(.editor, from: .home)
        FinalierAnalytics.feature("export", "start")
        FinalierAnalytics.error(NSError(domain: "test", code: 1), feature: "export")
        FinalierAnalytics.perf("export", ms: 900, result: .ok)
        FinalierAnalytics.exportFinished(
            elapsedMilliseconds: 900, outputBytes: 1_000, format: "mp4", mediaSeconds: 30
        )
        FinalierAnalytics.capture("feature_used", ["feature": "export", "action": "start"])
    }

    @Test func theSwitchIsOnUntilTheUserTurnsItOffAndTheChoiceIsKept() throws {
        let suite = "FinalierAnalyticsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            FinalierAnalytics.resetForTesting()
        }
        #expect(FinalierAnalytics.isUsageSharingEnabled(defaults: defaults))
        FinalierAnalytics.setUsageSharingEnabled(false, defaults: defaults)
        #expect(!FinalierAnalytics.isUsageSharingEnabled(defaults: defaults))
        // What the next launch reads from the same store.
        let relaunched = try #require(UserDefaults(suiteName: suite))
        #expect(!FinalierAnalytics.isUsageSharingEnabled(defaults: relaunched))
        FinalierAnalytics.setUsageSharingEnabled(true, defaults: defaults)
        #expect(FinalierAnalytics.isUsageSharingEnabled(defaults: relaunched))
    }

    @Test func offSendsNoUsageEventAtAllAndOnResumes() throws {
        let suite = "FinalierAnalyticsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            FinalierAnalytics.resetForTesting()
        }
        let sdkChoices = Recorder()
        FinalierAnalytics.resetForTesting()
        let recorder = Recorder()
        FinalierAnalytics.install(
            sink: { recorder.record($0, $1) },
            commonProperties: [:],
            isSendingEnabled: FinalierAnalytics.isUsageSharingEnabled(defaults: defaults),
            onSendingEnabledChange: { sdkChoices.record($0 ? "opt_in" : "opt_out", [:]) }
        )

        FinalierAnalytics.setUsageSharingEnabled(false, defaults: defaults)
        #expect(sdkChoices.events.map(\.event) == ["opt_out"])
        #expect(!FinalierAnalytics.hasSink)
        Self.sendOneOfEach()
        #expect(recorder.events.isEmpty)

        FinalierAnalytics.setUsageSharingEnabled(true, defaults: defaults)
        #expect(sdkChoices.events.map(\.event) == ["opt_out", "opt_in"])
        FinalierAnalytics.feature("export", "start")
        #expect(recorder.events.map(\.event) == ["feature_used"])
    }

    @Test func aLaunchWithTheSwitchOffSendsNothingNotEvenAppOpen() {
        FinalierAnalytics.resetForTesting()
        defer { FinalierAnalytics.resetForTesting() }
        let recorder = Recorder()
        FinalierAnalytics.install(
            sink: { recorder.record($0, $1) }, commonProperties: [:], isSendingEnabled: false
        )
        Self.sendOneOfEach()
        #expect(recorder.events.isEmpty)
    }

    @Test func aProblemReportTheUserSendsDoesNotDependOnTheSwitch() async throws {
        FinalierAnalytics.resetForTesting()
        defer { FinalierAnalytics.resetForTesting() }
        FinalierAnalytics.install(sink: { _, _ in }, commonProperties: [:], isSendingEnabled: false)
        let posted = Recorder()
        let sender = BugReportPostHogSender(
            transport: { request in
                posted.record(request.url?.absoluteString ?? "", [:])
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil
                )!
                return (Data("{\"status\":\"Ok\"}".utf8), response)
            },
            projectAPIKey: "test-project-key"
        )
        _ = try await sender.send(
            reportText: "report",
            environment: BugReportEnvironment(
                appVersion: "00.03.80", appBuild: "388", systemName: "iPadOS", systemVersion: "26.1",
                deviceModel: "iPad", localeIdentifier: "ko_KR", freeDiskBytes: 42,
                generatedAt: Date(timeIntervalSince1970: 1_780_000_000), packageFilename: "posthog"
            )
        )
        #expect(posted.events.count == 1)
    }

    @Test func countsSizesAndLengthsGoAsRanges() {
        #expect(FinalierAnalytics.countBucket(0) == "0")
        #expect(FinalierAnalytics.countBucket(37) == "21-100")
        #expect(FinalierAnalytics.sizeBucket(bytes: 3_000_000_000) == "2gb_plus")
        #expect(FinalierAnalytics.durationBucket(seconds: 59) == "under_1m")
        for bucket in ["2-5", "500_plus", "10-100mb", "500mb-2gb", "under_1m", "15-60m"] {
            #expect(FinalierAnalytics.isClosedToken(bucket))
        }
    }
}
