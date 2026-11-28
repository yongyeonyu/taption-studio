import Foundation
import FinalierProjectFormatKit

/// Pure, UI-free inventory over one `.finalier` media catalog for the Media
/// Manager (`MEDMGR1104`): which records a timeline still references, and how a
/// relink candidate compares with the record before anything is written.
/// Nothing here touches disk or the package.
nonisolated enum FinalierMediaInventory {
    /// Lowercase media ids any clip references. A clip the user deleted but the
    /// project kept (`isDeleted`) still counts: its undo needs the media.
    static func referencedMediaIDs(
        clips: [AISSProjectTimelineFrameSidecarStore.ClipFrameRecord]
    ) -> Set<String> {
        Set(clips.compactMap { $0.sourceRef?.lowercased() })
    }

    /// Records no clip references, in catalog order. Detection only: removal is a
    /// separate, confirmed store call.
    static func unusedRecords(
        catalog: TaptionFinalierMediaCatalog,
        clips: [AISSProjectTimelineFrameSidecarStore.ClipFrameRecord]
    ) -> [TaptionFinalierMediaRecord] {
        let referenced = referencedMediaIDs(clips: clips)
        return catalog.records.filter { !referenced.contains($0.mediaID.uuidString.lowercased()) }
    }
}

/// Side-by-side comparison of a relink candidate with its record. The verdict
/// reuses the store's acceptance rule (duration frames and rational FPS must
/// match); every other difference, and an unreadable probe, needs the user's
/// explicit confirmation instead of being accepted silently.
nonisolated struct FinalierMediaRelinkComparison: Equatable, Sendable {
    enum FieldName: String, Equatable, Sendable, CaseIterable {
        case fileName
        case duration
        case frameRate
        case geometry
        case fingerprint
    }

    enum Warning: Equatable, Sendable {
        case fileNameDiffers
        case dimensionsDiffer
        case contentDiffers
        /// The candidate has no readable video track, so duration/FPS could not be
        /// checked; the store would accept it unvalidated.
        case probeUnavailable
    }

    enum Verdict: Equatable, Sendable {
        case rejected(FinalierMediaRelinkError)
        case needsConfirmation([Warning])
        case clean
    }

    struct Field: Equatable, Sendable, Identifiable {
        let name: FieldName
        /// Display values; nil when unknown on that side.
        let recorded: String?
        let candidate: String?
        /// nil when one side is unknown.
        let matches: Bool?

        var id: FieldName { name }
    }

    let fields: [Field]
    let verdict: Verdict

    var warnings: [Warning] {
        if case .needsConfirmation(let warnings) = verdict { return warnings }
        return []
    }

    static func compare(
        record: TaptionFinalierMediaRecord,
        candidateFileName: String,
        candidateByteSize: Int64,
        candidateFingerprint: TaptionFinalierMediaFingerprint?,
        probe: FinalierMediaProbe?
    ) -> FinalierMediaRelinkComparison {
        var fields: [Field] = []
        var warnings: [Warning] = []

        let nameMatches = record.fileName == candidateFileName
        fields.append(Field(name: .fileName, recorded: record.fileName, candidate: candidateFileName, matches: nameMatches))
        if !nameMatches { warnings.append(.fileNameDiffers) }

        let recordedDuration = record.durationFrames.flatMap { $0 > 0 ? String($0) : nil }
        let candidateDuration = probe?.durationFrames.map(String.init)
        fields.append(Field(
            name: .duration,
            recorded: recordedDuration,
            candidate: candidateDuration,
            matches: recordedDuration != nil && candidateDuration != nil ? recordedDuration == candidateDuration : nil
        ))

        let recordedRate = rateText(record.fpsNumerator, record.fpsDenominator)
        let candidateRate = rateText(probe?.fpsNumerator, probe?.fpsDenominator)
        var rateMatches: Bool?
        if let n = record.fpsNumerator, let d = record.fpsDenominator,
           let cn = probe?.fpsNumerator, let cd = probe?.fpsDenominator {
            rateMatches = cn * d == n * cd
        }
        fields.append(Field(name: .frameRate, recorded: recordedRate, candidate: candidateRate, matches: rateMatches))

        let recordedGeometry = geometryText(record.width, record.height)
        let candidateGeometry = geometryText(probe?.width, probe?.height)
        var geometryMatches: Bool?
        if let recordedGeometry, let candidateGeometry {
            geometryMatches = recordedGeometry == candidateGeometry
            if geometryMatches == false { warnings.append(.dimensionsDiffer) }
        }
        fields.append(Field(name: .geometry, recorded: recordedGeometry, candidate: candidateGeometry, matches: geometryMatches))

        let recordedFingerprint = record.fingerprint.byteSize > 0 ? shortHash(record.fingerprint) : nil
        let candidateFingerprint = candidateFingerprint
            ?? TaptionFinalierMediaFingerprint(byteSize: candidateByteSize, head: Data(), tail: Data())
        var contentMatches: Bool?
        if record.fingerprint.byteSize > 0 {
            contentMatches = record.fingerprint == candidateFingerprint
            if contentMatches == false { warnings.append(.contentDiffers) }
        }
        fields.append(Field(
            name: .fingerprint,
            recorded: recordedFingerprint,
            candidate: shortHash(candidateFingerprint),
            matches: contentMatches
        ))

        if probe == nil || probe?.hasVideoTrack == false { warnings.append(.probeUnavailable) }

        let verdict: Verdict
        do {
            try FinalierProjectStore.validateReplacement(record: record, probe: probe)
            verdict = warnings.isEmpty ? .clean : .needsConfirmation(warnings)
        } catch let error as FinalierMediaRelinkError {
            verdict = .rejected(error)
        } catch {
            verdict = .rejected(.recordNotFound(record.mediaID))
        }
        return FinalierMediaRelinkComparison(fields: fields, verdict: verdict)
    }

    static func rateText(_ numerator: Int?, _ denominator: Int?) -> String? {
        guard let numerator, let denominator, denominator > 0 else { return nil }
        return "\(numerator)/\(denominator)"
    }

    static func geometryText(_ width: Int?, _ height: Int?) -> String? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return "\(width) x \(height)"
    }

    /// Byte size plus the first hex digits of the head hash: enough to see a
    /// difference, short enough for one row.
    static func shortHash(_ fingerprint: TaptionFinalierMediaFingerprint) -> String {
        "\(fingerprint.byteSize) B · \(fingerprint.headSHA256.prefix(8))"
    }
}
