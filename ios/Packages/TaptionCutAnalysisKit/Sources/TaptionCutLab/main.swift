import CryptoKit
import Foundation
@_spi(Tuning) import TaptionCutAnalysisKit

#if canImport(Darwin)
import Darwin
#endif

private let canonicalRepetitions = 7
private let runOrderStrategy = "balanced_repetition_v1"
private let peakRSSSemantics = "process_high_water_mark_bytes_at_run_completion_cumulative_within_invocation"
private let physicalFootprintSemantics =
    "darwin_task_vm_info_phys_footprint_bytes_sampled_every_25ms_"
        + "during_each_recorded_analyze_call_start_end_peak_"
        + "zero_when_unsupported_or_unavailable"
private let scratchBytesSemantics =
    "logical_retained_dense_flow_buffers_plus_current_flow_upper_bound"
private let cacheBytesSemantics =
    "logical_feature_flow_and_transition_payload_bytes_excluding_allocator_overhead"

private struct LabBoundary: Encodable {
    let frame: Int
    let kind: String
    let score: Double
    let minimumLevel: Int
}

private struct LabRun: Encodable {
    let level: Int
    let repetition: Int
    let runOrder: Int
    let cacheMode: String
    let costUnits: Int
    let decodedFrameCount: Int
    let candidateCount: Int
    let verifiedCount: Int
    let rejectedCount: Int
    let detectedFrames: [Int]
    let boundaries: [LabBoundary]
    let decodeSeconds: Double
    let featureExtractionSeconds: Double
    let candidateSeconds: Double
    let refinementSeconds: Double
    let verificationSeconds: Double
    let analysisSeconds: Double
    let totalSeconds: Double
    let peakRSSBytes: UInt64
    let physicalFootprintStartBytes: UInt64
    let physicalFootprintEndBytes: UInt64
    let physicalFootprintPeakBytes: UInt64
    let tuningTelemetry: CutAnalysisTuningTelemetry?
}

private struct LabReport: Encodable {
    let schema = "taption_cut_analysis_results_v1"
    let mode: String
    let sourceVideo: String
    let sourceVideoSHA256: String
    let fixtureIdentity: String
    let sourceFPS: Double
    let totalFrames: Int
    let sharedFeatureCache: Bool
    let measurementRepetitions: Int
    let unrecordedWarmupRuns: Int
    let runOrderStrategy: String
    let peakRSSSemantics: String
    let physicalFootprintSemantics: String
    let scratchBytesSemantics: String
    let cacheBytesSemantics: String
    let packageRoot: String
    let packageSourceSHA256: String
    let executablePath: String
    let executableSHA256: String
    let profileOrigin: String
    let profileManifest: String
    let profileSHA256: String
    let buildConfiguration: String
    let engineOptions: CutAnalysisEngineOptions
    let runs: [LabRun]
}

private struct PhysicalFootprintMeasurement: Sendable {
    let startBytes: UInt64
    let endBytes: UInt64
    let peakBytes: UInt64
}

private actor PhysicalFootprintSampler {
    private static let interval = Duration.milliseconds(25)

    private let startBytes: UInt64
    private var latestBytes: UInt64
    private var peakBytes: UInt64
    private var stopped = false

    init() {
        let initialBytes = currentPhysicalFootprintBytes()
        startBytes = initialBytes
        latestBytes = initialBytes
        peakBytes = initialBytes
    }

    func sampleUntilStopped() async {
        while !stopped {
            record(currentPhysicalFootprintBytes())
            try? await Task.sleep(for: Self.interval)
        }
    }

    func stop() -> PhysicalFootprintMeasurement {
        record(currentPhysicalFootprintBytes())
        stopped = true
        return PhysicalFootprintMeasurement(
            startBytes: startBytes,
            endBytes: latestBytes,
            peakBytes: peakBytes
        )
    }

    private func record(_ bytes: UInt64) {
        latestBytes = bytes
        peakBytes = max(peakBytes, bytes)
    }
}

private func currentPhysicalFootprintBytes() -> UInt64 {
    #if canImport(Darwin)
    var information = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
        MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
    )
    let result: kern_return_t = withUnsafeMutablePointer(to: &information) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
            task_info(
                mach_task_self_,
                task_flavor_t(TASK_VM_INFO),
                rebound,
                &count
            )
        }
    }
    guard result == KERN_SUCCESS else { return 0 }
    return information.phys_footprint
    #else
    return 0
    #endif
}

