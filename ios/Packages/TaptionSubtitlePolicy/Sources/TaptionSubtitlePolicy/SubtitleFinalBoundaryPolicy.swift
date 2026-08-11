import Foundation

public enum SubtitleBoundaryModelStatus: String, Codable, Equatable, Sendable {
    case value
    case notRun = "not_run"
    case unavailable
    case cancelled
    case invalid
}

public struct SubtitleBoundaryModelComponent: Equatable, Sendable {
    public let engineID: String
    public let engineVersion: String
    public let modelID: String
    public let modelVersion: String
    public let artifactSHA256: String
    public let codeLicense: String
    public let modelLicense: String

    public init(
        engineID: String,
        engineVersion: String,
        modelID: String,
        modelVersion: String,
        artifactSHA256: String,
        codeLicense: String,
        modelLicense: String
    ) {
        self.engineID = engineID
        self.engineVersion = engineVersion
        self.modelID = modelID
        self.modelVersion = modelVersion
        self.artifactSHA256 = artifactSHA256
        self.codeLicense = codeLicense
        self.modelLicense = modelLicense
    }
}

public struct SubtitleBoundaryModelCandidate: Equatable, Sendable {
    public let id: String
    public let status: SubtitleBoundaryModelStatus
    public let boundaryFrame: Int?
    public let confidence: Double?
    public let strategyID: String
    public let strategyVersion: String
    public let purpose: String
    public let sourceFPS: Double?
    public let timingDomain: String
    public let offline: Bool
    public let components: [SubtitleBoundaryModelComponent]

    public init(
        id: String,
        status: SubtitleBoundaryModelStatus,
        boundaryFrame: Int?,
        confidence: Double?,
        strategyID: String,
        strategyVersion: String,
        purpose: String,
        sourceFPS: Double?,
        timingDomain: String,
        offline: Bool,
        components: [SubtitleBoundaryModelComponent]
    ) {
        self.id = id
        self.status = status
        self.boundaryFrame = boundaryFrame
        self.confidence = confidence
        self.strategyID = strategyID
        self.strategyVersion = strategyVersion
        self.purpose = purpose
        self.sourceFPS = sourceFPS
        self.timingDomain = timingDomain
        self.offline = offline
        self.components = components
    }
}

public enum SubtitleProvisionalBoundarySource: String, Equatable, Sendable {
    case boundaryModel = "boundary_model"
    case vadRatioFallback = "vad_ratio_30_70"
    /// Source compatibility for evidence produced before the 30:70 rule.
    case midpointFallback = "midpoint_50_50"
}

public struct SubtitleProvisionalBoundaryResolution: Equatable, Sendable {
    public let boundaryFrame: Int
    public let source: SubtitleProvisionalBoundarySource
    public let modelStatus: SubtitleBoundaryModelStatus
    public let selectedCandidateID: String?
    public let modelStrategyID: String?
    public let confidence: Double?
}

/// Pure frame-native policy shared by every Taption subtitle runtime.
///
/// This owner deliberately knows nothing about app documents or model SDKs.
/// It validates immutable candidate metadata, selects a provisional model or
/// deterministic 30:70 VAD-gap frame, then exposes the separate exact-cut
/// override used by the app's final timing mutation.
public enum SubtitleFinalBoundaryPolicy: Sendable {
    public static let boundaryModelPurpose = "subtitle_boundary_dl"
    public static let canonicalTimingDomain = "canonical_integer_frames"

    private static let commerciallyEligibleLicenseIDs: Set<String> = [
        "apache-2.0",
        "bsd-2-clause",
        "bsd-3-clause",
        "cc0-1.0",
        "isc",
        "mit",
        "not_applicable",
        "proprietary_first_party",
        "taption-proprietary"
    ]

