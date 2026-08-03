import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine adaptive cache allocation")
struct AdaptiveCacheByteAllocationPolicyTests {
    @Test func consumerSharesNeverExceedTheSingleBudget() {
        for budget in [0, 1, 9_999, 10_000, 1_000_003, Int.max / 4] {
            let assigned = AdaptiveCacheConsumer.allCases.reduce(0) {
                $0 + AdaptiveCacheByteAllocationPolicy.byteLimit(
                    for: $1,
                    totalBudgetBytes: budget
                )
            }
            #expect(assigned <= max(0, budget))
        }
        #expect(
            AdaptiveCacheConsumer.allCases.reduce(0) { $0 + $1.basisPoints }
                == AdaptiveCacheByteAllocationPolicy.totalBasisPoints
        )
    }

    @Test func categorySharesEqualTheirConcreteOwners() {
        let budget = 1_000_000
        for category in AdaptiveCacheCategory.allCases {
            let concreteTotal = AdaptiveCacheConsumer.allCases
                .filter { $0.category == category }
                .reduce(0) {
                    $0 + AdaptiveCacheByteAllocationPolicy.byteLimit(
                        for: $1,
                        totalBudgetBytes: budget
                    )
                }
            #expect(
                concreteTotal == AdaptiveCacheByteAllocationPolicy.byteLimit(
                    for: category,
                    totalBudgetBytes: budget
                )
            )
        }
    }

    @Test func lodSelectionKeepsTheCoarsestEntriesUnderTheCap() {
        let retained = AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
            byteCounts: [800, 400, 200, 100],
            byteLimit: 350
        )
        #expect(retained == [2, 3])
    }
}