private struct ExplicitOptionalInteger: Encodable {
    let value: Int?

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let value {
            try container.encode(value)
        } else {
            try container.encodeNil()
        }
    }
}

private struct DiagnosticReport: Encodable {
    let schema = "taption_cut_analysis_diagnostics_v2"
    let sourceVideo: String
    let sourceVideoSHA256: String
    let sourceFPS: Double
    let totalFrames: Int
    let preparedLevel: ExplicitOptionalInteger
    let includesGradualTransitions: Bool
    let packageRoot: String
    let packageSourceSHA256: String
    let executablePath: String
    let executableSHA256: String
    let profileOrigin: String
    let profileManifest: String
    let profileSHA256: String
    let buildConfiguration: String
    let transitions: [CutAnalysisTransitionDiagnostic]
}

private struct DiagnosticVideoSnapshot {
    let directoryURL: URL
    let videoURL: URL
    let sha256: String
}

private enum LabMode: String {
    case tune
    case cold
    case diagnostics
}

private struct LabArguments {
    let mode: LabMode
    let videoURL: URL
    let level: CutAnalysisLevel?
    let levels: [CutAnalysisLevel]?
    let warmupRuns: Int
    let profileURL: URL?
    let outputURL: URL?
    let packageRootURL: URL?
    let repetitions: Int
    let fixtureIdentity: String
    let includesGradualTransitions: Bool
    let engineOptions: CutAnalysisEngineOptions

    static func parse(_ arguments: [String]) throws -> Self {
        guard let modeText = arguments.first,
              let mode = LabMode(rawValue: modeText) else {
            throw LabError.usage
        }
        var videoURL: URL?
        var level: CutAnalysisLevel?
        var levels: [CutAnalysisLevel]?
        var warmupRuns = 1
        var profileURL: URL?
        var outputURL: URL?
        var packageRootURL: URL?
        var repetitions = canonicalRepetitions
        var fixtureIdentity: String?
        var includesGradualTransitions = true
        var engineOptions = CutAnalysisEngineOptions.shipping
        var index = 1
        while index < arguments.count {
            let option = arguments[index]
            guard index + 1 < arguments.count else { throw LabError.usage }
            let value = arguments[index + 1]
            switch option {
            case "--video":
                videoURL = fileURL(value)
            case "--level":
                guard let rawLevel = Int(value) else { throw LabError.usage }
                level = try CutAnalysisLevel(validating: rawLevel)
            case "--levels":
                // Benchmark subset, for example "-10,-5,0,10"; cold mode only.
                levels = try value.split(separator: ",").map { text in
                    guard let rawLevel = Int(text) else { throw LabError.usage }
                    return try CutAnalysisLevel(validating: rawLevel)
                }
            case "--warmup-runs":
                guard let parsed = Int(value), (0 ... 1).contains(parsed) else {
                    throw LabError.usage
                }
                warmupRuns = parsed
            case "--profile":
                profileURL = fileURL(value)
            case "--output":
                outputURL = fileURL(value)
            case "--package-root":
                packageRootURL = fileURL(value)
            case "--repetitions":
                guard let parsed = Int(value), parsed >= 1 else {
                    throw LabError.invalidRepetitions
                }
                repetitions = parsed
            case "--engine-options":
                // JSON object, for example
                // {"verification_lattice":false,"cadence_audit":false,
                //  "plus_ten_every_pair":true,"decode_maximum_long_side":960}
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .convertFromSnakeCase
                guard let parsed = try? decoder.decode(
                    CutAnalysisEngineOptions.self,
                    from: Data(value.utf8)
                ) else { throw LabError.usage }
                engineOptions = parsed
            case "--fixture-identity":
                fixtureIdentity = value
            case "--includes-gradual-transitions":
                guard value == "true" || value == "false" else {
                    throw LabError.usage
                }
                includesGradualTransitions = value == "true"
            default:
                throw LabError.unknownOption(option)
            }
            index += 2
        }
        guard let videoURL else { throw LabError.usage }
        if mode == .diagnostics, level != nil, !includesGradualTransitions {
            throw LabError.usage
        }
        let inferredIdentity = videoURL.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "-", with: "_")
        return Self(
            mode: mode,
            videoURL: videoURL,
            level: level,
            levels: levels,
            warmupRuns: warmupRuns,
            profileURL: profileURL,
            outputURL: outputURL,
            packageRootURL: packageRootURL,
            repetitions: repetitions,
            fixtureIdentity: fixtureIdentity ?? inferredIdentity,
            includesGradualTransitions: includesGradualTransitions,
            engineOptions: engineOptions
        )
    }

    private static func fileURL(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
    }
}

