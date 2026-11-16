import Combine
import Foundation
import SwiftUI

/// Live arming state for the clip cut-boundary ✕ (heal-join) controls.
///
/// Holds only what ``NLEClipCutBoundaryDeleteArmingPolicy`` needs to answer
/// "may this seam's ✕ commit right now?", plus the activation metadata the
/// join diagnostics attach so the next device run can read whether the tap
/// judgement and the post-cut grace actually fired.
///
/// One publish happens when a cut is created and one when its grace expires —
/// never per input frame.
@MainActor
final class NLEClipCutBoundaryDeleteArmingStore: ObservableObject {
    struct ActivationRecord: Equatable, Sendable {
        let seamFrame: Int
        let gesture: NLEClipCutBoundaryDeleteArmingPolicy.ActivationGesture
        let millisecondsSinceCut: Int
        let travelPoints: Double
    }

    static let shared = NLEClipCutBoundaryDeleteArmingStore()

    /// Bumped whenever the arming verdict may have changed, so SwiftUI
    /// surfaces re-evaluate the ✕ once at cut time and once at grace expiry.
    @Published private(set) var armingGeneration: UInt64 = 0

    private(set) var lastCreatedSeamFrame: Int?
    private(set) var lastCreatedAt: TimeInterval?
    private(set) var lastActivation: ActivationRecord?
    private var graceExpiryToken = UUID()

    init() {}

    /// Records that a cut boundary was just created at `seamFrame`, which
    /// disarms only that seam's ✕ for the policy's grace window.
    func noteCutCreated(seamFrame: Int, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        lastCreatedSeamFrame = seamFrame
        lastCreatedAt = now
        armingGeneration &+= 1
        let token = UUID()
        graceExpiryToken = token
        let interval = NLEClipCutBoundaryDeleteArmingPolicy.postCutGraceInterval
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
            guard let self, self.graceExpiryToken == token else { return }
            // Re-arm publish only; the verdict itself is always recomputed from
            // the clock, so a dropped publish can never leave a seam disarmed.
            self.armingGeneration &+= 1
        }
    }

    func isDeleteArmed(
        seamFrame: Int,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Bool {
        NLEClipCutBoundaryDeleteArmingPolicy.isDeleteArmed(
            seamFrame: seamFrame,
            lastCreatedSeamFrame: lastCreatedSeamFrame,
            lastCreatedAt: lastCreatedAt,
            now: now
        )
    }

    /// Records how the ✕ was driven for the join diagnostics.
    func noteActivation(
        seamFrame: Int,
        gesture: NLEClipCutBoundaryDeleteArmingPolicy.ActivationGesture,
        travelPoints: Double,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        lastActivation = ActivationRecord(
            seamFrame: seamFrame,
            gesture: gesture,
            millisecondsSinceCut: NLEClipCutBoundaryDeleteArmingPolicy.millisecondsSinceCut(
                lastCreatedAt: lastCreatedAt,
                now: now
            ),
            travelPoints: travelPoints
        )
    }

    /// One-shot read for the join logger: the metadata belongs to the join it
    /// caused, never to a later keyboard/menu-driven join.
    func consumeActivationRecord() -> ActivationRecord? {
        defer { lastActivation = nil }
        return lastActivation
    }
}

extension NLEClipCutBoundaryDeleteArmingStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \NLEClipCutBoundaryDeleteArmingStore.armingGeneration,
            \NLEClipCutBoundaryDeleteArmingStore._armingGeneration
        ]
    }
}
