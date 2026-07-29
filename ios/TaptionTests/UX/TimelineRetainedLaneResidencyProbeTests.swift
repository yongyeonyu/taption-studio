import Foundation
import Testing
@testable import Taption

/// D-3 discriminator math.
///
/// 661/663 device XCUI read the retime diamond handle at frame x = -5481.5 on
/// a 1366 pt app frame while the handle's real on-screen position was just
/// inside the left edge. 663 removed the accessibility-conversion hypothesis
/// (`TimelineRetainedSurfaceAccessibilityFrameTests`), leaving one candidate:
/// the resident page the handle is drawn into belongs to a different viewport
/// offset than the CALayer translation applied on top of it.
///
/// These tests pin that closed form so a device record can be DECIDED instead
/// of argued: how far off does an accessibility frame land when the resident
/// page is N points away from the live offset, and in which direction.
@Suite(.serialized)
struct TimelineRetainedLaneResidencyProbeTests {
    /// 663 field geometry: 1366 pt app frame, a long editor-zoom timeline.
    private static let viewportWidth: CGFloat = 1_366
    private static let contentWidth: CGFloat = 200_000
    /// Live viewport offset (negative = scrolled right).
    private static let liveContentOffsetX: CGFloat = -50_000
    /// A handle sitting 17.5 pt inside the left edge at the live offset.
    private static let handleContentX: CGFloat = 50_017.5
    private static let alignedScreenMinX: CGFloat = 17.5

