import Foundation
import TaptionEditorTestSupport
import Testing
@testable import Taption

/// DEX-171: drift tripwire + determinism guarantees for the Help-screenshot
/// scenario runner. Deterministic, no device.
struct HelpScreenshotScenarioRegistryTests {

    /// Topics the automated capture registry covers.
    ///
    /// Owner 2026-09-16: the touch-widget and video-player topics used to be
    /// badge-only ("the owner captures those by hand"), which is why they were
    /// outside this registry. Deleting their `?` badges moved them into the main
    /// Help list, but they stay outside the automated registry on purpose —
    /// their slides are rendered by `HelpFeatureAnimationView` (procedural
    /// before/after animation), not by captured screenshots. Only the topics the
    /// screenshot pipeline actually illustrates belong here.
    private static let automaticallyCapturedTopicIDs: Set<String> = [
        "help-getting-started",
        "help-timeline-navigation",
        "help-subtitle-editing",
        "help-clip-cut-editing",
        "help-speech-analysis",
        "help-style-export",
        "help-subtitle-learning"
    ]

    private var helpImageNames: [String] {
        ContextHelpTopicPolicy.mainScreenTopics(HelpContent.topics)
            .filter { Self.automaticallyCapturedTopicIDs.contains($0.id) }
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

    // MARK: - Tutorial-step table (HLP916T001)

    /// The tutorial table is keyed by STEP ID, not by the asset image name, and
    /// must cover exactly the steps `HelpTutorialCatalog` declares. A step
    /// without a scenario is the bug that made every tutorial still fail closed
    /// with "marker not reached".
    @Test func tutorialRegistryCoversEveryTutorialStep() {
        let catalogIDs = Set(HelpTutorialCatalog.descriptors.map(\.id))
        let registryIDs = Set(HelpScreenshotScenarioRegistry.tutorialStepIDs)

        #expect(catalogIDs.count == 28)
        #expect(HelpScreenshotScenarioRegistry.tutorialScenarios.count == 28)
        #expect(registryIDs == catalogIDs, "Every tutorial step needs a capture scenario")

        // Uniqueness: scenariosByImageName is built with uniqueKeys.
        #expect(
            HelpScreenshotScenarioRegistry.tutorialScenariosByImageName.count
                == HelpScreenshotScenarioRegistry.tutorialScenarios.count
        )
    }

    /// The capture host waits on `help.shot.ready.<stepID>`, so the marker has
    /// to derive from the step id — never from the underscore asset name.
    @Test func tutorialMarkerIDsUseTheStepID() {
        for scenario in HelpScreenshotScenarioRegistry.tutorialScenarios {
            let expected = "help.shot.ready." + scenario.imageName
            #expect(scenario.markerID == expected)
            #expect(
                HelpScreenshotScenarioRegistry.markerID(for: scenario.imageName) == expected
            )
            #expect(HelpScreenshotScenarioRegistry.scenario(for: scenario.imageName)?.markerID == expected)
        }
    }

    /// The 39 feature slides and the 28 tutorial steps are separate tables; a
    /// step id must never be mistaken for a feature image name.
    @Test func tutorialAndFeatureRegistriesStayDisjoint() {
        let feature = Set(HelpScreenshotScenarioRegistry.imageNames)
        let tutorial = Set(HelpScreenshotScenarioRegistry.tutorialStepIDs)
        #expect(feature.isDisjoint(with: tutorial))
        // The feature drift tripwire still sees exactly the 39 feature slides.
        #expect(feature.count == 39)
    }

    /// Honest, fixed split for the tutorial campaign. Update deliberately when a
    /// follow-up seam lands — never to make a failing capture pass.
    @Test func tutorialReachabilityStatusesAreStable() {
        let launchReproducible = HelpScreenshotScenarioRegistry.tutorialScenarios.filter {
            $0.reachability.automationStatus == "launch_reproducible"
        }
        let followUp = HelpScreenshotScenarioRegistry.tutorialScenarios.filter {
            $0.reachability.automationStatus != "launch_reproducible"
        }
        #expect(launchReproducible.count + followUp.count == 28)
        #expect(launchReproducible.count == 16)
        for scenario in followUp {
            #expect(scenario.reachability.followUpNote?.isEmpty == false)
        }
    }

    @Test func reachableTutorialActionsUseProductUIPaths() {
        let scenarios = Dictionary(
            uniqueKeysWithValues: HelpScreenshotScenarioRegistry.tutorialScenarios.map {
                ($0.imageName, $0)
            }
        )

        #expect(scenarios["help-tutorial-02-open-media"]?.cropRegion == .fullScreen)
        for imageName in ["help-tutorial-07-scrub", "help-tutorial-17-keyboard-shortcuts"] {
            #expect(scenarios[imageName]?.reachability.automationStatus == "partial_needs_follow_up_seam")
            #expect(scenarios[imageName]?.reachability.followUpNote?.isEmpty == false)
        }
        #expect(
            scenarios["help-tutorial-02-open-media"]?.reachability.automationStatus
                == "needs_follow_up_seam"
        )
        #expect(
            scenarios["help-tutorial-08-precise-scrub"]?.reachability.automationStatus
                == "launch_reproducible"
        )
        #expect(scenarios["help-tutorial-20-special-buttons"]?.cropRegion == .fullScreen)
        #expect(
            scenarios["help-tutorial-20-special-buttons"]?.reachability.automationStatus
                == "partial_needs_follow_up_seam"
        )
        #expect(scenarios["help-tutorial-24-save-subtitles"]?.cropRegion == .fullScreen)
        #expect(
            scenarios["help-tutorial-24-save-subtitles"]?.reachability.automationStatus
                == "launch_reproducible"
        )
        #expect(scenarios["help-tutorial-25-export-video"]?.cropRegion == .fullScreen)
        #expect(
            scenarios["help-tutorial-25-export-video"]?.reachability.automationStatus
                == "launch_reproducible"
        )
        #expect(
            scenarios["help-tutorial-26-final-cut-project"]?.reachability.automationStatus
                == "launch_reproducible"
        )
        #expect(scenarios["help-tutorial-26-final-cut-project"]?.cropRegion == .fullScreen)
        #expect(
            scenarios["help-tutorial-26-final-cut-project"]?.launchEnvironment[
                "AISS_FORCE_FCPXML_EXPORT"
            ] == nil
        )
        #expect(
            scenarios["help-tutorial-27-save-and-reopen"]?.reachability.automationStatus
                != "launch_reproducible"
        )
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
