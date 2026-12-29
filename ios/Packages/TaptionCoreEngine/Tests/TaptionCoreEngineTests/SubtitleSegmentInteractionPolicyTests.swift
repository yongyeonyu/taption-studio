import CoreGraphics
import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("Packaged subtitle-segment interaction")
struct SubtitleSegmentInteractionPolicyTests {
    private struct Row: Equatable, Sendable {
        let id: UUID
        let isSilence: Bool
    }

    @Test func horizontalTrimCannotBecomeReorderDuringSlowDrag() {
        var state = PackagedSubtitleBoundaryArrowLongPressState()
        state.begin(allowsReorder: true)
        for dx in [-5.0, -7.5, -10, -13.5] {
            state.observePreactivationTravel(CGSize(width: dx, height: 2.5))
        }
        let promoted = state.promoteIfArmed()
        #expect(!promoted)
        let completed = state.end()
        #expect(completed == .boundaryTrim)
    }

    @Test func bodyAndBoundaryLongPressShareOneGestureContract() {
        #expect(PackagedSubtitleSegmentLongPressPolicy.isEnabled)
        #expect(PackagedSubtitleSegmentLongPressPolicy.activationDuration == 0.4)
        #expect(PackagedSubtitleSegmentLongPressPolicy.maximumTouchTravel == 18)
        #expect(PackagedSubtitleSegmentLongPressPolicy.minimumHorizontalTranslation == 24)
        #expect(PackagedSubtitleSegmentLongPressPolicy.direction(for: -24) == .previous)
        #expect(PackagedSubtitleSegmentLongPressPolicy.direction(for: 24) == .next)
        #expect(PackagedSubtitleSegmentLongPressPolicy.direction(for: 23.99) == nil)
        #expect(PackagedSubtitleSegmentLongPressPolicy.direction(for: .nan) == nil)

        var state = PackagedSubtitleBoundaryArrowLongPressState()
        state.begin(allowsReorder: true)
        state.observePreactivationTravel(CGSize(width: 0, height: 18))
        let promoted = state.promoteIfArmed()
        #expect(promoted)
        #expect(state.route == .reorder)
        let completedReorder = state.end()
        #expect(completedReorder == .reorder)
        #expect(state.route == .idle)

        state.begin(allowsReorder: true)
        state.observePreactivationTravel(CGSize(width: 18.01, height: 0))
        let promotedAfterTravel = state.promoteIfArmed()
        #expect(!promotedAfterTravel)
        let completedTrim = state.end()
        #expect(completedTrim == .boundaryTrim)
        #expect(
            PackagedSubtitleBoundaryArrowLongPressState.inputRoute(for: .start)
                == "boundary_arrow_start"
        )
    }

    @Test func insertionTreatsSilenceAsAFirstClassOrderedRow() {
        let rows = makeRows()
        let ranges = makeRanges(rows)
        let destination = PackagedSubtitleSegmentReorderPolicy.insertionIndex(
            rows: rows,
            movingIndex: 0,
            cursorFrame: 25,
            direction: .next,
            includesSilenceRows: true,
            countsRightMoveByEndFrame: false,
            isSilence: \.isSilence,
            frameRange: { ranges[$0.id] }
        )
        #expect(destination == 2)

        let subtitlesOnly = PackagedSubtitleSegmentReorderPolicy.insertionIndex(
            rows: rows,
            movingIndex: 0,
            cursorFrame: 25,
            direction: .next,
            includesSilenceRows: false,
            countsRightMoveByEndFrame: false,
            isSilence: \.isSilence,
            frameRange: { ranges[$0.id] }
        )
        #expect(subtitlesOnly == 1)
        #expect(
            PackagedSubtitleSegmentReorderPolicy.insertionIndex(
                rows: rows,
                movingIndex: 2,
                cursorFrame: 20,
                direction: nil,
                includesSilenceRows: true,
                countsRightMoveByEndFrame: true,
                isSilence: \.isSilence,
                frameRange: { ranges[$0.id] }
            ) == 2
        )
    }

    @Test func reorderPreservesRealAndSilenceIdentityAndDuration() {
        let rows = makeRows()
        let ranges = makeRanges(rows)
        let result = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 0,
            destinationIndex: 2,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(
                    startFrame: $0,
                    endFrame: $1
                )
            }
        )

        #expect(result.didAdjust)
        requireSendable(result)
        #expect(result.rows.map(\.id) == [rows[1].id, rows[2].id, rows[0].id])
        #expect(result.affectedSegmentIDs == Set(rows.map(\.id)))
        for row in rows {
            let before = try! #require(ranges[row.id])
            let after = result.changedRanges[row.id] ?? before
            #expect(after.durationFrames == before.durationFrames)
        }
        #expect(result.changedRanges[rows[1].id]?.startFrame == 0)
        #expect(result.changedRanges[rows[2].id]?.startFrame == 10)
        #expect(result.changedRanges[rows[0].id]?.startFrame == 20)

        let noOp = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 1,
            destinationIndex: 1,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(startFrame: $0, endFrame: $1)
            }
        )
        #expect(!noOp.didAdjust)
        #expect(noOp.changedRanges.isEmpty)
        #expect(noOp.rows == rows)
    }

    @Test func frameRangeFailsClosedAtIntegerLimits() {
        let maximum = PackagedSubtitleSegmentFrameRange(
            startFrame: .max,
            endFrame: .max
        )
        #expect(maximum.startFrame == .max)
        #expect(maximum.endFrame == .max)
        #expect(maximum.durationFrames == 0)

        let clamped = PackagedSubtitleSegmentFrameRange(
            startFrame: -1,
            endFrame: -1
        )
        #expect(clamped.startFrame == 0)
        #expect(clamped.endFrame == 1)
    }

    @Test func reorderPreservesZeroDurationSilenceIdentity() {
        let leading = Row(id: UUID(), isSilence: false)
        let collapsedSilence = Row(id: UUID(), isSilence: true)
        let trailing = Row(id: UUID(), isSilence: false)
        let rows = [leading, collapsedSilence, trailing]
        let ranges = [
            leading.id: PackagedSubtitleSegmentFrameRange(
                startFrame: 0,
                endFrame: 10
            ),
            collapsedSilence.id: PackagedSubtitleSegmentFrameRange(
                startFrame: 10,
                endFrame: 10,
                allowsZeroDuration: true
            ),
            trailing.id: PackagedSubtitleSegmentFrameRange(
                startFrame: 10,
                endFrame: 20
            )
        ]

        let result = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 1,
            destinationIndex: 2,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(
                    startFrame: $0,
                    endFrame: $1,
                    allowsZeroDuration: $0 == $1
                )
            }
        )

        #expect(result.didAdjust)
        #expect(result.rows.map(\.id) == [leading.id, trailing.id, collapsedSilence.id])
        #expect(result.changedRanges[collapsedSilence.id] == .init(
            startFrame: 20,
            endFrame: 20,
            allowsZeroDuration: true
        ))
    }

    @Test func reorderOverflowFailsClosedWithoutPartialRanges() {
        let first = Row(id: UUID(), isSilence: false)
        let second = Row(id: UUID(), isSilence: true)
        let rows = [first, second]
        let terminalRange = PackagedSubtitleSegmentFrameRange(
            startFrame: Int.max - 1,
            endFrame: Int.max
        )
        let ranges = [first.id: terminalRange, second.id: terminalRange]

        let result = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 0,
            destinationIndex: 1,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(
                    startFrame: $0,
                    endFrame: $1,
                    allowsZeroDuration: $0 == $1
                )
            }
        )

        #expect(!result.didAdjust)
        #expect(result.rows == rows)
        #expect(result.changedRanges.isEmpty)
        #expect(result.affectedSegmentIDs.isEmpty)
    }

    @Test func leadingTrailingAndAdjacentSilenceRemainIndependentRows() {
        let leading = Row(id: UUID(), isSilence: true)
        let first = Row(id: UUID(), isSilence: false)
        let adjacentA = Row(id: UUID(), isSilence: true)
        let adjacentB = Row(id: UUID(), isSilence: true)
        let trailing = Row(id: UUID(), isSilence: true)
        let rows = [leading, first, adjacentA, adjacentB, trailing]
        let ranges = Dictionary(uniqueKeysWithValues: rows.enumerated().map {
            offset, row in
            (
                row.id,
                PackagedSubtitleSegmentFrameRange(
                    startFrame: offset * 10,
                    endFrame: (offset + 1) * 10
                )
            )
        })

        let result = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 0,
            destinationIndex: 4,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(startFrame: $0, endFrame: $1)
            }
        )

        #expect(result.rows.map(\.id) == [first.id, adjacentA.id, adjacentB.id, trailing.id, leading.id])
        #expect(result.rows.filter(\.isSilence).count == 4)
        #expect(Set(result.rows.map(\.id)) == Set(rows.map(\.id)))
        for row in rows {
            let before = try! #require(ranges[row.id])
            let after = result.changedRanges[row.id] ?? before
            #expect(after.durationFrames == before.durationFrames)
        }
    }

    @Test func returningToTheSourceRangePublishesThenReleasesAsNoOp() {
        #expect(
            PackagedSubtitleSegmentReorderPolicy.shouldPublishUpdate(
                direction: nil,
                targetStartFrame: 100,
                sourceStartFrame: 100,
                priorUpdateCount: 1
            )
        )
        #expect(
            !PackagedSubtitleSegmentReorderPolicy.shouldPublishUpdate(
                direction: nil,
                targetStartFrame: 100,
                sourceStartFrame: 100,
                priorUpdateCount: 0
            )
        )
    }

    @Test func reorderReadsEachCrossedIdentityOnceEvenWithMissingTiming() {
        let first = Row(id: UUID(), isSilence: false)
        let missing = Row(id: UUID(), isSilence: true)
        let last = Row(id: UUID(), isSilence: false)
        let rows = [first, missing, last]
        let ranges = [
            first.id: PackagedSubtitleSegmentFrameRange(startFrame: 2, endFrame: 7),
            last.id: PackagedSubtitleSegmentFrameRange(startFrame: 9, endFrame: 12)
        ]
        var reads = 0
        let result = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows, ranges: ranges, movingIndex: 0, destinationIndex: 2,
            materializeRows: false,
            id: { row in
                reads += 1
                return row.id
            },
            frameRange: { $0 },
            makeFrameRange: { PackagedSubtitleSegmentFrameRange(startFrame: $0, endFrame: $1) }
        )
        #expect(reads == rows.count)
        #expect(result.rows.map(\.id) == rows.map(\.id))
        #expect(result.affectedSegmentIDs == Set(rows.map(\.id)))
        #expect(result.changedRanges[missing.id] == nil)
        #expect(result.changedRanges[last.id]?.startFrame == 2)
        #expect(result.changedRanges[first.id]?.startFrame == 5)
    }

    @Test func longProjectReorderReportsThe240HzWorkBudget() {
        let rowCount = 1_288
        let rows = (0..<rowCount).map { offset in
            Row(id: UUID(), isSilence: offset.isMultiple(of: 3))
        }
        let ranges = Dictionary(uniqueKeysWithValues: rows.enumerated().map {
            offset, row in
            (
                row.id,
                PackagedSubtitleSegmentFrameRange(
                    startFrame: offset * 30,
                    endFrame: (offset + 1) * 30
                )
            )
        })
        var checksum = 0
        let samples = (0..<40).map { _ -> Double in
            let start = ProcessInfo.processInfo.systemUptime
            let result = PackagedSubtitleSegmentReorderPolicy.reorder(
                rows: rows,
                ranges: ranges,
                movingIndex: 0,
                destinationIndex: rowCount - 1,
                materializeRows: false,
                id: \.id,
                frameRange: { $0 },
                makeFrameRange: {
                    PackagedSubtitleSegmentFrameRange(
                        startFrame: $0,
                        endFrame: $1
                    )
                }
            )
            checksum ^= result.changedRanges.count
            return (ProcessInfo.processInfo.systemUptime - start) * 1_000
        }.sorted()
        let p50 = percentile(samples, fraction: 0.50)
        let p95 = percentile(samples, fraction: 0.95)
        let maximum = samples.last ?? 0
        let budget = InteractionFrameBudgetPolicy.budgetMilliseconds()
        print(
            "SUBTITLE_REORDER_PERF row_count=\(rowCount) "
                + "samples=\(samples.count) p50_ms=\(p50) "
                + "p95_ms=\(p95) max_ms=\(maximum) budget_ms=\(budget) "
                + "checksum=\(checksum)"
        )
        #if DEBUG
        #expect(samples.count == 40)
        #else
        #expect(p95 <= budget)
        #expect(maximum <= budget)
        #endif
    }

    @Test func operationInventoryKeepsSideEffectsInTheAppAdapter() {
        #expect(Set(PackagedSubtitleSegmentOperation.allCases) == [
            .select, .trim, .reorder, .split, .merge, .overwrite, .delete,
            .silenceAdd, .cancel
        ])
        #expect(
            PackagedSubtitleSegmentOperationPolicy.contract(for: .reorder)
                == .init(
                    updatesVisibleStatePerInput: true,
                    commitsDocumentOnRelease: true,
                    requiresExplicitConfirmation: false,
                    supportsSilenceSegment: true
                )
        )
        #expect(
            PackagedSubtitleSegmentOperationPolicy.contract(for: .overwrite)
                .requiresExplicitConfirmation
        )
        #expect(
            !PackagedSubtitleSegmentOperationPolicy.contract(for: .split)
                .supportsSilenceSegment
        )
    }

    @Test func outsideDismissAndSilenceHighlightAreTimerFreePolicies() {
        var dismissState = PackagedSubtitleOutsideDismissTouchState()
        let firstBegin = dismissState.begin()
        let duplicateBegin = dismissState.begin()
        #expect(firstBegin)
        #expect(!duplicateBegin)
        dismissState.end()
        let nextBegin = dismissState.begin()
        #expect(nextBegin)

        let silence = PackagedSubtitleSegmentVisualPolicy.resolve(
            isSilence: true,
            isPlayheadContained: true,
            isSelected: false,
            isEditing: false
        )
        #expect(silence.isHighlighted)
        #expect(silence.retainsSilenceFill)
        #expect(silence.usesRealSubtitleHighlightOutline)

        let idleSilence = PackagedSubtitleSegmentVisualPolicy.resolve(
            isSilence: true,
            isPlayheadContained: false,
            isSelected: false,
            isEditing: false
        )
        #expect(!idleSilence.usesRealSubtitleHighlightOutline)
    }

    private func makeRows() -> [Row] {
        [
            Row(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, isSilence: false),
            Row(id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, isSilence: true),
            Row(id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!, isSilence: false)
        ]
    }

    private func makeRanges(
        _ rows: [Row]
    ) -> [UUID: PackagedSubtitleSegmentFrameRange] {
        Dictionary(uniqueKeysWithValues: rows.enumerated().map { offset, row in
            (
                row.id,
                PackagedSubtitleSegmentFrameRange(
                    startFrame: offset * 10,
                    endFrame: (offset + 1) * 10
                )
            )
        })
    }

    private func requireSendable<T: Sendable>(_: T) {}

    private func percentile(_ samples: [Double], fraction: Double) -> Double {
        guard !samples.isEmpty else { return 0 }
        let index = min(
            samples.count - 1,
            max(0, Int((Double(samples.count - 1) * fraction).rounded()))
        )
        return samples[index]
    }
}
