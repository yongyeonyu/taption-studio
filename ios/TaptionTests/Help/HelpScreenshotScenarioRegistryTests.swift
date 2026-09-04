import Foundation
import TaptionEditorTestSupport
import Testing
@testable import Taption

/// DEX-171: drift tripwire + determinism guarantees for the Help-screenshot
/// scenario runner. Deterministic, no device.
struct HelpScreenshotScenarioRegistryTests {

    /// All non-legal Help slide imageNames (the ones the spec must illustrate).
    ///
    /// Scoped to the Help SCREEN's topics: the trackpad / ruler `?` badge topics
    /// carry imageNames too, but the owner captures those two screenshots by hand
    /// (2026-07-29: "스크린샷하고 그림 그려서 설명을 추가할 거야"), so they are
    /// deliberately outside the automated capture registry.
    private var helpImageNames: [String] {
        ContextHelpTopicPolicy.mainScreenTopics(HelpContent.topics)
            .flatMap(\.slides)
            .compactMap(\.imageName)
    }

    @Test func everyHelpImageNameHasExactlyOneScenario() {
        let imageNames = helpImageNames
        // The spec fixes this at 39 feature-topic slides.
        #expect(imageNames.count == 39)

        for imageName in imageNames {
            let matches = HelpScreenshotScenarioRegistry.scenarios.filter {
                $0.imageName == imageName
            }
            #expect(matches.count == 1, "\(imageName) must map to exactly one scenario")
        }
    }

    @Test func registryHasNoExtraOrOrphanScenarios() {
        let helpSet = Set(helpImageNames)
        let registrySet = Set(HelpScreenshotScenarioRegistry.imageNames)
        // Adding a Help image without a scenario (or vice versa) fails here.
        #expect(helpSet == registrySet)
        #expect(HelpScreenshotScenarioRegistry.scenarios.count == helpSet.count)
    }

    @Test func imageNamesAreUnique() {
        let names = HelpScreenshotScenarioRegistry.imageNames
        #expect(Set(names).count == names.count)
        // scenariosByImageName is built with uniqueKeys; sizes must match.
        #expect(HelpScreenshotScenarioRegistry.scenariosByImageName.count == names.count)
    }

    @Test func markerIDDerivesDeterministicallyFromImageName() {
        for scenario in HelpScreenshotScenarioRegistry.scenarios {
            let expected = "help.shot.ready." + scenario.imageName
            #expect(scenario.markerID == expected)
            #expect(HelpScreenshotScenarioRegistry.markerID(for: scenario.imageName) == expected)
        }
    }

    @Test func lookupResolvesEveryImageName() {
        for imageName in helpImageNames {
            let scenario = HelpScreenshotScenarioRegistry.scenario(for: imageName)
            #expect(scenario?.imageName == imageName)
        }
        #expect(HelpScreenshotScenarioRegistry.scenario(for: "does_not_exist") == nil)
    }

    @Test func launchEnvironmentSummaryIsDeterministicAndSorted() {
        for scenario in HelpScreenshotScenarioRegistry.scenarios {
            let summary = scenario.launchEnvironmentSummary
            // Recomputing yields the identical string (stable, sorted order).
            #expect(scenario.launchEnvironmentSummary == summary)
            let keys = scenario.launchEnvironment.keys.sorted()
            let expected = keys
                .map { "\($0)=\(scenario.launchEnvironment[$0]!)" }
                .joined(separator: " ")
            #expect(summary == expected)
        }
    }

    @Test func editorScenariosCarryTheEditorFixture() {
        // Home-menu shots need no media; every other scenario must preload the
        // local fixture so the editor is populated deterministically.
        for scenario in HelpScreenshotScenarioRegistry.scenarios {
            if scenario.targetScreen == .homeMenu {
                #expect(scenario.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] == nil)
            } else {
                #expect(
                    scenario.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] == "1",
                    "\(scenario.imageName) should preload the editor fixture"
                )
            }
        }
    }

    @Test func reachabilityStatusesAreStable() {
        // Honest, fixed split: the count of fully launch-reproducible shots must
        // not silently regress. Update this deliberately when a follow-up seam
        // lands.
        let launchReproducible = HelpScreenshotScenarioRegistry.scenarios.filter {
            $0.reachability.automationStatus == "launch_reproducible"
        }
        let followUp = HelpScreenshotScenarioRegistry.scenarios.filter {
            $0.reachability.automationStatus != "launch_reproducible"
        }
        #expect(launchReproducible.count + followUp.count == 39)
        // Any scenario still needing a seam must document it.
        for scenario in followUp {
            #expect(scenario.reachability.followUpNote?.isEmpty == false)
        }
    }
}
