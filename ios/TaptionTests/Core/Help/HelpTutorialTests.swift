import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpTutorialTests {

    // MARK: Helpers

    private func makeTopic(id: String, bulletCount: Int = 2) -> HelpTopic {
        HelpTopic(
            id: id,
            title: "Title \(id)",
            summary: "Goal \(id)",
            slides: (1...bulletCount).map { index in
                HelpSlide(
                    id: "\(id)-slide-\(index)",
                    imageName: index == 1 ? id.replacingOccurrences(of: "-", with: "_") : nil,
                    description: "Body \(index)",
                    clipName: index == 1 ? id : nil
                )
            }
        )
    }

    // MARK: Ordering

    @Test func stepsFollowDeclarationOrderAndNumberFromOne() {
        let ids = HelpTutorialCatalog.descriptors.map(\.id)
        // Declaration order is the tutorial order, so a reversed catalog must
        // still produce 1, 2, 3... following the descriptors.
        let steps = HelpTutorialCatalog.steps(from: ids.reversed().map { makeTopic(id: $0) })
        #expect(steps.map(\.id) == ids)
        #expect(steps.map(\.index) == Array(1...ids.count))
    }

    @Test func tutorialStartsOnTheHomeScreenAndEndsWithAFinishedEdit() {
        let ids = HelpTutorialCatalog.descriptors.map(\.id)
        #expect(ids.first == "help-tutorial-01-welcome")
        #expect(ids.last == "help-tutorial-28-finish")
        // The export steps must come after the editing steps, otherwise
        // following the tutorial in order cannot finish an edit.
        let editing = ids.firstIndex(of: "help-tutorial-14-select-and-edit")!
        let exporting = ids.firstIndex(of: "help-tutorial-25-export-video")!
        #expect(editing < exporting)
    }

    @Test func phasesAppearInDeliveryOrder() {
        let steps = HelpTutorialCatalog.descriptors.map { makeTopic(id: $0.id) }
        let phases = HelpTutorialCatalog.phases(from: HelpTutorialCatalog.steps(from: steps))
        #expect(phases == [.start, .navigate, .caption, .edit, .controls, .deliver])
    }

    // MARK: Degradation

    @Test func aCatalogWithoutTutorialTopicsKeepsTheReferenceLayout() {
        let reference = [
            makeTopic(id: "help-getting-started"),
            makeTopic(id: "help-timeline-navigation")
        ]
        #expect(HelpTutorialCatalog.steps(from: reference).isEmpty)
        #expect(HelpTutorialCatalog.steps(from: []).isEmpty)
    }

    @Test func aStepWithNoSlidesIsNotRendered() {
        let empty = HelpTopic(id: "help-tutorial-01-welcome", title: "t", summary: "s", slides: [])
        #expect(HelpTutorialCatalog.steps(from: [empty]).isEmpty)
    }

    // MARK: Cross-references

    @Test func everyGestureReferencePointsAtARealTouchWidgetSlide() {
        let declared = Set(HelpGestureAnimationPolicy.specs.map(\.slideID))
            .union(Set((1...34).map { "help-touch-widget-slide-\($0)" }))
        for descriptor in HelpTutorialCatalog.descriptors {
            for slideID in descriptor.gestureSlideIDs {
                #expect(declared.contains(slideID), "\(descriptor.id) references \(slideID)")
            }
        }
    }

    @Test func everyShortcutReferenceResolvesInTheKeyboardCatalog() {
        let known = Set(KeyboardShortcutCatalog.shortcuts.map(\.id))
        for descriptor in HelpTutorialCatalog.descriptors {
            for shortcutID in descriptor.shortcutIDs {
                #expect(known.contains(shortcutID), "\(descriptor.id) references \(shortcutID)")
            }
        }
    }

    @Test func stepIdentifiersAreUniqueAndPrefixed() {
        let ids = HelpTutorialCatalog.descriptors.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids {
            #expect(id.hasPrefix(HelpTutorialCatalog.stepPrefix))
        }
    }

    // MARK: Media

    @Test func screenshotIsOnlyUsedWhenTheAssetExists() {
        let step = HelpTutorialCatalog.steps(from: [makeTopic(id: "help-tutorial-01-welcome")]).first!
        #expect(step.screenshotName == "help_tutorial_01_welcome")
        #expect(step.clipName == "help-tutorial-01-welcome")
        #expect(HelpTutorialMediaPolicy.resolvedScreenshotName(for: step, assetExists: { _ in false }) == nil)
        #expect(HelpTutorialMediaPolicy.resolvedScreenshotName(for: step, assetExists: { _ in true })
            == "help_tutorial_01_welcome")
    }

    @Test func blankMediaNamesCollapseToNil() {
        let topic = HelpTopic(
            id: "help-tutorial-01-welcome",
            title: "t",
            summary: "s",
            slides: [HelpSlide(id: "s1", imageName: "   ", description: "d", clipName: " ")]
        )
        let step = HelpTutorialCatalog.steps(from: [topic]).first!
        #expect(step.screenshotName == nil)
        #expect(step.clipName == nil)
    }
}
