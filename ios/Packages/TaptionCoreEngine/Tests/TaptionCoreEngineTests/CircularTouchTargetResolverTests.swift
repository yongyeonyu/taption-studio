import CoreGraphics
import Dispatch
import Testing
@testable import TaptionCoreEngine

@Suite("Circular touch target resolver")
struct CircularTouchTargetResolverTests {
    private typealias Resolver = CircularTouchTargetResolver

    @Test func thirtyPointFootprintUsesExactCircleAreaWhenContained() {
        let footprint = Resolver.TouchFootprint.thirtyPoint(center: .zero)
        let area = Resolver.intersectionArea(
            footprint: footprint,
            rect: CGRect(x: -20, y: -20, width: 40, height: 40)
        )

        #expect(abs(area - CGFloat.pi * 225) < 0.000_001)
    }

    @Test func partialQuarterIntersectionMatchesCircleGeometry() {
        let footprint = Resolver.TouchFootprint.thirtyPoint(center: .zero)
        let area = Resolver.intersectionArea(
            footprint: footprint,
            rect: CGRect(x: -15, y: -15, width: 15, height: 15)
        )

        #expect(abs(area - CGFloat.pi * 225 / 4) < 0.01)
    }

    @Test func maximumIntersectionWinsBeforeZOrderAndStableID() {
        let targets = [
            Resolver.RectTarget(
                stableID: "small",
                rect: CGRect(x: 10, y: -4, width: 10, height: 8),
                zOrder: 99
            ),
            Resolver.RectTarget(
                stableID: "large",
                rect: CGRect(x: -8, y: -8, width: 16, height: 16),
                zOrder: 0
            )
        ]

        let result = Resolver.resolve(center: .zero, targets: targets)
        #expect(result?.target.stableID == "large")
        #expect((result?.intersectionArea ?? 0) > 200)
    }

    @Test func equalAreaUsesHigherZThenStableIDRegardlessOfInputOrder() {
        let highZ = Resolver.RectTarget(
            stableID: "z-high",
            rect: CGRect(x: -5, y: -5, width: 10, height: 10),
            zOrder: 3
        )
        let lowZ = Resolver.RectTarget(
            stableID: "z-low",
            rect: CGRect(x: -5, y: -5, width: 10, height: 10),
            zOrder: 2
        )
        #expect(
            Resolver.resolve(center: .zero, targets: [lowZ, highZ])?.target.stableID
                == "z-high"
        )

        let idA = Resolver.RectTarget(
            stableID: "a",
            rect: CGRect(x: -5, y: -5, width: 10, height: 10),
            zOrder: 1
        )
        let idB = Resolver.RectTarget(
            stableID: "b",
            rect: CGRect(x: -5, y: -5, width: 10, height: 10),
            zOrder: 1
        )
        #expect(
            Resolver.resolve(center: .zero, targets: [idB, idA])?.target.stableID
                == "a"
        )
    }

    @Test func outsideAndInvalidFootprintsFailClosed() {
        let target = Resolver.RectTarget(
            stableID: "target",
            rect: CGRect(x: -5, y: -5, width: 10, height: 10),
            zOrder: 0
        )
        #expect(
            Resolver.resolve(
                footprint: .init(center: CGPoint(x: 100, y: 100), radius: 15),
                targets: [target]
            ) == nil
        )
        #expect(
            Resolver.resolve(
                footprint: .init(center: .zero, radius: 0),
                targets: [target]
            ) == nil
        )
        #expect(
            Resolver.resolve(
                footprint: .init(center: CGPoint(x: CGFloat.nan, y: 0), radius: 15),
                targets: [target]
            ) == nil
        )
        #expect(
            Resolver.intersectionArea(
                footprint: .init(center: CGPoint(x: 0, y: CGFloat.infinity), radius: 15),
                rect: target.rect
            ) == 0
        )
    }

    @Test func denseTargetSetStaysBoundedAndDeterministic() {
        let targets = (0..<2_000).map { index in
            Resolver.RectTarget(
                stableID: String(format: "target-%04d", index),
                rect: CGRect(
                    x: CGFloat(index % 100) - 50,
                    y: CGFloat(index / 100) - 10,
                    width: 8,
                    height: 8
                ),
                zOrder: index % 7
            )
        }
        let footprint = Resolver.TouchFootprint.thirtyPoint(center: .zero)
        let first = Resolver.resolve(
            footprint: footprint,
            targets: targets,
            maximumTargetCount: 256
        )
        let second = Resolver.resolve(
            footprint: footprint,
            targets: targets,
            maximumTargetCount: 256
        )

        #expect(first == second)
        #expect(first?.target.stableID.hasPrefix("target-") == true)
        #expect(
            Resolver.resolve(
                footprint: footprint,
                targets: targets,
                maximumTargetCount: 0
            ) == nil
        )
    }

    @Test func prefilteredEditorTargetsMeetThe240HzP95Budget() {
        let targets = (0..<16).map { index in
            Resolver.RectTarget(
                stableID: "target-\(index)",
                rect: CGRect(
                    x: CGFloat(index - 8) * 3,
                    y: CGFloat((index % 3) - 1) * 4,
                    width: 18,
                    height: 18
                ),
                zOrder: index
            )
        }
        let footprint = Resolver.TouchFootprint.thirtyPoint(center: .zero)

        for _ in 0..<32 {
            _ = Resolver.resolve(footprint: footprint, targets: targets)
        }

        var samples = [Double]()
        samples.reserveCapacity(256)
        for _ in 0..<256 {
            let start = DispatchTime.now().uptimeNanoseconds
            _ = Resolver.resolve(footprint: footprint, targets: targets)
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            samples.append(Double(elapsed) / 1_000_000)
        }
        samples.sort()
        let p95 = samples[Int(Double(samples.count - 1) * 0.95)]

        #expect(p95 <= 4.167)
    }
}
