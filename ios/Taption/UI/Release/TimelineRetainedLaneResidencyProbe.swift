import Foundation
import SwiftUI
import UIKit

/// D-3 discriminator: is a timeline handle's XCUI frame wrong because the
/// accessibility conversion is wrong, or because the RESIDENT PAGE the handle
/// is drawn into lags the live translation?
///
/// 663 already proved the conversion itself is exact
/// (`TimelineRetainedSurfaceAccessibilityFrameTests`), so the only surviving
/// hypothesis for the `{-5481.5, ...}` retime/trim handle frame is a stale
/// resident page: the retained host re-materializes only when the
/// materialization identity changes, while the CALayer translation keeps
/// moving on every input frame.
///
/// Geometry of that split (all values in the retained host's own terms):
///
///   drawn host x  = contentX - residentOriginX(drawn)
///   layer tx      = visualOffsetX(liveContentOffsetX) + residentOriginX(installed)
///   screen minX   = contentX + visualOffsetX(live)
///                 + (residentOriginX(installed) - residentOriginX(drawn))
///
/// The two origins cancel while the page is aligned, which is why the settled
/// and live routes both pass in the 663 suite. They stop cancelling exactly
/// when the hosted SwiftUI root still carries the previous resident window
/// while the layer/bounds already carry the new one — and then the reported
/// accessibility frame is off by the whole page drift, which is thousands of
/// points at editor zoom levels.
///
/// This file only MEASURES that. Nothing here changes the render path, the
/// materialization gate or any published state.
///
/// The measurement is deliberately a single joint record. Reading the resident
/// identity, the resident page offset and the live offset from three separate
/// rows cannot be joined: the values move between reads, so a three-row trail
/// can prove nothing about the instant XCUI sampled the frame.
nonisolated struct TimelineRetainedLaneResidencySample: Equatable {
    /// Lane role (`subtitle_frame_track`, `waveform_panel`, ...).
    let role: String
    /// Identity of the page currently RESIDENT — captured when the retained
    /// host last re-materialized this subtree, not when the canvas body last
    /// ran. This is the "which page is on screen" half of the question.
    let residentMaterializationDigest: String
    /// The viewport content offset the resident page was built for.
    let residentContentOffsetX: CGFloat
    /// Resident window origin implied by `residentContentOffsetX`.
    let residentOriginX: CGFloat
    /// Resident window width implied by `residentContentOffsetX`.
    let residentWidth: CGFloat
    /// Content x the probe was laid out at inside the resident page.
    let probeContentX: CGFloat
    /// Screen-space minX the probe reports through the identical UIKit
    /// conversion the accessibility server applies to view-backed elements.
    let probeScreenMinX: CGFloat
    /// Affine `tx` measured on the retained host's own content view at the
    /// same instant, i.e. the live translation actually on the GPU.
    let hostTranslationX: CGFloat
    /// Measured width of the retained host's content view.
    let hostResidentWidth: CGFloat
    /// The render clock's current sampled content offset — the LIVE value the
    /// translation is being driven from, read in this same call.
    let liveContentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    /// Fail-closed flag. `false` means at least one term could not be
    /// measured; every derived number below must then be ignored rather than
    /// read as zero drift.
    let isResolved: Bool
    /// Which rule matched the retained ancestor, or why none did.
    let ancestorMatch: String
}

