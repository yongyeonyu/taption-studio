import AVFoundation
import CryptoKit
import Darwin
import Foundation

nonisolated struct AudioEnhancementDerivativeMetadata: Codable, Equatable, Sendable {
    let schema: String
    let runGeneration: UInt64
    let mediaIdentity: String
    let audioTrackIdentity: String
    let projectRevision: UInt64
    let engineID: AudioEnhancementEngineID
    let engineVersion: String
    let settings: AudioEnhancementSettings
    let outputCodec: AudioEnhancementOutputCodec
    let outputContainer: AudioEnhancementOutputContainer
    let sampleRate: Int
    let channelCount: Int
    let channelLayout: AudioEnhancementChannelLayout
    let algorithmicDelayFrames: Int
    let input: AudioEnhancementSignalMetrics
    let output: AudioEnhancementSignalMetrics
    let changedSampleCount: Int
    let processedFrameCount: Int
    let processingElapsedMilliseconds: Double
    let originalMediaSHA256: String
    let derivativeSHA256: String

    static let currentSchema = "taption.audio_enhancement_result.v2"
}

nonisolated struct AudioEnhancementDerivative: Sendable {
    let url: URL
    let sourceMediaURL: URL
    let metadata: AudioEnhancementDerivativeMetadata
}

nonisolated struct AudioEnhancementALACDerivativeStore {
    private static let maxWriteFrameCount = 4_096
    private static let stalePartialLifetime: TimeInterval = 24 * 60 * 60
    private static let destinationPublicationLock = NSLock()

    static func writeSourceAudio(
        pcm: AudioEnhancementPCM,
        channelLayout: AudioEnhancementChannelLayout,
        destinationURL: URL,
        run: AudioEnhancementRunToken
    ) throws {
        guard channelLayout.channelCount == pcm.channelCount,
              channelLayout.channelCount > 0 else {
            throw AudioEnhancementError.invalidChannelLayout
        }
        try AudioEnhancementInputAdmission.validate(pcm)
        try run.check()
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            throw AudioEnhancementError.outputDirectoryUnavailable
        }
        guard !fileManager.fileExists(atPath: destinationURL.path) else {
            throw AudioEnhancementError.destinationAlreadyExists
        }
        let temporaryURL = Self.temporaryURL(for: destinationURL)
        defer { try? fileManager.removeItem(at: temporaryURL) }
        do {
            try Self.writeALAC(
                samples: pcm.interleavedSamples,
                sampleRate: pcm.sampleRate,
                channelCount: pcm.channelCount,
                to: temporaryURL,
                run: run
            )
            _ = try Self.validateReadback(
                at: temporaryURL,
                expectedSamples: pcm.interleavedSamples,
                sampleRate: pcm.sampleRate,
                channelCount: pcm.channelCount,
                run: run
            )
            Self.destinationPublicationLock.lock()
            defer { Self.destinationPublicationLock.unlock() }
            try run.publish {
                guard !fileManager.fileExists(atPath: destinationURL.path) else {
                    throw AudioEnhancementError.destinationAlreadyExists
                }
                try fileManager.moveItem(at: temporaryURL, to: destinationURL)
            }
        } catch let error as AudioEnhancementError {
            throw error
        } catch {
            throw AudioEnhancementError.outputWriteFailed
        }
    }

    func render(
        source: AudioEnhancementSourceSnapshot,
        settings: AudioEnhancementSettings = .init(),
        destinationURL: URL,
        run: AudioEnhancementRunToken,
        onProgress: (@Sendable (AudioEnhancementProgress) -> Void)? = nil
    ) throws -> AudioEnhancementDerivative {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: source.mediaURL.path) else {
            throw AudioEnhancementError.sourceMediaMissing
        }
        guard !Self.sameFile(source.mediaURL, destinationURL) else {
            throw AudioEnhancementError.destinationIsOriginal
        }
        guard source.channelLayout.channelCount == source.pcm.channelCount,
              source.channelLayout.channelCount > 0,
              source.channelLayout.orderedChannelLabels.isEmpty
                || source.channelLayout.orderedChannelLabels.count
                    == source.channelLayout.channelCount else {
            throw AudioEnhancementError.invalidChannelLayout
        }
        try run.check()
        do {
            try fileManager.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            throw AudioEnhancementError.outputDirectoryUnavailable
        }
        Self.removeStalePartials(
            for: destinationURL,
            fileManager: fileManager
        )
        guard !fileManager.fileExists(atPath: destinationURL.path) else {
            throw AudioEnhancementError.destinationAlreadyExists
        }

        let originalChecksum = try Self.sha256(
            fileAt: source.mediaURL,
            run: run
        )
        guard originalChecksum == source.originalMediaSHA256 else {
            throw AudioEnhancementError.sourceChangedDuringRun
        }
        let engineResult = try AudioEnhancementProcessingEngine.process(
            source.pcm,
            settings: settings,
            run: run,
            onProgress: onProgress
        )
        try run.check()

        let temporaryURL = Self.temporaryURL(for: destinationURL)
        defer {
            if fileManager.fileExists(atPath: temporaryURL.path) {
                try? fileManager.removeItem(at: temporaryURL)
            }
        }

        do {
            try Self.writeALAC(
                samples: engineResult.samples,
                sampleRate: source.pcm.sampleRate,
                channelCount: source.pcm.channelCount,
                to: temporaryURL,
                run: run
            )
        } catch let error as AudioEnhancementError {
            throw error
        } catch {
            throw AudioEnhancementError.outputWriteFailed
        }

        let readback = try Self.validateReadback(
            at: temporaryURL,
            expectedSamples: engineResult.samples,
            sampleRate: source.pcm.sampleRate,
            channelCount: source.pcm.channelCount,
            run: run
        )
        let sourceChecksumAfterWrite = try Self.sha256(
            fileAt: source.mediaURL,
            run: run
        )
        guard sourceChecksumAfterWrite == originalChecksum else {
            throw AudioEnhancementError.sourceChangedDuringRun
        }
        let derivativeChecksum = try Self.sha256(
            fileAt: temporaryURL,
            run: run
        )

        let metadata = AudioEnhancementDerivativeMetadata(
            schema: AudioEnhancementDerivativeMetadata.currentSchema,
            runGeneration: run.generation,
            mediaIdentity: source.mediaIdentity,
            audioTrackIdentity: source.audioTrackIdentity,
            projectRevision: source.projectRevision,
            engineID: engineResult.engine,
            engineVersion: settings.processingVersion,
            settings: settings,
            outputCodec: .alac,
            outputContainer: .m4a,
            sampleRate: source.pcm.sampleRate,
            channelCount: source.pcm.channelCount,
            channelLayout: source.channelLayout,
            algorithmicDelayFrames: engineResult.algorithmicDelayFrames,
            input: engineResult.inputMetrics,
            output: readback.metrics,
            changedSampleCount: zip(source.pcm.interleavedSamples, engineResult.samples)
                .reduce(into: 0) { count, pair in
                    if pair.0 != pair.1 { count += 1 }
                },
            processedFrameCount: engineResult.processedFrameCount,
            processingElapsedMilliseconds: engineResult.processingElapsedMilliseconds,
            originalMediaSHA256: originalChecksum,
            derivativeSHA256: derivativeChecksum
        )

        Self.destinationPublicationLock.lock()
        defer { Self.destinationPublicationLock.unlock() }
        try run.publish {
            do {
                guard !fileManager.fileExists(atPath: destinationURL.path) else {
                    throw AudioEnhancementError.destinationAlreadyExists
                }
                try fileManager.moveItem(at: temporaryURL, to: destinationURL)
            } catch let error as AudioEnhancementError {
                throw error
            } catch {
                throw AudioEnhancementError.outputWriteFailed
            }
        }
        return AudioEnhancementDerivative(
            url: destinationURL,
            sourceMediaURL: source.mediaURL,
            metadata: metadata
        )
    }

    private static func temporaryURL(for destinationURL: URL) -> URL {
        let filename = destinationURL.deletingPathExtension().lastPathComponent
        let processID = ProcessInfo.processInfo.processIdentifier
        let createdAt = UInt64(Date().timeIntervalSince1970)
        let temporaryFilename = "\(filename).\(processID).\(createdAt).\(UUID().uuidString).partial.\(destinationURL.pathExtension)"
        return destinationURL.deletingLastPathComponent()
            .appendingPathComponent(temporaryFilename)
    }

    private static func removeStalePartials(
        for destinationURL: URL,
        fileManager: FileManager,
        now: Date = Date()
    ) {
        let directory = destinationURL.deletingLastPathComponent()
        let filename = destinationURL.deletingPathExtension().lastPathComponent
        let prefix = "\(filename)."
        let suffix = ".partial.\(destinationURL.pathExtension)"
        guard let candidates = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
        ) else {
            return
        }
        for candidate in candidates {
            let candidateName = candidate.lastPathComponent
            guard candidateName.hasPrefix(prefix), candidateName.hasSuffix(suffix) else {
                continue
            }
            guard isStalePartial(candidateName, now: now),
                  let values = try? candidate.resourceValues(
                    forKeys: [.isRegularFileKey, .isSymbolicLinkKey]
                  ),
                  values.isRegularFile == true,
                  values.isSymbolicLink != true else {
                continue
            }
            try? fileManager.removeItem(at: candidate)
        }
    }

    /// Project-open maintenance for crash leftovers whose exact destination is
    /// never rendered again. Callers must pass only the owned enhancement root.
    static func reapStalePartials(
        in rootDirectoryURL: URL,
        fileManager: FileManager = .default,
        now: Date = Date()
    ) {
        guard let enumerator = fileManager.enumerator(
            at: rootDirectoryURL,
            includingPropertiesForKeys: [
                .isDirectoryKey,
                .isRegularFileKey,
                .isSymbolicLinkKey
            ],
            options: [.skipsPackageDescendants]
        ) else {
            return
        }
        while let candidate = enumerator.nextObject() as? URL {
            guard let values = try? candidate.resourceValues(forKeys: [
                .isDirectoryKey,
                .isRegularFileKey,
                .isSymbolicLinkKey
            ]) else {
                continue
            }
            if values.isSymbolicLink == true {
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            guard values.isRegularFile == true,
                  isStalePartial(candidate.lastPathComponent, now: now) else {
                continue
            }
            try? fileManager.removeItem(at: candidate)
        }
    }

    private static func isStalePartial(_ filename: String, now: Date) -> Bool {
        let parts = filename.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 6,
              parts[parts.count - 2] == "partial",
              let processID = pid_t(parts[parts.count - 5]),
              let createdAt = TimeInterval(parts[parts.count - 4]),
              UUID(uuidString: String(parts[parts.count - 3])) != nil,
              now.timeIntervalSince1970 - createdAt >= stalePartialLifetime else {
            return false
        }
        return !isProcessAlive(processID)
    }

    private static func isProcessAlive(_ processID: pid_t) -> Bool {
        kill(processID, 0) == 0 || errno == EPERM
    }

    private static func writeALAC(
        samples: [Int16],
        sampleRate: Int,
        channelCount: Int,
        to url: URL,
        run: AudioEnhancementRunToken
    ) throws {
        guard let processingFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(sampleRate),
            channels: AVAudioChannelCount(channelCount),
            interleaved: true
        ) else {
            throw AudioEnhancementError.outputWriteFailed
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatAppleLossless,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let file = try AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
        var offset = 0
        while offset < samples.count {
            try run.check()
            let frameCount = min(maxWriteFrameCount, (samples.count - offset) / channelCount)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: processingFormat,
                frameCapacity: AVAudioFrameCount(frameCount)
            ), let destination = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList).first,
              let destinationSamples = destination.mData?.assumingMemoryBound(to: Int16.self) else {
                throw AudioEnhancementError.outputWriteFailed
            }
            buffer.frameLength = AVAudioFrameCount(frameCount)
            let sampleCount = frameCount * channelCount
            for index in 0..<sampleCount {
                destinationSamples[index] = samples[offset + index]
            }
            try file.write(from: buffer)
            offset += sampleCount
        }
        file.close()
    }

    private static func validateReadback(
        at url: URL,
        expectedSamples: [Int16],
        sampleRate: Int,
        channelCount: Int,
        run: AudioEnhancementRunToken
    ) throws -> (metrics: AudioEnhancementSignalMetrics, sampleCount: Int) {
        guard try isM4AContainer(at: url) else {
            throw AudioEnhancementError.outputFormatMismatch
        }
        let file: AVAudioFile
        do {
            file = try AVAudioFile(
                forReading: url,
                commonFormat: .pcmFormatInt16,
                interleaved: true
            )
        } catch {
            throw AudioEnhancementError.outputReadbackFailed
        }
        guard file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatAppleLossless,
              file.fileFormat.channelCount == AVAudioChannelCount(channelCount),
              abs(file.fileFormat.sampleRate - Double(sampleRate)) < 0.001,
              expectedSamples.count.isMultiple(of: channelCount),
              file.length == AVAudioFramePosition(expectedSamples.count / channelCount) else {
            throw AudioEnhancementError.outputFormatMismatch
        }
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: AVAudioFrameCount(maxWriteFrameCount)
        ), file.processingFormat.isInterleaved,
              let _ = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList).first?.mData else {
            throw AudioEnhancementError.outputReadbackFailed
        }

        var readSamples: [Int16] = []
        readSamples.reserveCapacity(expectedSamples.count)
        while file.framePosition < file.length {
            try run.check()
            let frameCount = AVAudioFrameCount(
                min(
                    AVAudioFramePosition(maxWriteFrameCount),
                    file.length - file.framePosition
                )
            )
            try file.read(into: buffer, frameCount: frameCount)
            guard buffer.frameLength == frameCount,
                  let samples = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList).first?.mData?
                    .assumingMemoryBound(to: Int16.self) else {
                throw AudioEnhancementError.outputReadbackFailed
            }
            let sampleCount = Int(buffer.frameLength) * Int(channelCount)
            readSamples.append(contentsOf: UnsafeBufferPointer(
                start: samples,
                count: sampleCount
            ))
        }
        guard readSamples.count == expectedSamples.count else {
            throw AudioEnhancementError.outputSampleCountMismatch(
                expected: expectedSamples.count,
                actual: readSamples.count
            )
        }
        for (index, pair) in zip(expectedSamples, readSamples).enumerated() {
            guard pair.0 == pair.1 else {
                throw AudioEnhancementError.outputSamplesMismatch(index: index)
            }
        }
        return (
            AudioEnhancementSignalMetrics.measure(
                samples: readSamples,
                sampleRate: sampleRate,
                channelCount: channelCount
            ),
            readSamples.count
        )
    }

    private static func isM4AContainer(at url: URL) throws -> Bool {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw AudioEnhancementError.outputReadbackFailed
        }
        defer { try? handle.close() }

        let header: Data
        do {
            header = try handle.read(upToCount: 12) ?? Data()
        } catch {
            throw AudioEnhancementError.outputReadbackFailed
        }
        guard header.count >= 8 else { return false }
        return header.subdata(in: 4..<8) == Data("ftyp".utf8)
    }

    private static func sha256(
        fileAt url: URL,
        run: AudioEnhancementRunToken
    ) throws -> String {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw AudioEnhancementError.sourceReadFailed
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            try run.check()
            let chunk: Data?
            do {
                chunk = try handle.read(upToCount: 1_048_576)
            } catch {
                throw AudioEnhancementError.sourceReadFailed
            }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func sameFile(_ lhs: URL, _ rhs: URL) -> Bool {
        let resolvedLHS = lhs.standardizedFileURL.resolvingSymlinksInPath()
        let resolvedRHS = rhs.standardizedFileURL.resolvingSymlinksInPath()
        if resolvedLHS == resolvedRHS {
            return true
        }
        let fileManager = FileManager.default
        guard let lhsAttributes = try? fileManager.attributesOfItem(atPath: lhs.path),
              let rhsAttributes = try? fileManager.attributesOfItem(atPath: rhs.path),
              let lhsSystem = lhsAttributes[.systemNumber] as? NSNumber,
              let rhsSystem = rhsAttributes[.systemNumber] as? NSNumber,
              let lhsFile = lhsAttributes[.systemFileNumber] as? NSNumber,
              let rhsFile = rhsAttributes[.systemFileNumber] as? NSNumber else {
            return false
        }
        return lhsSystem == rhsSystem && lhsFile == rhsFile
    }

}
