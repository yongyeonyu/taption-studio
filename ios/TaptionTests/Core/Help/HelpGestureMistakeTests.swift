import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpGestureMistakeTests {
    private static let mistakes = HelpGestureMistakeCatalog.all

    private func mistake(_ id: String) throws -> HelpGestureMistake {
        try #require(HelpGestureMistakeCatalog.mistake(for: id))
    }

    private func samples(_ spec: HelpGestureSpec) -> [TimeInterval] {
        stride(from: 0, through: spec.duration, by: 0.02).map { $0 }
    }

    @Test func everyMistakeHasItsCorrectGestureAndAPage() {
        let pageIDs = Set(HelpFocusedCatalog.pages(in: .mistakes).map(\.id))
        #expect(Self.mistakes.count == 3)
        for mistake in Self.mistakes {
            #expect(HelpGestureSpecCatalog.spec(for: mistake.correctSpecID) != nil, "\(mistake.id)")
            #expect(pageIDs.contains(mistake.id), "\(mistake.id)")
            #expect(mistake.spec.phases.first?.start == 0 && mistake.spec.phases.last?.end == mistake.spec.duration)
            for (previous, next) in zip(mistake.spec.phases, mistake.spec.phases.dropFirst()) {
                #expect(previous.end == next.start, "\(mistake.id)")
            }
        }
    }

    @Test func thresholdsMatchTheCorrectGesture() throws {
        for mistake in Self.mistakes {
            let correct = try #require(HelpGestureSpecCatalog.spec(for: mistake.correctSpecID))
            for threshold in mistake.spec.thresholds {
                #expect(correct.threshold(threshold.id) == threshold.value, "\(mistake.id) \(threshold.id)")
            }
        }
    }

    @Test func movingBeforeTheHoldNeverTurnsOnSlowSearch() throws {
        let spec = try mistake("help-mistake-slow-search-moved").spec
        let contact = try #require(spec.contacts.first)
        let origin = contact.position(at: contact.down)
        let hold = try #require(spec.threshold(.slowSearchHoldSeconds))
        let radius = try #require(spec.threshold(.slowSearchStationaryPoints))
        // The finger leaves the stationary circle before the hold completes.
        let leaves = samples(spec).first { time in
            let point = contact.position(at: time)
            return contact.isDown(at: time) && hypot(point.x - origin.x, point.y - origin.y) > radius
        }
        #expect((leaves ?? .infinity) < contact.down + hold)
        #expect(samples(spec).allSatisfy { spec.frame(at: $0).value(.slowRate) == 0 })
    }

    @Test func aHeldTwoFingerTouchNeverUndoes() throws {
        let spec = try mistake("help-mistake-undo-held").spec
        let limit = try #require(spec.threshold(.multiFingerTapSeconds))
        #expect(spec.contacts.count == 2)
        #expect(spec.contacts.allSatisfy { $0.up - $0.down > limit })
        #expect(samples(spec).allSatisfy { spec.frame(at: $0).value(.result) == 0 })
    }

    @Test func liftingBeforeTheCatchNeverSplits() throws {
        let spec = try mistake("help-mistake-clip-slice-short").spec
        let catchTravel = try #require(spec.threshold(.sliceCatchTravelPoints))
        for contact in spec.contacts {
            let start = contact.position(at: contact.down)
            let travel = contact.path.map { abs($0.point.y - start.y) }.max() ?? 0
            #expect(travel < catchTravel)
        }
        #expect(samples(spec).allSatisfy { spec.frame(at: $0).value(.splitResult) == 0 })
        #expect(samples(spec).allSatisfy { spec.frame(at: $0).value(.beanState) < 2 })
    }

    @Test func everyMistakeHasCopyWithItsPlaceholders() {
        for language in [HelpLanguage.english, .korean] {
            let copy = HelpGuideCopy(localization: AppUILocalization(language: language))
            for mistake in Self.mistakes {
                #expect(copy.text(mistake.spec.titleKey) != nil, "\(mistake.id) \(language)")
                for (index, phase) in mistake.spec.phases.enumerated() {
                    let text = copy.text(mistake.spec.phaseKey(index))
                    #expect(text != nil, "\(mistake.id) phase \(index + 1) \(language)")
                    for name in phase.values.keys {
                        #expect(text?.contains("{\(name)}") == true, "\(mistake.id) phase \(index + 1) {\(name)} \(language)")
                    }
                }
            }
        }
    }
}