nonisolated enum TimelineRetainedLaneResidencyPolicy {
    /// Sentinel used for every unmeasurable term so a reader can never mistake
    /// an unresolved probe for an aligned page.
    static let unresolvedValue = CGFloat.nan

    static func digest(
        _ identity: TimelineLiveSurfaceMaterializationIdentity
    ) -> String {
        var hasher = Hasher()
        hasher.combine(identity)
        return String(
            format: "m%d.c%d.t%d.d%llu.h%016llx",
            identity.materializationFrame,
            identity.committedFrame,
            identity.totalFrames,
            identity.documentVersion,
            UInt64(bitPattern: Int64(hasher.finalize()))
        )
    }

    /// Resident window origin for a given viewport offset, using the shipping
    /// geometry so the probe can never drift from the render path it measures.
    static func residentOriginX(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ).originX
    }

    static func residentWidth(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: contentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ).width
    }

    /// Screen minX an aligned retained page reports for `contentX`: the two
    /// resident origins cancel and only the visual offset survives.
    static func alignedScreenMinX(
        contentX: CGFloat,
        liveContentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        contentX
            + TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: liveContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth
            )
    }

    /// Screen minX when the DRAWN page still belongs to
    /// `residentContentOffsetX` while the layer translation already belongs to
    /// `liveContentOffsetX`. This is the D-3 hypothesis expressed as one
    /// closed-form value.
    static func staleResidentScreenMinX(
        contentX: CGFloat,
        residentContentOffsetX: CGFloat,
        liveContentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let drawnOriginX = residentOriginX(
            contentOffsetX: residentContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
        let installedOriginX = residentOriginX(
            contentOffsetX: liveContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
        let hostTranslationX = TimelineRetainedContentLayerGeometry
            .visualOffsetX(
                contentOffsetX: liveContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth
            ) + installedOriginX
        return contentX - drawnOriginX + hostTranslationX
    }

    /// Signed page drift in points: `installed - drawn`. Zero means the two
    /// resident windows agree and the accessibility frame is trustworthy.
    static func residentPageDriftX(
        residentContentOffsetX: CGFloat,
        liveContentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        residentOriginX(
            contentOffsetX: liveContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ) - residentOriginX(
            contentOffsetX: residentContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
    }

    /// Drift derived from what was actually MEASURED, not from what the app
    /// believes: `measured screen minX - aligned screen minX`.
    ///
    /// Returns `nil` when any term is unusable, so an unresolved probe can
    /// never be reported as "drift 0".
    static func measuredDriftX(
        probeContentX: CGFloat,
        probeScreenMinX: CGFloat,
        liveContentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat? {
        guard probeContentX.isFinite,
              probeScreenMinX.isFinite,
              liveContentOffsetX.isFinite,
              contentWidth.isFinite,
              viewportWidth.isFinite,
              contentWidth > 0,
              viewportWidth > 0 else {
            return nil
        }
        return probeScreenMinX - alignedScreenMinX(
            contentX: probeContentX,
            liveContentOffsetX: liveContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
    }

    /// A drift under this magnitude is layout rounding, not a stale page.
    static let driftTolerance: CGFloat = 1.5

    /// Fail-closed verdict. Unresolved input is never "aligned".
    static func verdict(_ sample: TimelineRetainedLaneResidencySample) -> String {
        guard sample.isResolved,
              let drift = measuredDriftX(
                  probeContentX: sample.probeContentX,
                  probeScreenMinX: sample.probeScreenMinX,
                  liveContentOffsetX: sample.liveContentOffsetX,
                  contentWidth: sample.contentWidth,
                  viewportWidth: sample.viewportWidth
              ) else {
            return "unresolved"
        }
        return abs(drift) <= driftTolerance ? "aligned" : "stale_resident_page"
    }

    /// Hard cap on rows one lane may emit per process. The probe is
    /// change-gated, but the cap guarantees a regression cannot turn an AX
    /// polling loop into per-frame logging inside the 4.167 ms budget.
    static let recordCapPerRole = 40

    static func formatted(_ value: CGFloat) -> String {
        value.isFinite ? String(format: "%.1f", Double(value)) : "unresolved"
    }

    /// One line carrying every term of the join. This exact string is what the
    /// probe returns as its accessibility value, so an XCUI read and the app
    /// JSONL row are the same measurement, not two.
    static func record(_ sample: TimelineRetainedLaneResidencySample) -> String {
        let drift = measuredDriftX(
            probeContentX: sample.probeContentX,
            probeScreenMinX: sample.probeScreenMinX,
            liveContentOffsetX: sample.liveContentOffsetX,
            contentWidth: sample.contentWidth,
            viewportWidth: sample.viewportWidth
        )
        return [
            "role=\(sample.role)",
            "resolved=\(sample.isResolved ? 1 : 0)",
            "verdict=\(verdict(sample))",
            "resident_identity=\(sample.residentMaterializationDigest)",
            "resident_offset=\(formatted(sample.residentContentOffsetX))",
            "resident_origin=\(formatted(sample.residentOriginX))",
            "resident_width=\(formatted(sample.residentWidth))",
            "host_resident_width=\(formatted(sample.hostResidentWidth))",
            "host_tx=\(formatted(sample.hostTranslationX))",
            "live_offset=\(formatted(sample.liveContentOffsetX))",
            "probe_content_x=\(formatted(sample.probeContentX))",
            "probe_screen_min_x=\(formatted(sample.probeScreenMinX))",
            "drift=\(drift.map(formatted) ?? "unresolved")",
            "content=\(formatted(sample.contentWidth))",
            "viewport=\(formatted(sample.viewportWidth))",
            "ancestor=\(sample.ancestorMatch)"
        ].joined(separator: ";")
    }
}

/// Bounded, change-gated emitter. Never called from a render tick: the only
/// call sites are the probe's accessibility read (XCUI/VoiceOver only) and a
/// re-materialization of the probe's own representable.
@MainActor
final class TimelineRetainedLaneResidencyLedger {
    static let shared = TimelineRetainedLaneResidencyLedger()

    private var lastRecordByRole: [String: String] = [:]
    private var recordCountByRole: [String: Int] = [:]

    private init() {}

    func latestRecord(role: String) -> String? {
        lastRecordByRole[role]
    }

    /// Emits at most one row per distinct joint record per lane, capped.
    @discardableResult
    func recordIfChanged(_ sample: TimelineRetainedLaneResidencySample) -> String {
        let record = TimelineRetainedLaneResidencyPolicy.record(sample)
        guard lastRecordByRole[sample.role] != record else { return record }
        lastRecordByRole[sample.role] = record
        let count = (recordCountByRole[sample.role] ?? 0) + 1
        recordCountByRole[sample.role] = count
        guard count <= TimelineRetainedLaneResidencyPolicy.recordCapPerRole else {
            return record
        }
        AutomationLogger.shared.log(
            "timeline_retained_lane_residency",
            fields: [
                "role": .string(sample.role),
                "resolved": .bool(sample.isResolved),
                "verdict": .string(
                    TimelineRetainedLaneResidencyPolicy.verdict(sample)
                ),
                "resident_identity": .string(
                    sample.residentMaterializationDigest
                ),
                "resident_content_offset_x": .double(
                    Double(sample.residentContentOffsetX)
                ),
                "resident_origin_x": .double(Double(sample.residentOriginX)),
                "resident_width": .double(Double(sample.residentWidth)),
                "host_resident_width": .double(Double(sample.hostResidentWidth)),
                "host_translation_x": .double(Double(sample.hostTranslationX)),
                "live_content_offset_x": .double(
                    Double(sample.liveContentOffsetX)
                ),
                "probe_content_x": .double(Double(sample.probeContentX)),
                "probe_screen_min_x": .double(Double(sample.probeScreenMinX)),
                "measured_drift_x": .double(
                    Double(
                        TimelineRetainedLaneResidencyPolicy.measuredDriftX(
                            probeContentX: sample.probeContentX,
                            probeScreenMinX: sample.probeScreenMinX,
                            liveContentOffsetX: sample.liveContentOffsetX,
                            contentWidth: sample.contentWidth,
                            viewportWidth: sample.viewportWidth
                        ) ?? .nan
                    )
                ),
                "ancestor_match": .string(sample.ancestorMatch),
                "record_index": .int(count)
            ]
        )
        return record
    }

    func resetForTesting() {
        lastRecordByRole.removeAll()
        recordCountByRole.removeAll()
    }
}

#if DEBUG
/// UIKit-backed probe mounted INSIDE a retained lane's hosted content.
///
/// `updateUIView` runs only when SwiftUI re-lays-out the hosted root, i.e.
/// when the page re-materializes, so the identity/offset it stores is the
/// RESIDENT page's, not the canvas body's newest wish. Reading the element's
/// accessibility value forces the joint measurement at query time, which is
/// the only instant at which "what XCUI saw" is answerable.
struct TimelineRetainedLaneResidencyProbeView: UIViewRepresentable {
    let role: String
    let probeContentX: CGFloat
    let residentContentOffsetX: CGFloat
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let materializationDigest: String
    weak var renderClock: TimelineRenderClock?

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isAccessibilityElement = true
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        apply(to: view)
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        apply(to: uiView)
    }

    private func apply(to view: ProbeView) {
        view.role = role
        view.probeContentX = probeContentX
        view.residentContentOffsetX = residentContentOffsetX
        view.contentWidth = contentWidth
        view.viewportWidth = viewportWidth
        view.materializationDigest = materializationDigest
        view.renderClock = renderClock
        view.accessibilityIdentifier = "diagnostic.retained_lane_residency.\(role)"
        view.accessibilityLabel = "retained lane residency \(role)"
    }

    @MainActor
    final class ProbeView: UIView {
        var role = ""
        var probeContentX: CGFloat = 0
        var residentContentOffsetX: CGFloat = 0
        var contentWidth: CGFloat = 1
        var viewportWidth: CGFloat = 1
        var materializationDigest = ""
        weak var renderClock: TimelineRenderClock?

        override var accessibilityValue: String? {
            get { TimelineRetainedLaneResidencyLedger.shared.recordIfChanged(sample()) }
            set { _ = newValue }
        }

        /// Every term is read inside this one call, so the record describes a
        /// single instant instead of a reconstructed timeline.
        func sample() -> TimelineRetainedLaneResidencySample {
            let liveContentOffsetX = renderClock?.diagnosticSampledContentOffsetX
                ?? TimelineRetainedLaneResidencyPolicy.unresolvedValue
            let screenMinX = window == nil
                ? TimelineRetainedLaneResidencyPolicy.unresolvedValue
                : convert(bounds, to: nil).minX
            let host = retainedHostGeometry()
            let resolved = screenMinX.isFinite
                && liveContentOffsetX.isFinite
                && host.translationX.isFinite
                && contentWidth > 0
                && viewportWidth > 0
            return TimelineRetainedLaneResidencySample(
                role: role,
                residentMaterializationDigest: materializationDigest,
                residentContentOffsetX: residentContentOffsetX,
                residentOriginX: TimelineRetainedLaneResidencyPolicy
                    .residentOriginX(
                        contentOffsetX: residentContentOffsetX,
                        contentWidth: contentWidth,
                        viewportWidth: viewportWidth
                    ),
                residentWidth: TimelineRetainedLaneResidencyPolicy
                    .residentWidth(
                        contentOffsetX: residentContentOffsetX,
                        contentWidth: contentWidth,
                        viewportWidth: viewportWidth
                    ),
                probeContentX: probeContentX,
                probeScreenMinX: screenMinX,
                hostTranslationX: host.translationX,
                hostResidentWidth: host.width,
                liveContentOffsetX: liveContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                isResolved: resolved,
                ancestorMatch: host.match
            )
        }

        /// Finds the retained host's content view without requiring any
        /// cooperation from the host itself: first by the resident width the
        /// resident offset implies, then by the nearest non-identity affine
        /// translation. Anything else is reported unresolved.
        private func retainedHostGeometry()
            -> (translationX: CGFloat, width: CGFloat, match: String) {
            let expectedWidth = TimelineRetainedLaneResidencyPolicy
                .residentWidth(
                    contentOffsetX: residentContentOffsetX,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth
                )
            var translatedCandidate: (CGFloat, CGFloat)?
            var ancestor = superview
            var depth = 0
            while let view = ancestor, depth < 24 {
                let transform = view.layer.affineTransform()
                if abs(view.bounds.width - expectedWidth) <= 1 {
                    return (transform.tx, view.bounds.width, "resident_width")
                }
                if translatedCandidate == nil, abs(transform.tx) > 0.5 {
                    translatedCandidate = (transform.tx, view.bounds.width)
                }
                ancestor = view.superview
                depth += 1
            }
            if let translatedCandidate {
                return (
                    translatedCandidate.0,
                    translatedCandidate.1,
                    "layer_translation"
                )
            }
            return (
                TimelineRetainedLaneResidencyPolicy.unresolvedValue,
                TimelineRetainedLaneResidencyPolicy.unresolvedValue,
                "none"
            )
        }
    }
}
#endif

extension View {
    /// Mounts the D-3 residency probe inside a retained lane's content.
    ///
    /// Overlay, not a layout participant: the base view's geometry is
    /// unchanged. Debug-only, so no shipping build gains a view node, an
    /// accessibility element or a log row from this.
    @ViewBuilder
    func timelineRetainedLaneResidencyProbe(
        role: String,
        probeContentX: CGFloat,
        residentContentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        materializationIdentity: TimelineLiveSurfaceMaterializationIdentity,
        renderClock: TimelineRenderClock
    ) -> some View {
        #if DEBUG
        overlay(alignment: .topLeading) {
            TimelineRetainedLaneResidencyProbeView(
                role: role,
                probeContentX: probeContentX,
                residentContentOffsetX: residentContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                materializationDigest: TimelineRetainedLaneResidencyPolicy
                    .digest(materializationIdentity),
                renderClock: renderClock
            )
            .frame(width: 1, height: 1)
            .offset(x: probeContentX)
            .allowsHitTesting(false)
        }
        #else
        self
        #endif
    }
}