private enum LabError: Error, LocalizedError {
    case usage
    case unknownOption(String)
    case invalidRepetitions
    case invalidSourceVideo(String)
    case invalidPackageRoot(String)
    case cannotResolveExecutable
    case cannotEncodeProfile
    case inputChangedDuringRun(String)
    case outputAlreadyExists(String)

    var errorDescription: String? {
        switch self {
        case .usage:
            """
            Usage:
              TaptionCutLab tune --video PATH [--fixture-identity ID] [--repetitions N] [--profile PATH] [--package-root PATH] [--output PATH]
              TaptionCutLab cold --video PATH [--level -10...10] [--fixture-identity ID] [--repetitions N] [--profile PATH] [--package-root PATH] [--output PATH]
              TaptionCutLab diagnostics --video PATH [--level -10...10] [--includes-gradual-transitions true|false] [--profile PATH] [--package-root PATH] [--output PATH]

            The canonical seal run uses cold mode without --level and the default 7 repetitions.
            """
        case let .unknownOption(option):
            "Unknown option: \(option)"
        case .invalidRepetitions:
            "--repetitions must be at least 1; the canonical seal requires 7."
        case let .invalidSourceVideo(path):
            "The diagnostic source video is unavailable or invalid: \(path)"
        case let .invalidPackageRoot(path):
            "Package root is unavailable or invalid: \(path)"
        case .cannotResolveExecutable:
            "The running TaptionCutLab executable could not be resolved."
        case .cannotEncodeProfile:
            "The active cut-analysis profile could not be encoded for provenance."
        case let .inputChangedDuringRun(input):
            "The \(input) changed during measurement; discard this run and retry from a stable checkout."
        case let .outputAlreadyExists(path):
            "Output already exists; choose a new path: \(path)"
        }
    }
}