    public static func provisionalResolution(
        leftEndFrame: Int,
        rightStartFrame: Int,
        sourceFPS: Double,
        candidates: [SubtitleBoundaryModelCandidate]
    ) -> SubtitleProvisionalBoundaryResolution? {
        guard leftEndFrame >= 0,
              rightStartFrame > leftEndFrame,
              sourceFPS.isFinite,
              sourceFPS > 0 else {
            return nil
        }

        let verifiedCandidates = candidates.compactMap { candidate -> (
            candidate: SubtitleBoundaryModelCandidate,
            frame: Int
        )? in
            guard let frame = verifiedFrame(
                for: candidate,
                lowerBound: leftEndFrame,
                upperBound: rightStartFrame,
                sourceFPS: sourceFPS
            ) else {
                return nil
            }
            return (candidate, frame)
        }
        .sorted { lhs, rhs in
            let leftConfidence = lhs.candidate.confidence ?? -.infinity
            let rightConfidence = rhs.candidate.confidence ?? -.infinity
            if leftConfidence != rightConfidence {
                return leftConfidence > rightConfidence
            }
            if lhs.candidate.strategyID != rhs.candidate.strategyID {
                return lhs.candidate.strategyID < rhs.candidate.strategyID
            }
            if lhs.frame != rhs.frame { return lhs.frame < rhs.frame }
            return lhs.candidate.id < rhs.candidate.id
        }

        if let selected = verifiedCandidates.first {
            return SubtitleProvisionalBoundaryResolution(
                boundaryFrame: selected.frame,
                source: .boundaryModel,
                modelStatus: .value,
                selectedCandidateID: selected.candidate.id,
                modelStrategyID: selected.candidate.strategyID,
                confidence: selected.candidate.confidence
            )
        }

        let gapDuration = rightStartFrame - leftEndFrame
        // Extend the previous cue through 30% of the VAD gap and pull the
        // incoming cue back through the complementary 70%. Integer-frame truth
        // floors from the left with a one-frame minimum. Split the arithmetic
        // before multiplying so every valid nonnegative Int frame domain stays
        // overflow-safe.
        let ratioOffset = (gapDuration / 10) * 3
            + ((gapDuration % 10) * 3) / 10
        let ratioFrame = min(
            rightStartFrame,
            leftEndFrame + max(1, ratioOffset)
        )
        return SubtitleProvisionalBoundaryResolution(
            boundaryFrame: ratioFrame,
            source: .vadRatioFallback,
            modelStatus: fallbackStatus(for: candidates),
            selectedCandidateID: nil,
            modelStrategyID: candidates.first?.strategyID,
            confidence: nil
        )
    }

    /// Returns the nearest exact cut inside the original unresolved gap. The
    /// caller applies this only in its final timing stage, after provisional
    /// model/midpoint selection, so cut sovereignty stays explicit.
    public static func exactCutOverride(
        provisionalBoundaryFrame: Int,
        leftEndFrame: Int,
        rightStartFrame: Int,
        exactCutFrames: Set<Int>
    ) -> Int? {
        guard leftEndFrame >= 0, rightStartFrame >= leftEndFrame else { return nil }
        let candidates = exactCutFrames.filter {
            $0 > leftEndFrame && $0 <= rightStartFrame
        }
        let boundedProvisionalFrame = min(
            rightStartFrame,
            max(leftEndFrame, provisionalBoundaryFrame)
        )
        return nearestFrame(to: boundedProvisionalFrame, candidates: candidates)
    }

    private static func verifiedFrame(
        for candidate: SubtitleBoundaryModelCandidate,
        lowerBound: Int,
        upperBound: Int,
        sourceFPS: Double
    ) -> Int? {
        guard candidate.status == .value,
              !candidate.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let boundaryFrame = candidate.boundaryFrame,
              let confidence = candidate.confidence,
              boundaryFrame > lowerBound,
              boundaryFrame <= upperBound,
              confidence.isFinite,
              confidence >= 0,
              confidence <= 1,
              !candidate.strategyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !candidate.strategyVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              candidate.purpose == boundaryModelPurpose,
              candidate.sourceFPS.map({
                  $0.isFinite && abs($0 - sourceFPS) < 0.000_001
              }) == true,
              candidate.timingDomain == canonicalTimingDomain,
              candidate.offline,
              !candidate.components.isEmpty,
              candidate.components.allSatisfy(componentIsEligible) else {
            return nil
        }
        return boundaryFrame
    }

    private static func componentIsEligible(
        _ component: SubtitleBoundaryModelComponent
    ) -> Bool {
        let hash = component.artifactSHA256.lowercased()
        return commerciallyEligibleLicenseIDs.contains(normalizedLicense(component.codeLicense))
            && commerciallyEligibleLicenseIDs.contains(normalizedLicense(component.modelLicense))
            && !component.engineID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !component.engineVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !component.modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !component.modelVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && hash.count == 64
            && Set(hash).isSubset(of: Set("0123456789abcdef"))
    }

    private static func normalizedLicense(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func fallbackStatus(
        for candidates: [SubtitleBoundaryModelCandidate]
    ) -> SubtitleBoundaryModelStatus {
        guard !candidates.isEmpty else { return .notRun }
        if candidates.contains(where: { $0.status == .value || $0.status == .invalid }) {
            return .invalid
        }
        if candidates.contains(where: { $0.status == .cancelled }) { return .cancelled }
        if candidates.contains(where: { $0.status == .unavailable }) { return .unavailable }
        return .notRun
    }

    private static func nearestFrame(
        to frame: Int,
        candidates: some Sequence<Int>
    ) -> Int? {
        candidates.min { lhs, rhs in
            let leftDistance = abs(lhs - frame)
            let rightDistance = abs(rhs - frame)
            if leftDistance != rightDistance { return leftDistance < rightDistance }
            return lhs < rhs
        }
    }
}