    @Test func AlignedResidentPageReportsTheLiveViewportPosition() {
        let aligned = TimelineRetainedLaneResidencyPolicy.alignedScreenMinX(
            contentX: Self.handleContentX,
            liveContentOffsetX: Self.liveContentOffsetX,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth
        )
        #expect(abs(aligned - Self.alignedScreenMinX) <= 0.001)

        // A page built for the SAME offset is the aligned case by
        // construction: the drawn origin and the installed origin cancel.
        let stale = TimelineRetainedLaneResidencyPolicy.staleResidentScreenMinX(
            contentX: Self.handleContentX,
            residentContentOffsetX: Self.liveContentOffsetX,
            liveContentOffsetX: Self.liveContentOffsetX,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth
        )
        #expect(abs(stale - aligned) <= 0.001)
        #expect(
            TimelineRetainedLaneResidencyPolicy.residentPageDriftX(
                residentContentOffsetX: Self.liveContentOffsetX,
                liveContentOffsetX: Self.liveContentOffsetX,
                contentWidth: Self.contentWidth,
                viewportWidth: Self.viewportWidth
            ) == 0
        )
    }

    /// The page lags the live offset by N points (live scrolled further than
    /// the last materialization): the reported frame is displaced by +N.
    @Test func ResidentPageLaggingLiveByNPointsDisplacesTheFrameByN() {
        for lag in [12.0, 240.0, 5_499.0] as [CGFloat] {
            let residentOffsetX = Self.liveContentOffsetX + lag
            let reported = TimelineRetainedLaneResidencyPolicy
                .staleResidentScreenMinX(
                    contentX: Self.handleContentX,
                    residentContentOffsetX: residentOffsetX,
                    liveContentOffsetX: Self.liveContentOffsetX,
                    contentWidth: Self.contentWidth,
                    viewportWidth: Self.viewportWidth
                )
            #expect(abs(reported - (Self.alignedScreenMinX + lag)) <= 0.001)
            #expect(
                abs(
                    TimelineRetainedLaneResidencyPolicy.residentPageDriftX(
                        residentContentOffsetX: residentOffsetX,
                        liveContentOffsetX: Self.liveContentOffsetX,
                        contentWidth: Self.contentWidth,
                        viewportWidth: Self.viewportWidth
                    ) - lag
                ) <= 0.001
            )
        }
    }

    /// The observed device shape: a resident page that is AHEAD of the live
    /// offset (the live offset came back left, the page never re-materialized)
    /// pushes the reported frame far negative. 5,499 pt of drift reproduces the
    /// exact -5481.5 the harness recorded, from a handle whose true on-screen
    /// minX was 17.5.
    @Test func ResidentPageAheadOfLiveReproducesTheNegativeDeviceFrame() {
        let residentOffsetX = Self.liveContentOffsetX - 5_499
        let reported = TimelineRetainedLaneResidencyPolicy
            .staleResidentScreenMinX(
                contentX: Self.handleContentX,
                residentContentOffsetX: residentOffsetX,
                liveContentOffsetX: Self.liveContentOffsetX,
                contentWidth: Self.contentWidth,
                viewportWidth: Self.viewportWidth
            )
        #expect(abs(reported - -5_481.5) <= 0.001)

        // The same number read back the other way: given the measured frame,
        // the drift is recoverable without any app-side belief about the page.
        let drift = TimelineRetainedLaneResidencyPolicy.measuredDriftX(
            probeContentX: Self.handleContentX,
            probeScreenMinX: reported,
            liveContentOffsetX: Self.liveContentOffsetX,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth
        )
        #expect(drift != nil)
        #expect(abs((drift ?? 0) - -5_499) <= 0.001)
    }

    /// The origin clamp saturates the drift: once the resident window is
    /// pinned at content origin 0 the page cannot lag further, so a recovered
    /// drift is a floor, never an overstatement.
    @Test func ResidentOriginClampSaturatesTheReportedDrift() {
        let nearStartLive: CGFloat = -1_000
        let farLag: CGFloat = 100_000
        let drift = TimelineRetainedLaneResidencyPolicy.residentPageDriftX(
            residentContentOffsetX: nearStartLive + farLag,
            liveContentOffsetX: nearStartLive,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth
        )
        // live originX = max(0, 1000 - 2049) = 0; resident originX = 0 too.
        #expect(drift == 0)
        #expect(drift < farLag)
    }

    /// Fail-closed: an unmeasurable term never reads as zero drift, and the
    /// verdict never reads as `aligned`.
    @Test func UnresolvedTermsNeverReportAlignment() {
        #expect(
            TimelineRetainedLaneResidencyPolicy.measuredDriftX(
                probeContentX: Self.handleContentX,
                probeScreenMinX: .nan,
                liveContentOffsetX: Self.liveContentOffsetX,
                contentWidth: Self.contentWidth,
                viewportWidth: Self.viewportWidth
            ) == nil
        )
        #expect(
            TimelineRetainedLaneResidencyPolicy.measuredDriftX(
                probeContentX: Self.handleContentX,
                probeScreenMinX: 17.5,
                liveContentOffsetX: .nan,
                contentWidth: Self.contentWidth,
                viewportWidth: Self.viewportWidth
            ) == nil
        )
        #expect(
            TimelineRetainedLaneResidencyPolicy.measuredDriftX(
                probeContentX: Self.handleContentX,
                probeScreenMinX: 17.5,
                liveContentOffsetX: Self.liveContentOffsetX,
                contentWidth: 0,
                viewportWidth: Self.viewportWidth
            ) == nil
        )

        let unresolved = Self.sample(
            probeScreenMinX: .nan,
            liveContentOffsetX: .nan,
            hostTranslationX: .nan,
            isResolved: false,
            ancestorMatch: "none"
        )
        #expect(
            TimelineRetainedLaneResidencyPolicy.verdict(unresolved) == "unresolved"
        )
        let record = TimelineRetainedLaneResidencyPolicy.record(unresolved)
        #expect(record.contains("resolved=0"))
        #expect(record.contains("verdict=unresolved"))
        #expect(record.contains("drift=unresolved"))
        #expect(!record.contains("drift=0.0"))
    }

    /// A resolved sample carries every joined term in ONE record: which page is
    /// resident, the offset that page was built for, and the live offset read
    /// in the same call. Splitting them across rows is what made the 661/663
    /// evidence undecidable.
    @Test func RecordCarriesResidentIdentityResidentOffsetAndLiveOffsetTogether() {
        let stale = Self.sample(
            probeScreenMinX: -5_481.5,
            liveContentOffsetX: Self.liveContentOffsetX,
            hostTranslationX: -2_049,
            isResolved: true,
            ancestorMatch: "resident_width",
            residentContentOffsetX: Self.liveContentOffsetX - 5_499
        )
        let record = TimelineRetainedLaneResidencyPolicy.record(stale)
        #expect(record.contains("resolved=1"))
        #expect(record.contains("verdict=stale_resident_page"))
        #expect(record.contains("resident_identity=probe-identity"))
        #expect(record.contains("resident_offset=-55499.0"))
        #expect(record.contains("live_offset=-50000.0"))
        #expect(record.contains("probe_screen_min_x=-5481.5"))
        #expect(record.contains("drift=-5499.0"))
        #expect(record.contains("host_tx=-2049.0"))
        #expect(record.contains("ancestor=resident_width"))

        let aligned = Self.sample(
            probeScreenMinX: Self.alignedScreenMinX,
            liveContentOffsetX: Self.liveContentOffsetX,
            hostTranslationX: -2_049,
            isResolved: true,
            ancestorMatch: "resident_width"
        )
        #expect(TimelineRetainedLaneResidencyPolicy.verdict(aligned) == "aligned")
    }

    /// The digest must separate two pages that differ in any identity field,
    /// otherwise a stale page reads as the current one.
    @Test func MaterializationDigestSeparatesDistinctPages() {
        let base = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 100,
            committedFrame: 100,
            totalFrames: 50_000,
            ownerIdentity: "owner",
            contentInvalidationID: "invalidation-a",
            activeSubtitleText: "hello",
            documentVersion: 7
        )
        let sameFrameDifferentContent = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 100,
            committedFrame: 100,
            totalFrames: 50_000,
            ownerIdentity: "owner",
            contentInvalidationID: "invalidation-b",
            activeSubtitleText: "hello",
            documentVersion: 7
        )
        #expect(
            TimelineRetainedLaneResidencyPolicy.digest(base)
                == TimelineRetainedLaneResidencyPolicy.digest(base)
        )
        #expect(
            TimelineRetainedLaneResidencyPolicy.digest(base)
                != TimelineRetainedLaneResidencyPolicy
                    .digest(sameFrameDifferentContent)
        )
    }

    /// Bounded by construction: the probe is change-gated so an XCUI poll
    /// cannot turn an accessibility read into per-frame logging.
    @MainActor
    @Test func LedgerEmitsOnlyOnChangeAndStaysBounded() {
        TimelineRetainedLaneResidencyLedger.shared.resetForTesting()
        let sample = Self.sample(
            probeScreenMinX: Self.alignedScreenMinX,
            liveContentOffsetX: Self.liveContentOffsetX,
            hostTranslationX: -2_049,
            isResolved: true,
            ancestorMatch: "resident_width"
        )
        let first = TimelineRetainedLaneResidencyLedger.shared
            .recordIfChanged(sample)
        let repeated = TimelineRetainedLaneResidencyLedger.shared
            .recordIfChanged(sample)
        #expect(first == repeated)
        #expect(
            TimelineRetainedLaneResidencyLedger.shared
                .latestRecord(role: "subtitle_frame_track") == first
        )
        #expect(TimelineRetainedLaneResidencyPolicy.recordCapPerRole > 0)
        TimelineRetainedLaneResidencyLedger.shared.resetForTesting()
    }

    private static func sample(
        probeScreenMinX: CGFloat,
        liveContentOffsetX: CGFloat,
        hostTranslationX: CGFloat,
        isResolved: Bool,
        ancestorMatch: String,
        residentContentOffsetX: CGFloat = TimelineRetainedLaneResidencyProbeTests
            .liveContentOffsetX
    ) -> TimelineRetainedLaneResidencySample {
        TimelineRetainedLaneResidencySample(
            role: "subtitle_frame_track",
            residentMaterializationDigest: "probe-identity",
            residentContentOffsetX: residentContentOffsetX,
            residentOriginX: TimelineRetainedLaneResidencyPolicy.residentOriginX(
                contentOffsetX: residentContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth
            ),
            residentWidth: TimelineRetainedLaneResidencyPolicy.residentWidth(
                contentOffsetX: residentContentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth
            ),
            probeContentX: handleContentX,
            probeScreenMinX: probeScreenMinX,
            hostTranslationX: hostTranslationX,
            hostResidentWidth: 5_464,
            liveContentOffsetX: liveContentOffsetX,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isResolved: isResolved,
            ancestorMatch: ancestorMatch
        )
    }
}
