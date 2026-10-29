import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpSegmentSpecTests {
    private static let specs = HelpSegmentSpecCatalog.all

    private func scene(_ spec: HelpGestureSpec) -> HelpSegmentScene? {
        if case .segments(let scene) = spec.scene { return scene }
        return nil
    }

    private func samples(_ spec: HelpGestureSpec) -> [TimeInterval] {
        stride(from: 0, through: spec.duration, by: 0.05).map { $0 }
    }

    @Test func everySegmentSpecBelongsToASegmentPage() {
        let pageIDs = Set(HelpFocusedCatalog.pages(in: .segmentEditing).map(\.id))
        #expect(!Self.specs.isEmpty)
        #expect(Set(Self.specs.map(\.id)).count == Self.specs.count)
        for spec in Self.specs {
            let stepID = spec.id.replacingOccurrences(of: "help-segment-", with: "")
            #expect(pageIDs.contains(stepID), "\(spec.id) has no segment page")
            #expect(HelpSegmentSpecCatalog.spec(forStep: stepID) == spec)
            #expect(scene(spec) != nil, "\(spec.id) is not a segment scene")
        }
    }

    @Test func everySegmentPageIsDrawnNotCaptured() throws {
        for page in HelpFocusedCatalog.pages(in: .segmentEditing) where page.content != .splitComparison {
            let spec = try #require(HelpSegmentSpecCatalog.spec(forStep: page.id), "\(page.id) has no scene")
            let scene = try #require(scene(spec))
            #expect(spec.stage.height == scene.stageHeight, "\(spec.id)")
        }
    }

    @Test func phasesAreContiguousAndCoverTheWholeLoop() {
        for spec in Self.specs {
            #expect(spec.phases.first?.start == 0, "\(spec.id)")
            #expect(spec.phases.last?.end == spec.duration, "\(spec.id)")
            for (previous, next) in zip(spec.phases, spec.phases.dropFirst()) {
                #expect(previous.end == next.start, "\(spec.id)")
            }
        }
    }

    @Test func everythingStaysOnTheStageAndInsideTheLoop() throws {
        for spec in Self.specs {
            let scene = try #require(scene(spec))
            for contact in spec.contacts {
                #expect(contact.down >= 0 && contact.up <= spec.duration, "\(spec.id)")
                for waypoint in contact.path {
                    #expect((0...spec.stage.width).contains(waypoint.point.x), "\(spec.id)")
                    #expect((0...spec.stage.height).contains(waypoint.point.y), "\(spec.id)")
                }
            }
            for time in samples(spec) {
                for block in scene.blocks {
                    let start = block.start.value(at: time)
                    let end = block.end.value(at: time)
                    #expect(start >= HelpSegmentStageLayout.contentMinX && end <= HelpSegmentStageLayout.clipRow.maxX, "\(spec.id) t=\(time)")
                    #expect(start <= end, "\(spec.id) t=\(time)")
                }
            }
        }
    }

    @Test func resizeMovesOneEdgeThenTheSharedBoundaryAndKeepsTheOuterEdge() throws {
        let spec = try #require(HelpSegmentSpecCatalog.spec(forStep: "guide-04-04-resize"))
        let scene = try #require(scene(spec))
        let subtitles = scene.blocks.filter { $0.track == .subtitle }
        #expect(subtitles.count == 2)
        let first = subtitles[0]
        let second = subtitles[1]
        for time in samples(spec) {
            // The two subtitles touch for the whole loop: one shared boundary.
            #expect(first.end.value(at: time) == second.start.value(at: time), "t=\(time)")
            #expect(second.end.value(at: time) == second.end.value(at: 0), "t=\(time)")
        }
        #expect(first.start.value(at: spec.duration) < first.start.value(at: 0))
        #expect(first.end.value(at: spec.duration) > first.end.value(at: 0))
        // The edge moves only while its handle is held.
        let arrow = try #require(scene.handles.first { $0.kind == .arrowStart })
        let diamond = try #require(scene.handles.first { $0.kind == .diamond })
        for time in samples(spec) {
            if arrow.active.value(at: time) < 0.5, diamond.active.value(at: time) < 0.5 {
                let next = min(time + 0.05, spec.duration)
                if arrow.active.value(at: next) < 0.5, diamond.active.value(at: next) < 0.5 {
                    #expect(first.start.value(at: time) == first.start.value(at: next), "t=\(time)")
                    #expect(first.end.value(at: time) == first.end.value(at: next), "t=\(time)")
                }
            }
        }
    }

    @Test func everySegmentSpecHasEnglishAndKoreanCopy() {
        for language in [HelpLanguage.english, .korean] {
            let copy = HelpGuideCopy(localization: AppUILocalization(language: language))
            for spec in Self.specs {
                #expect(copy.text(spec.titleKey) != nil, "\(spec.id) title \(language)")
                for index in spec.phases.indices {
                    #expect(copy.text(spec.phaseKey(index)) != nil, "\(spec.id) phase \(index + 1) \(language)")
                }
            }
        }
    }
}