@main
private enum TaptionCutLabMain {
    static func main() async {
        do {
            let arguments = try LabArguments.parse(Array(CommandLine.arguments.dropFirst()))
            if let outputURL = arguments.outputURL,
               FileManager.default.fileExists(atPath: outputURL.path) {
                throw LabError.outputAlreadyExists(outputURL.path)
            }
            let analyzer = try TaptionCutAnalyzer(
                profileURL: arguments.profileURL,
                engineOptions: arguments.engineOptions
            )
            let packageRoot = try resolvedPackageRoot(arguments.packageRootURL)
            let executableURL = try resolvedExecutableURL()
            let profileManifest = try encodedProfileManifest(analyzer.profile)
            let profileOrigin = arguments.profileURL == nil ? "bundled" : "custom"
            let initialSourceVideoSHA256 = try sha256(of: arguments.videoURL)
            let initialPackageSourceSHA256 = try packageSourceSHA256(packageRoot)
            let initialExecutableSHA256 = try sha256(of: executableURL)
            if arguments.mode == .diagnostics {
                let snapshot = try diagnosticVideoSnapshot(
                    of: arguments.videoURL,
                    expectedSHA256: initialSourceVideoSHA256
                )
                defer { try? FileManager.default.removeItem(at: snapshot.directoryURL) }
                let cache = if let level = arguments.level {
                    try await analyzer.prepare(videoURL: snapshot.videoURL, level: level)
                } else {
                    try await analyzer.prepare(videoURL: snapshot.videoURL)
                }
                let transitions = if arguments.level != nil {
                    try analyzer.incompleteTransitionDiagnosticsForEvaluation(
                        prepared: cache,
                        includesGradualTransitions: arguments.includesGradualTransitions
                    )
                } else {
                    try analyzer.transitionDiagnostics(
                        prepared: cache,
                        includesGradualTransitions: arguments.includesGradualTransitions
                    )
                }
                guard try sha256(of: arguments.videoURL) == snapshot.sha256 else {
                    throw LabError.inputChangedDuringRun("source video")
                }
                guard try packageSourceSHA256(packageRoot) == initialPackageSourceSHA256 else {
                    throw LabError.inputChangedDuringRun("package source tree")
                }
                guard try sha256(of: executableURL) == initialExecutableSHA256 else {
                    throw LabError.inputChangedDuringRun("TaptionCutLab executable")
                }
                let report = DiagnosticReport(
                    sourceVideo: arguments.videoURL.path,
                    sourceVideoSHA256: snapshot.sha256,
                    sourceFPS: cache.sourceFPS,
                    totalFrames: cache.totalFrames,
                    preparedLevel: ExplicitOptionalInteger(
                        value: cache.preparedLevel?.rawValue
                    ),
                    includesGradualTransitions: arguments.includesGradualTransitions,
                    packageRoot: packageRoot.path,
                    packageSourceSHA256: initialPackageSourceSHA256,
                    executablePath: executableURL.path,
                    executableSHA256: initialExecutableSHA256,
                    profileOrigin: profileOrigin,
                    profileManifest: profileManifest,
                    profileSHA256: sha256(Data(profileManifest.utf8)),
                    buildConfiguration: buildConfiguration,
                    transitions: transitions
                )
                try write(report, to: arguments.outputURL)
                return
            }

            let levels = arguments.mode == .tune
                ? CutAnalysisLevel.allCases
                : arguments.level.map { [$0] }
                    ?? arguments.levels
                    ?? CutAnalysisLevel.allCases
            var runs: [LabRun] = []
            runs.reserveCapacity(levels.count * arguments.repetitions)
            var sourceFPS = 0.0
            var totalFrames = 0
            var unrecordedWarmupRuns = 0

            if arguments.mode == .cold,
               arguments.warmupRuns > 0,
               let warmupLevel = levels.first {
                let warmup = try await analyzer.analyze(
                    videoURL: arguments.videoURL,
                    level: warmupLevel
                )
                sourceFPS = warmup.sourceFPS
                totalFrames = warmup.totalFrames
                unrecordedWarmupRuns = 1
            }

            let sharedCache = arguments.mode == .tune
                ? try await analyzer.prepare(videoURL: arguments.videoURL)
                : nil
            if let sharedCache {
                sourceFPS = sharedCache.sourceFPS
                totalFrames = sharedCache.totalFrames
            }

            var runOrder = 0
            for repetition in 1 ... arguments.repetitions {
                for level in balancedLevelOrder(levels, repetition: repetition) {
                    let physicalFootprintSampler = PhysicalFootprintSampler()
                    let physicalFootprintTask = Task.detached(priority: .utility) {
                        await physicalFootprintSampler.sampleUntilStopped()
                    }
                    let result: CutAnalysisResult
                    let tuningTelemetry: CutAnalysisTuningTelemetry?
                    do {
                        if let sharedCache {
                            result = try await analyzer.analyze(prepared: sharedCache, level: level)
                            tuningTelemetry = nil
                        } else {
                            let tuningRun = try await analyzer.analyzeWithTuningTelemetry(
                                videoURL: arguments.videoURL,
                                level: level
                            )
                            result = tuningRun.result
                            tuningTelemetry = tuningRun.telemetry
                        }
                    } catch {
                        _ = await physicalFootprintSampler.stop()
                        physicalFootprintTask.cancel()
                        await physicalFootprintTask.value
                        throw error
                    }
                    let physicalFootprint = await physicalFootprintSampler.stop()
                    physicalFootprintTask.cancel()
                    await physicalFootprintTask.value
                    sourceFPS = result.sourceFPS
                    totalFrames = result.totalFrames
                    runOrder += 1
                    runs.append(makeRun(
                        result: result,
                        repetition: repetition,
                        runOrder: runOrder,
                        cacheMode: sharedCache == nil ? "cold" : "shared",
                        costUnits: analyzer.profile.profile(for: level).costUnits,
                        physicalFootprint: physicalFootprint,
                        tuningTelemetry: tuningTelemetry
                    ))
                }
            }

            guard try sha256(of: arguments.videoURL) == initialSourceVideoSHA256 else {
                throw LabError.inputChangedDuringRun("source video")
            }
            guard try packageSourceSHA256(packageRoot) == initialPackageSourceSHA256 else {
                throw LabError.inputChangedDuringRun("package source tree")
            }
            guard try sha256(of: executableURL) == initialExecutableSHA256 else {
                throw LabError.inputChangedDuringRun("TaptionCutLab executable")
            }

            let report = LabReport(
                mode: arguments.mode.rawValue,
                sourceVideo: arguments.videoURL.path,
                sourceVideoSHA256: initialSourceVideoSHA256,
                fixtureIdentity: arguments.fixtureIdentity,
                sourceFPS: sourceFPS,
                totalFrames: totalFrames,
                sharedFeatureCache: sharedCache != nil,
                measurementRepetitions: arguments.repetitions,
                unrecordedWarmupRuns: unrecordedWarmupRuns,
                runOrderStrategy: runOrderStrategy,
                peakRSSSemantics: peakRSSSemantics,
                physicalFootprintSemantics: physicalFootprintSemantics,
                scratchBytesSemantics: scratchBytesSemantics,
                cacheBytesSemantics: cacheBytesSemantics,
                packageRoot: packageRoot.path,
                packageSourceSHA256: initialPackageSourceSHA256,
                executablePath: executableURL.path,
                executableSHA256: initialExecutableSHA256,
                profileOrigin: profileOrigin,
                profileManifest: profileManifest,
                profileSHA256: sha256(Data(profileManifest.utf8)),
                buildConfiguration: buildConfiguration,
                engineOptions: arguments.engineOptions,
                runs: runs
            )
            try write(report, to: arguments.outputURL)
        } catch {
            let message = "TaptionCutLab: \(error.localizedDescription)\n"
            FileHandle.standardError.write(Data(message.utf8))
            Foundation.exit(EXIT_FAILURE)
        }
    }

