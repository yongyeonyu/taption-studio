import Foundation
import Testing
import UIKit
@testable import Taption

struct HelpGestureAnimationTests {
    @Test @MainActor func generatedGestureHandAssetsArePresentInTheBuiltBundle() {
        #expect(HelpGestureHandAssets.all == [
            "HelpGestureHandOne",
            "HelpGestureHandTwo",
            "HelpGestureHandThree"
        ])
        for name in HelpGestureHandAssets.all {
            let image = UIImage(named: name)
            #expect(image != nil)
            #expect(image?.size.width ?? 0 > 0)
            #expect(image?.size.height ?? 0 > 0)
        }
    }

    @Test func touchWidgetSlidesHaveUniqueDeterministicAnimationSpecs() {
        let specs = HelpGestureAnimationPolicy.specs

        #expect(specs.count == 33)
        #expect(Set(specs.map(\.slideID)).count == specs.count)
        #expect(Set(specs.map(\.action)).count == specs.count)

        for spec in specs {
            #expect(spec.durationSeconds >= HelpGestureAnimationPolicy.minimumDuration)
            #expect(spec.durationSeconds <= HelpGestureAnimationPolicy.maximumDuration)
            #expect(
                HelpGestureAnimationPolicy.spec(for: spec.slideID) == spec
            )
        }
    }

    @Test func everyTouchWidgetAnimationUsesExactlyTwelveStepsPerSecond() {
        for spec in HelpGestureAnimationPolicy.specs {
            let frameCount = HelpGestureAnimationPolicy.frameCount(
                for: spec.durationSeconds
            )
            let frames = (0..<frameCount).map { index in
                HelpGestureAnimationPolicy.frame(
                    at: Double(index) * HelpGestureAnimationPolicy.frameDuration,
                    duration: spec.durationSeconds,
                    loops: false,
                    isPlaying: true,
                    completed: false
                )
            }

            #expect(frameCount == Int(spec.durationSeconds * 12))
            #expect(Set(frames.map(\.index)).count == frameCount)
            #expect(frames.first?.index == 0)
            #expect(frames.last?.index == frameCount - 1)
            #expect(frames.last?.progress == 1)
        }
    }

    @Test func oneShotReachesAndRetainsTerminalFrame() {
        let duration = HelpGestureAnimationPolicy.specs[0].durationSeconds

        let start = HelpGestureAnimationPolicy.frame(
            at: 0,
            duration: duration,
            loops: false,
            isPlaying: false,
            completed: false
        )
        let terminal = HelpGestureAnimationPolicy.frame(
            at: duration,
            duration: duration,
            loops: false,
            isPlaying: true,
            completed: false
        )
        let retained = HelpGestureAnimationPolicy.frame(
            at: 0,
            duration: duration,
            loops: false,
            isPlaying: false,
            completed: true
        )

        #expect(start.index == 0)
        #expect(start.isTerminal == false)
        #expect(terminal.isTerminal)
        #expect(terminal.progress == 1)
        #expect(retained == terminal)
    }

    @Test func loopingRestartsAtTheFirstFrameWithoutAStaleTerminalState() {
        let duration = HelpGestureAnimationPolicy.specs[3].durationSeconds

        let beforeLoop = HelpGestureAnimationPolicy.frame(
            at: duration - HelpGestureAnimationPolicy.frameDuration,
            duration: duration,
            loops: true,
            isPlaying: false,
            completed: true
        )
        let loopStart = HelpGestureAnimationPolicy.frame(
            at: duration,
            duration: duration,
            loops: true,
            isPlaying: false,
            completed: true
        )
        let nextFrame = HelpGestureAnimationPolicy.frame(
            at: duration + HelpGestureAnimationPolicy.frameDuration + 0.0001,
            duration: duration,
            loops: true,
            isPlaying: false,
            completed: true
        )

        #expect(beforeLoop.index == beforeLoop.count - 1)
        #expect(loopStart.index == 0)
        #expect(loopStart.isTerminal == false)
        #expect(nextFrame.index == 1)
    }

    @Test func invalidDurationsAreClampedToTheOneToThreeSecondContract() {
        #expect(HelpGestureAnimationPolicy.frameCount(for: 0) == 12)
        #expect(HelpGestureAnimationPolicy.frameCount(for: 4) == 36)
        #expect(HelpGestureAnimationPolicy.frameCount(for: .infinity) == 36)
    }

    @Test func everySpecialButtonCatalogActionHasOneHelpAnimationSlide() {
        let slideByButton: [SpecialButtonCatalog: String] = [
            .skipBoundaries: "help-touch-widget-slide-9",
            .stepFrames: "help-touch-widget-slide-20",
            .playPause: "help-touch-widget-slide-21",
            .loopPlayback: "help-touch-widget-slide-22",
            .alignTiming: "help-touch-widget-slide-23",
            .cutSubtitle: "help-touch-widget-slide-24",
            .cutClip: "help-touch-widget-slide-25",
            .eraseSelection: "help-touch-widget-slide-26",
            .lassoSelection: "help-touch-widget-slide-27",
            .spellCorrection: "help-touch-widget-slide-28",
            .translateEnglish: "help-touch-widget-slide-29",
            .editMode: "help-touch-widget-slide-30",
            .saveProject: "help-touch-widget-slide-31",
            .microphone: "help-touch-widget-slide-32",
            .undo: "help-touch-widget-slide-33",
            .redo: "help-touch-widget-slide-34"
        ]

        #expect(slideByButton.count == SpecialButtonCatalog.allCases.count)
        #expect(Set(slideByButton.values).count == slideByButton.count)
        for slideID in slideByButton.values {
            #expect(HelpGestureAnimationPolicy.spec(for: slideID) != nil)
        }
    }

    @Test func offscreenSlidesStayPausedAcrossSceneReactivation() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/Components/Help/HelpTouchWidgetGestureIllustration.swift"
                ),
            encoding: .utf8
        )

        #expect(source.contains("@State private var isOnScreen = false"))
        #expect(source.contains("guard isOnScreen else { return }"))
        #expect(source.contains("isOnScreen && scenePhase == .active"))
    }
}
