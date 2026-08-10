import Foundation

public enum CutDetectorKind: String, Codable, CaseIterable, Hashable, Sendable {
    case hard
    case structural
    case localChange = "local_change"
    case motionJump = "motion_jump"
    case faceCandidate = "face_candidate"
    case gradualTransition = "gradual_transition"
}

public struct CutAnalysisLevelProfile: Codable, Equatable, Sendable {
    public let level: CutAnalysisLevel
    public let costUnits: Int
    public let enabledDetectors: [CutDetectorKind]
    public let hardThreshold: Double
    public let structuralThreshold: Double
    public let localChangeThreshold: Double
    public let motionJumpThreshold: Double
    public let faceCandidateThreshold: Double
    public let gradualTransitionThreshold: Double
    public let minimumDistanceFrames: Int
    public let refinementRadiusFrames: Int

    public init(
        level: CutAnalysisLevel,
        costUnits: Int,
        enabledDetectors: [CutDetectorKind],
        hardThreshold: Double,
        structuralThreshold: Double,
        localChangeThreshold: Double,
        motionJumpThreshold: Double,
        faceCandidateThreshold: Double,
        gradualTransitionThreshold: Double,
        minimumDistanceFrames: Int,
        refinementRadiusFrames: Int
    ) {
        self.level = level
        self.costUnits = costUnits
        self.enabledDetectors = enabledDetectors
        self.hardThreshold = hardThreshold
        self.structuralThreshold = structuralThreshold
        self.localChangeThreshold = localChangeThreshold
        self.motionJumpThreshold = motionJumpThreshold
        self.faceCandidateThreshold = faceCandidateThreshold
        self.gradualTransitionThreshold = gradualTransitionThreshold
        self.minimumDistanceFrames = minimumDistanceFrames
        self.refinementRadiusFrames = refinementRadiusFrames
    }

    func threshold(for detector: CutDetectorKind) -> Double {
        switch detector {
        case .hard: hardThreshold
        case .structural: structuralThreshold
        case .localChange: localChangeThreshold
        case .motionJump: motionJumpThreshold
        case .faceCandidate: faceCandidateThreshold
        case .gradualTransition: gradualTransitionThreshold
        }
    }
}

public struct CutAnalysisProfile: Codable, Equatable, Sendable {
    public static let schema = "taption_cut_analysis_profile_v1"

    public let schema: String
    public let levels: [CutAnalysisLevelProfile]

    public init(schema: String = Self.schema, levels: [CutAnalysisLevelProfile]) throws {
        self.schema = schema
        self.levels = levels
        try validate()
    }

    public static func bundled() throws -> Self {
        let hard = [0.20,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10,0.10]
        let structural = [1.0,1.0,0.023,0.0155,0.0098,0.0068,0.0038,0.0024,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013,0.0013]
        let local = [1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,0.036,0.008,0.008,0.0004,0.0004,0.0004,0.0004,0.0004,0.0004,0.0004,0.0004,0.0004]
        let motion = [1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,0.10,0.020,0.010,0.0058,0.0033,0.0033,0.0033,0.0033]
        let face = [1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,0.055,0.025,0.015]
        let gradual = Array(repeating: 1.0, count: 20) + [0.30]
        // A high-confidence cut can legitimately create a very short shot.
        // Detector-specific clustering removes duplicate evidence; the public
        // ladder must not silently discard a second edit merely because it is
        // fewer than twelve frames away.
        let distances = Array(repeating: 2, count: 21)
        let radii = [1,1,1,1,1,2,2,2,2,2,2,2,2,3,3,3,3,3,3,4,4]
        let levels = CutAnalysisLevel.allCases.enumerated().map { index, level in
            var detectors: [CutDetectorKind] = [.hard]
            if level.rawValue >= -8 { detectors.append(.structural) }
            if level.rawValue >= -1 { detectors.append(.localChange) }
            if level.rawValue >= 3 { detectors.append(.motionJump) }
            if level.rawValue >= 8 { detectors.append(.faceCandidate) }
            if level.rawValue >= 10 { detectors.append(.gradualTransition) }
            return CutAnalysisLevelProfile(
                level: level,
                costUnits: index + 1,
                enabledDetectors: detectors,
                hardThreshold: hard[index],
                structuralThreshold: structural[index],
                localChangeThreshold: local[index],
                motionJumpThreshold: motion[index],
                faceCandidateThreshold: face[index],
                gradualTransitionThreshold: gradual[index],
                minimumDistanceFrames: distances[index],
                refinementRadiusFrames: radii[index]
            )
        }
        return try Self(levels: levels)
    }

    public static func load(from url: URL) throws -> Self {
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let profile = try decoder.decode(Self.self, from: data)
            try profile.validate()
            return profile
        } catch let error as CutAnalysisError {
            throw error
        } catch {
            throw CutAnalysisError.invalidProfile(error.localizedDescription)
        }
    }

    public func profile(for level: CutAnalysisLevel) -> CutAnalysisLevelProfile {
        // Validation guarantees a complete, ordered -10...+10 ladder.
        levels[level.rawValue - CutAnalysisLevel.allowedRange.lowerBound]
    }

    public func validate() throws {
        guard schema == Self.schema else {
            throw CutAnalysisError.invalidProfile("unsupported schema \(schema)")
        }
        guard levels.count == CutAnalysisLevel.allCases.count else {
            throw CutAnalysisError.invalidProfile("the profile must contain exactly 21 levels")
        }

        var previous: CutAnalysisLevelProfile?
        for (index, levelProfile) in levels.enumerated() {
            let expectedLevel = CutAnalysisLevel.allCases[index]
            guard levelProfile.level == expectedLevel else {
                throw CutAnalysisError.invalidProfile(
                    "level index \(index) must be \(expectedLevel.rawValue)"
                )
            }
            guard levelProfile.costUnits == index + 1 else {
                throw CutAnalysisError.invalidProfile(
                    "cost_units must increase linearly from 1 through 21"
                )
            }
            guard Set(levelProfile.enabledDetectors).count == levelProfile.enabledDetectors.count else {
                throw CutAnalysisError.invalidProfile(
                    "level \(levelProfile.level.rawValue) repeats an enabled detector"
                )
            }
            guard levelProfile.minimumDistanceFrames >= 1,
                  levelProfile.refinementRadiusFrames >= 0 else {
                throw CutAnalysisError.invalidProfile("frame distances must be nonnegative")
            }
            for detector in CutDetectorKind.allCases {
                let threshold = levelProfile.threshold(for: detector)
                guard threshold.isFinite, (0 ... 1).contains(threshold) else {
                    throw CutAnalysisError.invalidProfile(
                        "\(detector.rawValue) threshold at level \(levelProfile.level.rawValue) must be 0...1"
                    )
                }
            }

            if let previous {
                let previousDetectors = Set(previous.enabledDetectors)
                let currentDetectors = Set(levelProfile.enabledDetectors)
                guard previousDetectors.isSubset(of: currentDetectors) else {
                    throw CutAnalysisError.invalidProfile("enabled detectors must be cumulative")
                }
                guard levelProfile.minimumDistanceFrames <= previous.minimumDistanceFrames else {
                    throw CutAnalysisError.invalidProfile("minimum distance cannot increase with sensitivity")
                }
                for detector in CutDetectorKind.allCases {
                    guard levelProfile.threshold(for: detector) <= previous.threshold(for: detector) + 1e-12 else {
                        throw CutAnalysisError.invalidProfile(
                            "\(detector.rawValue) threshold cannot increase with sensitivity"
                        )
                    }
                }
            }
            previous = levelProfile
        }
    }
}