    private static var buildConfiguration: String {
        #if DEBUG
        "debug"
        #else
        "release"
        #endif
    }

    private static func balancedLevelOrder(
        _ levels: [CutAnalysisLevel],
        repetition: Int
    ) -> [CutAnalysisLevel] {
        guard levels.count > 1 else { return levels }
        let pairIndex = (repetition - 1) / 2
        let rotationStride = max(1, levels.count / 3)
        let shift = (pairIndex * rotationStride) % levels.count
        let rotated = Array(levels[shift...]) + Array(levels[..<shift])
        return repetition.isMultiple(of: 2) ? Array(rotated.reversed()) : rotated
    }

    private static func peakResidentBytes() -> UInt64 {
        #if canImport(Darwin)
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        return UInt64(max(0, usage.ru_maxrss))
        #else
        return 0
        #endif
    }

    private static func makeRun(
        result: CutAnalysisResult,
        repetition: Int,
        runOrder: Int,
        cacheMode: String,
        costUnits: Int,
        physicalFootprint: PhysicalFootprintMeasurement,
        tuningTelemetry: CutAnalysisTuningTelemetry?
    ) -> LabRun {
        LabRun(
            level: result.level.rawValue,
            repetition: repetition,
            runOrder: runOrder,
            cacheMode: cacheMode,
            costUnits: costUnits,
            decodedFrameCount: result.decodedFrameCount,
            candidateCount: result.candidateCount,
            verifiedCount: result.verifiedCount,
            rejectedCount: result.rejectedCount,
            detectedFrames: result.detectedFrames,
            boundaries: result.boundaries.map {
                LabBoundary(
                    frame: $0.frame,
                    kind: $0.kind.rawValue,
                    score: $0.score,
                    minimumLevel: $0.minimumLevel.rawValue
                )
            },
            decodeSeconds: result.decodeSeconds,
            featureExtractionSeconds: result.featureExtractionSeconds,
            candidateSeconds: result.candidateSeconds,
            refinementSeconds: result.refinementSeconds,
            verificationSeconds: result.verificationSeconds,
            analysisSeconds: result.analysisSeconds,
            totalSeconds: result.totalSeconds,
            peakRSSBytes: peakResidentBytes(),
            physicalFootprintStartBytes: physicalFootprint.startBytes,
            physicalFootprintEndBytes: physicalFootprint.endBytes,
            physicalFootprintPeakBytes: physicalFootprint.peakBytes,
            tuningTelemetry: tuningTelemetry
        )
    }

    private static func resolvedPackageRoot(_ explicitURL: URL?) throws -> URL {
        let compiledSourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .standardizedFileURL
        let root = (explicitURL ?? compiledSourceRoot).standardizedFileURL
        let packageFile = root.appendingPathComponent("Package.swift")
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        let rootValues = try? root.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        let packageValues = try? packageFile.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        let sourceValues = try? sources.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard rootValues?.isDirectory == true,
              rootValues?.isSymbolicLink != true,
              packageValues?.isRegularFile == true,
              packageValues?.isSymbolicLink != true,
              sourceValues?.isDirectory == true,
              sourceValues?.isSymbolicLink != true else {
            throw LabError.invalidPackageRoot(root.path)
        }
        return root
    }

