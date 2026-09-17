import Foundation
import SwiftUI
import TaptionEditorTestSupport

typealias HelpScreenshotTargetScreen =
    TaptionEditorTestSupport.HelpScreenshotTargetScreen
typealias HelpScreenshotCropRegion =
    TaptionEditorTestSupport.HelpScreenshotCropRegion
typealias HelpScreenshotReachability =
    TaptionEditorTestSupport.HelpScreenshotReachability
typealias HelpScreenshotScenario =
    TaptionEditorTestSupport.HelpScreenshotScenario
typealias HelpScreenshotScenarioRegistry =
    TaptionEditorTestSupport.HelpScreenshotScenarioRegistry

extension Notification.Name {
    /// Posted by the runner when a Help-screenshot scenario is staged. `userInfo`
    /// carries `imageName`, `markerID`, and `cropRegion` so a view can surface the
    /// accessibility-ready marker Dex waits on.
    static let helpScreenshotScenarioReady = Notification.Name("HelpScreenshotScenarioReady")
}

nonisolated enum HelpScreenshotScenarioNotificationKey {
    static let imageName = "imageName"
    static let markerID = "markerID"
    static let cropRegion = "cropRegion"
}

#if DEBUG
extension ContentViewModel {
    private static var didStartHelpScreenshotScenario = false

