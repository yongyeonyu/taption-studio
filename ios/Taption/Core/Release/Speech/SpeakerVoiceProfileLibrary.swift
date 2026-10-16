import Foundation

/// Owner instruction 6 (화자학습): remembered voice profiles.
///
/// What is stored is the **raw** pooled acoustic centroid — the mean of the
/// analysis-window feature vectors that were assigned to one speaker, before
/// `OnDeviceSpeakerDiarizer`'s standardization step. That distinction is the
/// whole correctness argument: standardization uses the statistics of the run it
/// belongs to, so a vector standardized inside video A is not comparable to one
/// standardized inside video B. Keeping the raw point lets a later run map the
/// stored profile through *its own* standardization and compare like with like.
///
/// Like the diarizer itself this is first-party code with no third-party model,
/// so the app's zero-copyleft, zero-attribution position is unchanged. Nothing
/// leaves the device.
nonisolated struct SpeakerVoiceObservation: Equatable, Sendable {
    /// Raw (pre-standardization) mean feature vector for one speaker in one run.
    let centroid: [Double]
    /// How many analysis windows produced it; the incremental-merge weight.
    let windowCount: Int

    var isUsable: Bool {
        !centroid.isEmpty && windowCount > 0 && centroid.allSatisfy(\.isFinite)
    }
}

nonisolated struct SpeakerVoiceProfile: Codable, Equatable, Sendable {
    /// A `SpeakerPresentation` slot id ("00"…"03") so a remembered voice lands on
    /// the same numbered speaker — and therefore the same colour, prefix and
    /// emoji/avatar the owner already assigned to that slot.
    let speakerID: String
    var centroid: [Double]
    var observationCount: Int
    var updatedAt: Date

    var dimension: Int { centroid.count }

    var isUsable: Bool {
        !centroid.isEmpty && observationCount > 0 && centroid.allSatisfy(\.isFinite)
    }
}

nonisolated struct SpeakerVoiceProfileLibrary: Codable, Equatable, Sendable {
    /// Bumped when this file's persisted shape changes.
    static let currentSchemaVersion = 1
    /// Bumped when `OnDeviceSpeakerDiarizer.frameFeatureVector` changes what its
    /// dimensions *mean*. Stored centroids from an older layout are numerically
    /// decodable but semantically wrong, so they are dropped rather than matched.
    static let currentFeatureLayoutVersion = 1
    /// Caps the incremental-mean weight so a long history cannot freeze a profile
    /// against a genuine change in how a speaker sounds.
    static let maximumObservationWeight = 240

    var schemaVersion: Int
    var featureLayoutVersion: Int
    var profiles: [SpeakerVoiceProfile]

    static let empty = SpeakerVoiceProfileLibrary(profiles: [])

    init(
        schemaVersion: Int = currentSchemaVersion,
        featureLayoutVersion: Int = currentFeatureLayoutVersion,
        profiles: [SpeakerVoiceProfile] = []
    ) {
        self.schemaVersion = schemaVersion
        self.featureLayoutVersion = featureLayoutVersion
        self.profiles = profiles
    }

    /// A library written by a different feature layout is not comparable. Reading
    /// it as empty is the fail-closed choice: the run behaves exactly like a first
    /// run instead of re-identifying against meaningless coordinates.
    var isCompatibleWithCurrentEngine: Bool {
        schemaVersion == Self.currentSchemaVersion
            && featureLayoutVersion == Self.currentFeatureLayoutVersion
    }

    var normalized: SpeakerVoiceProfileLibrary {
        guard isCompatibleWithCurrentEngine else { return .empty }
        var seen = Set<String>()
        var kept: [SpeakerVoiceProfile] = []
        for profile in profiles
        where profile.isUsable
            && SpeakerPresentation.normalizedID(profile.speakerID) == profile.speakerID
            && seen.insert(profile.speakerID).inserted {
            kept.append(
                SpeakerVoiceProfile(
                    speakerID: profile.speakerID,
                    centroid: profile.centroid,
                    observationCount: min(profile.observationCount, Self.maximumObservationWeight),
                    updatedAt: profile.updatedAt
                )
            )
        }
        return SpeakerVoiceProfileLibrary(
            profiles: kept.sorted { $0.speakerID < $1.speakerID }
        )
    }

    /// Only profiles that can actually be compared against this run's vectors.
    func matchableProfiles(dimension: Int) -> [SpeakerVoiceProfile] {
        normalized.profiles.filter { $0.dimension == dimension }
    }

    func profile(for speakerID: String) -> SpeakerVoiceProfile? {
        normalized.profiles.first { $0.speakerID == speakerID }
    }

    /// Weighted incremental mean, so repeated exposure sharpens a profile instead
    /// of overwriting it with the newest clip.
    func merging(
        _ observations: [String: SpeakerVoiceObservation],
        now: Date = Date()
    ) -> SpeakerVoiceProfileLibrary {
        var byID = Dictionary(
            uniqueKeysWithValues: normalized.profiles.map { ($0.speakerID, $0) }
        )
        for (rawSpeakerID, observation) in observations.sorted(by: { $0.key < $1.key }) {
            guard observation.isUsable,
                  let speakerID = SpeakerPresentation.normalizedID(rawSpeakerID) else {
                continue
            }
            guard let existing = byID[speakerID],
                  existing.dimension == observation.centroid.count else {
                byID[speakerID] = SpeakerVoiceProfile(
                    speakerID: speakerID,
                    centroid: observation.centroid,
                    observationCount: min(observation.windowCount, Self.maximumObservationWeight),
                    updatedAt: now
                )
                continue
            }
            let totalWeight = existing.observationCount + observation.windowCount
            guard totalWeight > 0 else { continue }
            let existingShare = Double(existing.observationCount) / Double(totalWeight)
            let observedShare = 1 - existingShare
            let blended = (0..<existing.dimension).map {
                existing.centroid[$0] * existingShare + observation.centroid[$0] * observedShare
            }
            byID[speakerID] = SpeakerVoiceProfile(
                speakerID: speakerID,
                centroid: blended,
                observationCount: min(totalWeight, Self.maximumObservationWeight),
                updatedAt: now
            )
        }
        return SpeakerVoiceProfileLibrary(profiles: Array(byID.values)).normalized
    }
}

nonisolated struct SpeakerVoiceProfileStore: Sendable {
    let fileURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolved = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        fileURL = resolved.appendingPathComponent("voice-profiles.json")
    }

    /// Never throws on a corrupt or stale file: an unreadable memory must not
    /// break the analysis the owner actually asked for.
    func loadLibrary() -> SpeakerVoiceProfileLibrary {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return .empty
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let library = try? decoder.decode(SpeakerVoiceProfileLibrary.self, from: data) else {
            return .empty
        }
        return library.normalized
    }

    func saveLibrary(_ library: SpeakerVoiceProfileLibrary) throws {
        let normalized = library.normalized
        guard !normalized.profiles.isEmpty else {
            try reset()
            return
        }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(normalized).write(to: fileURL, options: .atomic)
    }

    func reset() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    nonisolated static func defaultBaseDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let applicationSupportDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return applicationSupportDirectory
            .appendingPathComponent("FINALiER", isDirectory: true)
            .appendingPathComponent("Speakers", isDirectory: true)
    }

    nonisolated static let shared = SpeakerVoiceProfileStore()
}