    private static func diagnosticVideoSnapshot(
        of sourceURL: URL,
        expectedSHA256: String
    ) throws -> DiagnosticVideoSnapshot {
        let values = try? sourceURL.resourceValues(
            forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
        )
        guard values?.isRegularFile == true, values?.isSymbolicLink != true else {
            throw LabError.invalidSourceVideo(sourceURL.path)
        }
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionCutLab-diagnostics-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: false
            )
            let snapshotURL = directoryURL.appendingPathComponent(
                "source.\(sourceURL.pathExtension.isEmpty ? "video" : sourceURL.pathExtension)"
            )
            try FileManager.default.copyItem(at: sourceURL, to: snapshotURL)
            let snapshotSHA256 = try sha256(of: snapshotURL)
            guard snapshotSHA256 == expectedSHA256 else {
                throw LabError.inputChangedDuringRun("source video while snapshotting")
            }
            return DiagnosticVideoSnapshot(
                directoryURL: directoryURL,
                videoURL: snapshotURL,
                sha256: snapshotSHA256
            )
        } catch {
            try? FileManager.default.removeItem(at: directoryURL)
            throw error
        }
    }

    private static func resolvedExecutableURL() throws -> URL {
        if let executableURL = Bundle.main.executableURL?.standardizedFileURL,
           FileManager.default.fileExists(atPath: executableURL.path) {
            return executableURL
        }
        guard let argument = CommandLine.arguments.first, !argument.isEmpty else {
            throw LabError.cannotResolveExecutable
        }
        let url = URL(fileURLWithPath: argument).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw LabError.cannotResolveExecutable
        }
        return url
    }

    private static func packageSourceSHA256(_ packageRoot: URL) throws -> String {
        var files = [packageRoot.appendingPathComponent("Package.swift")]
        let sources = packageRoot.appendingPathComponent("Sources", isDirectory: true)
        if let enumerator = FileManager.default.enumerator(
            at: sources,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true,
                      values.isSymbolicLink != true,
                      ["swift", "json"].contains(fileURL.pathExtension.lowercased()) else {
                    continue
                }
                files.append(fileURL)
            }
        }
        files.sort { relativePath($0, to: packageRoot) < relativePath($1, to: packageRoot) }
        var hasher = SHA256()
        for fileURL in files {
            hasher.update(data: Data(relativePath(fileURL, to: packageRoot).utf8))
            hasher.update(data: Data([0]))
            let handle = try FileHandle(forReadingFrom: fileURL)
            while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            try handle.close()
            hasher.update(data: Data([0]))
        }
        return hexDigest(hasher.finalize())
    }

    private static func relativePath(_ fileURL: URL, to packageRoot: URL) -> String {
        let root = packageRoot.standardizedFileURL.path
        let path = fileURL.standardizedFileURL.path
        return String(path.dropFirst(min(path.count, root.count + 1)))
    }

    private static func encodedProfileManifest(_ profile: CutAnalysisProfile) throws -> String {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(profile)
        guard let manifest = String(data: data, encoding: .utf8) else {
            throw LabError.cannotEncodeProfile
        }
        return manifest
    }

    private static func write<Report: Encodable>(_ report: Report, to outputURL: URL?) throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(report)
        if let outputURL {
            try writeAtomicallyWithoutOverwriting(data, to: outputURL)
        } else {
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data([0x0A]))
        }
    }

    private static func writeAtomicallyWithoutOverwriting(_ data: Data, to outputURL: URL) throws {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: outputURL.path) else {
            throw LabError.outputAlreadyExists(outputURL.path)
        }
        let stagingURL = outputURL.deletingLastPathComponent().appendingPathComponent(
            ".\(outputURL.lastPathComponent).\(UUID().uuidString).tmp"
        )
        defer { try? fileManager.removeItem(at: stagingURL) }
        try data.write(to: stagingURL, options: .withoutOverwriting)
        do {
            // A hard link publishes the fully written file in one filesystem
            // operation and fails atomically if another result owns the path.
            try fileManager.linkItem(at: stagingURL, to: outputURL)
        } catch {
            if fileManager.fileExists(atPath: outputURL.path) {
                throw LabError.outputAlreadyExists(outputURL.path)
            }
            throw error
        }
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hexDigest(hasher.finalize())
    }

    private static func sha256(_ data: Data) -> String {
        hexDigest(SHA256.hash(data: data))
    }

    private static func hexDigest<Digest: Sequence>(_ digest: Digest) -> String where Digest.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