    /// Launch hook, mirroring `runBetaDeviceTestIfRequested`. Internal-channel +
    /// DEBUG gated: release builds never see any force-state. Reads
    /// `TAPTION_HELP_SHOT` (an imageName or `all`), publishes the
    /// accessibility-ready marker, and emits one `help_screenshot_scenario_ready`
    /// automation row per staged shot so Dex can launch -> wait -> capture -> crop
    /// -> name each PNG automatically.
    func runHelpScreenshotScenarioIfRequested(environment: [String: String]) {
        guard let requested = environment[HelpScreenshotScenarioRegistry.requestEnvironmentKey],
              !requested.isEmpty else {
            return
        }
        guard appEnvironment.channel == .internalBuild else {
            logAutomation(
                "help_screenshot_scenario_rejected",
                fields: [
                    "reason": .string("not_internal_channel"),
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "requested": .string(requested),
                    "status": .string("rejected")
                ]
            )
            return
        }
        guard !Self.didStartHelpScreenshotScenario else {
            logAutomation(
                "help_screenshot_scenario_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartHelpScreenshotScenario = true

        if requested == HelpScreenshotScenarioRegistry.requestAllValue {
            emitHelpScreenshotScenarioCatalog(environment: environment)
            return
        }

        guard let scenario = HelpScreenshotScenarioRegistry.scenario(for: requested) else {
            logAutomation(
                "help_screenshot_scenario_rejected",
                fields: [
                    "reason": .string("unknown_image_name"),
                    "requested": .string(requested),
                    "known_image_name_count": .int(HelpScreenshotScenarioRegistry.imageNames.count),
                    "status": .string("rejected")
                ]
            )
            return
        }

        stageHelpScreenshotScenario(scenario, environment: environment, publishesMarker: true)
    }

    private func emitHelpScreenshotScenarioCatalog(environment: [String: String]) {
        logAutomation(
            "help_screenshot_scenario_catalog",
            fields: [
                "scenario_count": .int(HelpScreenshotScenarioRegistry.scenarios.count),
                "status": .string("ok")
            ]
        )
        for scenario in HelpScreenshotScenarioRegistry.scenarios {
            stageHelpScreenshotScenario(scenario, environment: environment, publishesMarker: false)
        }
    }

    private func stageHelpScreenshotScenario(
        _ scenario: HelpScreenshotScenario,
        environment: [String: String],
        publishesMarker: Bool
    ) {
        let missingFlags = scenario.launchEnvironment
            .filter { environment[$0.key] != $0.value }
            .keys
            .sorted()
        let launchSatisfied = missingFlags.isEmpty

        var fields: [String: AutomationLogValue] = [
            "image_name": .string(scenario.imageName),
            "marker_id": .string(scenario.markerID),
            "target_screen": .string(scenario.targetScreen.rawValue),
            "crop_region": .string(scenario.cropRegion.rawValue),
            "reachability": .string(scenario.reachability.automationStatus),
            "launch_environment": .string(scenario.launchEnvironmentSummary),
            "launch_environment_satisfied": .bool(launchSatisfied),
            "missing_launch_flags": .string(missingFlags.joined(separator: ",")),
            "must_show": .string(scenario.mustShow),
            "published_marker": .bool(publishesMarker)
        ]
        if let followUpNote = scenario.reachability.followUpNote {
            fields["follow_up_seam"] = .string(followUpNote)
        }
        fields["status"] = .string(launchSatisfied ? "ok" : "missing_launch_flags")
        logAutomation("help_screenshot_scenario_ready", fields: fields)

        guard publishesMarker else { return }
        publishMarkerWhenReady(for: scenario, attempt: 0)
    }

    /// Publish the marker only after the target screen has actually rendered.
    /// For `.editor` / `.editorPopup` / `.settings` this means waiting for the
    /// async metadata load that `preloadLocalFixturesIfNeeded()` kicks off.
    /// Without this poll the marker is stamped while the timeline is still
    /// blank and XCUITest captures a near-uniform frame (DEX-176 / MGR-036).
    private func publishMarkerWhenReady(
        for scenario: HelpScreenshotScenario,
        attempt: Int
    ) {
        let maxAttempts = 40
        let pollInterval: TimeInterval = 0.25

        let isReady: Bool
        switch scenario.targetScreen {
        case .homeMenu:
            isReady = true
        case .editor, .editorPopup, .settings, .helpScreen:
            // Video metadata must have landed (totalFrames > 0). This is the
            // earliest signal that the timeline band has real data to render.
            // `.helpScreen` is grouped here because a forced-Help presentation
            // also needs the underlying editor to be ready for a faithful
            // screenshot of the Help overlay state.
            isReady = player != nil && videoState.totalFrames > 0
        }

        guard isReady else {
            guard attempt < maxAttempts else {
                logAutomation(
                    "help_screenshot_scenario_timeout",
                    fields: [
                        "image_name": .string(scenario.imageName),
                        "target_screen": .string(scenario.targetScreen.rawValue),
                        "crop_region": .string(scenario.cropRegion.rawValue),
                        "reason": .string("editor_not_ready"),
                        "attempt": .int(attempt),
                        "has_player": .bool(player != nil),
                        "total_frames": .int(videoState.totalFrames),
                        "status": .string("marker_published_anyway")
                    ]
                )
                postHelpScreenshotMarker(scenario: scenario)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + pollInterval) { [weak self] in
                self?.publishMarkerWhenReady(for: scenario, attempt: attempt + 1)
            }
            return
        }

        // Extra settle time for popup-forcing scenarios: the forced popup
        // is dispatched with asyncAfter(0.35) (see requestForced*PopupIfNeeded)
        // so we need to wait past that before the marker is consumed, or the
        // capture will show the same pixels as a non-popup step and fail the
        // md5 duplicate guard (observed on 14-select-and-edit vs 09-playback-nav).
        let hasPopupForce = scenario.launchEnvironment.keys.contains { key in
            key.hasPrefix("AISS_FORCE_") && (
                key.hasSuffix("_POPUP") ||
                key == "AISS_FORCE_VOICE_SPEECH_PANEL" ||
                key == "AISS_FORCE_EDITOR_SETTINGS_POPUP"
            )
        }
        if hasPopupForce {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.postHelpScreenshotMarker(scenario: scenario)
            }
            return
        }

        postHelpScreenshotMarker(scenario: scenario)
    }

    private func postHelpScreenshotMarker(scenario: HelpScreenshotScenario) {
        NotificationCenter.default.post(
            name: .helpScreenshotScenarioReady,
            object: nil,
            userInfo: [
                HelpScreenshotScenarioNotificationKey.imageName: scenario.imageName,
                HelpScreenshotScenarioNotificationKey.markerID: scenario.markerID,
                HelpScreenshotScenarioNotificationKey.cropRegion: scenario.cropRegion.rawValue
            ]
        )
    }
}
#endif

/// Applies the accessibility-ready marker Dex waits on. On an internal DEBUG
/// build it listens for `helpScreenshotScenarioReady` and stamps the staged
/// scenario's marker id (`help.shot.ready.<imageName>`) as the root view's
/// accessibility identifier, with the crop region as its accessibility value.
/// In release builds it is an inert passthrough — no marker is ever exposed.
struct HelpScreenshotScenarioMarkerModifier: ViewModifier {
    #if DEBUG
    @State private var markerID: String?
    @State private var cropRegion: String?

    func body(content: Content) -> some View {
        content
            .accessibilityIdentifier(markerID ?? "")
            .accessibilityValue(cropRegion ?? "")
            .onReceive(NotificationCenter.default.publisher(for: .helpScreenshotScenarioReady)) { note in
                markerID = note.userInfo?[HelpScreenshotScenarioNotificationKey.markerID] as? String
                cropRegion = note.userInfo?[HelpScreenshotScenarioNotificationKey.cropRegion] as? String
            }
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}
