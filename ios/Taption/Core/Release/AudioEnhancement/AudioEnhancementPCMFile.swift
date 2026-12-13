import AVFoundation
#if targetEnvironment(macCatalyst)
import CoreAudio
#endif
import Darwin
import Foundation

/// Disk-backed PCM with a fixed read window. No duration-sized audio arrays.
nonisolated final class AudioEnhancementPCMFile {
    let url: URL
    let sampleRate: Int
    let channelCount: Int
    let frameCount: Int
    let codec: AudioFormatID
    private let file: AVAudioFile
    private let buffer: AVAudioPCMBuffer
    private var cachedStart = 0
    private var cachedSamples: [Int16] = []
    private static let readFrames = 32_768

    init(_ url: URL) throws {
        self.url = url
        file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: true)
        sampleRate = Int(file.processingFormat.sampleRate.rounded())
        channelCount = Int(file.processingFormat.channelCount)
        frameCount = Int(file.length)
        codec = file.fileFormat.streamDescription.pointee.mFormatID
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(Self.readFrames)),
              file.processingFormat.isInterleaved else {
            throw AudioEnhancementError.sourceReadFailed
        }
        self.buffer = buffer
        try AudioEnhancementInputAdmission.validate(.init(sampleRate: sampleRate,
            channelCount: channelCount, interleavedSamples: Array(repeating: 0, count: channelCount)))
        guard frameCount > 0 else { throw AudioEnhancementError.invalidSampleCount }
    }

    func read(_ range: Range<Int>) throws -> [Int16] {
        guard range.lowerBound >= 0, range.upperBound <= frameCount,
              range.count <= Self.readFrames else { throw AudioEnhancementError.invalidSampleCount }
        guard !range.isEmpty else { return [] }
        let cachedEnd = cachedStart + cachedSamples.count / channelCount
        if range.lowerBound < cachedStart || range.upperBound > cachedEnd {
            cachedStart = range.lowerBound
            file.framePosition = AVAudioFramePosition(cachedStart)
            let count = min(Self.readFrames, frameCount - cachedStart)
            cachedSamples.removeAll(keepingCapacity: true)
            // AVAudioFile can return a short read after seeking, before EOF.
            while cachedSamples.count < count * channelCount {
                let remaining = count - cachedSamples.count / channelCount
                try file.read(into: buffer, frameCount: AVAudioFrameCount(remaining))
                let received = Int(buffer.frameLength)
                guard received > 0, received <= remaining,
                      let pointer = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
                        .first?.mData?.assumingMemoryBound(to: Int16.self) else {
                    throw AudioEnhancementError.sourceReadFailed
                }
                cachedSamples.append(contentsOf: UnsafeBufferPointer(start: pointer,
                    count: received * channelCount))
            }
        }
        let start = (range.lowerBound - cachedStart) * channelCount
        return Array(cachedSamples[start..<(start + range.count * channelCount)])
    }

    static func decode(asset: AVAsset, to url: URL, run: AudioEnhancementRunToken)
        throws -> (pcm: AudioEnhancementPCMFile, trackID: CMPersistentTrackID) {
        phase("decode_started", run: run)
        guard let track = asset.tracks(withMediaType: .audio).first else {
            throw AudioEnhancementError.sourceReadFailed
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track,
                                              outputSettings: AudioWaveformExtractor.pcmOutputSettings())
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AudioEnhancementError.sourceReadFailed }
        reader.add(output)
        guard reader.startReading() else { throw AudioEnhancementError.sourceReadFailed }
        var writer: AudioEnhancementPCMFileWriter?
        defer { reader.cancelReading(); writer?.close() }
        var frames = 0
        var lastLog = Date.distantPast
        while reader.status == .reading {
            try run.check()
            let consumed = try autoreleasepool { () throws -> Bool in
                guard let sample = output.copyNextSampleBuffer() else { return false }
                guard let description = CMSampleBufferGetFormatDescription(sample),
                      let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
                      format.mFormatID == kAudioFormatLinearPCM,
                      format.mBitsPerChannel == 16,
                      let block = CMSampleBufferGetDataBuffer(sample) else {
                    throw AudioEnhancementError.sourceReadFailed
                }
                let rate = Int(format.mSampleRate.rounded())
                let channels = Int(format.mChannelsPerFrame)
                if writer == nil {
                    try AudioEnhancementInputAdmission.validate(.init(sampleRate: rate,
                        channelCount: channels, interleavedSamples: Array(repeating: 0, count: channels)))
                    writer = try AudioEnhancementPCMFileWriter(url, sampleRate: rate, channelCount: channels)
                }
                guard let writer, writer.sampleRate == rate, writer.channelCount == channels else {
                    throw AudioEnhancementError.sourceReadFailed
                }
                let length = CMBlockBufferGetDataLength(block)
                guard length.isMultiple(of: 2 * channels) else {
                    throw AudioEnhancementError.sourceReadFailed
                }
                for offset in stride(from: 0, to: length / 2, by: 4_096 * channels) {
                    try run.check()
                    let count = min(4_096 * channels, length / 2 - offset)
                    var samples = [Int16](repeating: 0, count: count)
                    let copied = samples.withUnsafeMutableBytes {
                        CMBlockBufferCopyDataBytes(block, atOffset: offset * 2,
                                                   dataLength: count * 2, destination: $0.baseAddress!)
                    }
                    guard copied == noErr else { throw AudioEnhancementError.sourceReadFailed }
                    try writer.append(samples)
                    frames += count / channels
                }
                if Date().timeIntervalSince(lastLog) >= 1 {
                    phase("decode_progress", run: run, frames: frames)
                    lastLog = Date()
                }
                return true
            }
            if !consumed { break }
        }
        guard reader.status == .completed, let writer else { throw AudioEnhancementError.sourceReadFailed }
        writer.close()
        let pcm = try AudioEnhancementPCMFile(url)
        let duration = CMTimeGetSeconds(track.timeRange.duration)
        guard duration.isFinite,
              abs(Double(pcm.frameCount) / Double(pcm.sampleRate) - duration) < 0.05 else {
            throw AudioEnhancementError.invalidSampleCount
        }
        phase("decode_finished", run: run, frames: pcm.frameCount,
              fields: ["sample_rate": .int(pcm.sampleRate), "channels": .int(pcm.channelCount)])
        return (pcm, track.trackID)
    }

    func processStage(engine: AudioEnhancementEngineID, controls: AudioEnhancementStageControls,
                      to destination: URL, scratch: URL, run: AudioEnhancementRunToken,
                      onProgress: (@Sendable (AudioEnhancementProgress) -> Void)?) throws -> AudioEnhancementPCMFile {
        let writer = try AudioEnhancementPCMFileWriter(destination, sampleRate: sampleRate, channelCount: channelCount)
        var writerIsOpen = true
        defer {
            if writerIsOpen { writer.close() }
        }
        let hop = sampleRate / 100
        if engine == .webRTCAudioProcessing {
            let mode = WebRTCAPMNoiseSuppressor.Level(rawValue: min(3, max(0, (controls.noiseReductionLevel - 1) * 4 / 10)))!
            let suppressors = try (0..<channelCount).map { _ in
                try WebRTCAPMNoiseSuppressor(sampleRate: sampleRate, level: mode)
            }
            let wet = WebRTCAudioEnhancementEngine.phaseWetMix(
                noiseReductionLevel: controls.noiseReductionLevel
            )
            let gain = 1 + 0.12 * Double(controls.speechEnhancementLevel - 1) / 9
            let hops = (frameCount + hop - 1) / hop
            let latency = WebRTCAudioEnhancementEngine.latencySamples(at: sampleRate)
            let wetURL = scratch.appendingPathComponent("webrtc-\(UUID().uuidString).caf")
            let channelURLs = (0..<channelCount).map {
                scratch.appendingPathComponent("webrtc-phase-\(UUID().uuidString)-\($0).pcm")
            }
            var channelHandles: [FileHandle] = []
            defer {
                channelHandles.forEach { try? $0.close() }
                try? FileManager.default.removeItem(at: wetURL)
                channelURLs.forEach { try? FileManager.default.removeItem(at: $0) }
            }
            let wetWriter = try AudioEnhancementPCMFileWriter(
                wetURL, sampleRate: sampleRate, channelCount: channelCount
            )
            var wetWriterIsOpen = true
            defer {
                if wetWriterIsOpen { wetWriter.close() }
            }
            for start in stride(from: 0, to: frameCount + latency, by: hop) {
                try run.check()
                let end = min(frameCount, start + hop)
                let input = start < end ? try read(start..<end) : []
                let outputStart = max(0, start - latency)
                let outputEnd = min(frameCount, start + hop - latency)
                var result = [Int16](repeating: 0, count: (outputEnd - outputStart) * channelCount)
                for channel in 0..<channelCount {
                    var mono = [Int16](repeating: 0, count: hop)
                    for i in 0..<(input.count / channelCount) { mono[i] = input[i * channelCount + channel] }
                    let filtered = try suppressors[channel].append(mono)
                    guard filtered.count == hop else { throw AudioEnhancementError.invalidSampleCount }
                    for frame in outputStart..<outputEnd {
                        let index = (frame - outputStart) * channelCount + channel
                        let wetIndex = frame + latency - start
                        result[index] = filtered[wetIndex]
                    }
                }
                try wetWriter.append(result)
                if (start / hop).isMultiple(of: max(1, hops / 100)) || outputEnd == frameCount {
                    onProgress?(.init(processedFrameCount: (outputEnd + hop - 1) / hop,
                                      totalFrameCount: hops,
                                      fractionComplete: 0.5 * Double(outputEnd) / Double(frameCount)))
                }
            }
            wetWriter.close()
            wetWriterIsOpen = false
            let wetPCM = try AudioEnhancementPCMFile(wetURL)
            guard wetPCM.frameCount == frameCount else {
                throw AudioEnhancementError.outputSampleCountMismatch(
                    expected: frameCount, actual: wetPCM.frameCount
                )
            }
            for url in channelURLs {
                guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                    throw AudioEnhancementError.outputWriteFailed
                }
                channelHandles.append(try FileHandle(forWritingTo: url))
            }
            var pending = Array(repeating: Data(), count: channelCount)
            var writtenFrames = Array(repeating: 0, count: channelCount)
            try WebRTCPhasePreservingPostprocessor.processFrames(
                sampleRate: sampleRate,
                channelCount: channelCount,
                frameCount: frameCount,
                wetMix: wet,
                speechGain: gain,
                run: run,
                readDryChannel: { range, channel in
                    let input = try self.read(range)
                    return (0..<range.count).map { input[$0 * self.channelCount + channel] }
                },
                readWetChannel: { range, channel in
                    let input = try wetPCM.read(range)
                    return (0..<range.count).map { input[$0 * wetPCM.channelCount + channel] }
                },
                writeChannel: { start, channel, samples in
                    guard writtenFrames[channel] == start else {
                        throw AudioEnhancementError.outputSampleCountMismatch(
                            expected: writtenFrames[channel], actual: start
                        )
                    }
                    samples.withUnsafeBytes { pending[channel].append(contentsOf: $0) }
                    writtenFrames[channel] += samples.count
                    if pending[channel].count >= 65_536 {
                        try channelHandles[channel].write(contentsOf: pending[channel])
                        pending[channel].removeAll(keepingCapacity: true)
                    }
                },
                onProgress: { progress in
                    onProgress?(.init(
                        processedFrameCount: Int((progress.fractionComplete * Double(hops)).rounded()),
                        totalFrameCount: hops,
                        fractionComplete: 0.5 + 0.5 * progress.fractionComplete
                    ))
                }
            )
            guard writtenFrames.allSatisfy({ $0 == frameCount }) else {
                throw AudioEnhancementError.outputWriteFailed
            }
            for channel in 0..<channelCount {
                try channelHandles[channel].write(contentsOf: pending[channel])
                try channelHandles[channel].close()
            }
            channelHandles = try channelURLs.map { try FileHandle(forReadingFrom: $0) }
            for start in stride(from: 0, to: frameCount, by: 4_096) {
                try run.check()
                try autoreleasepool {
                    let count = min(4_096, frameCount - start)
                    var interleaved = [Int16](repeating: 0, count: count * channelCount)
                    for channel in 0..<channelCount {
                        let data = try channelHandles[channel].read(upToCount: count * 2) ?? Data()
                        guard data.count == count * 2 else {
                            throw AudioEnhancementError.sourceReadFailed
                        }
                        data.withUnsafeBytes { raw in
                            let mono = raw.bindMemory(to: Int16.self)
                            for frame in 0..<count {
                                interleaved[frame * channelCount + channel] = mono[frame]
                            }
                        }
                    }
                    try writer.append(interleaved)
                }
            }
        } else if frameCount < hop * 2 {
            // The existing time-domain fallback is bounded to less than 20 ms.
            let result = try TaptionClearVoiceAudioEnhancementEngine().process(
                .init(sampleRate: sampleRate, channelCount: channelCount, interleavedSamples: read(0..<frameCount)),
                settings: .init(engine: .taptionClearVoice), controls: controls, run: run, onProgress: onProgress)
            try writer.append(result.samples)
        } else {
            let urls = (0..<channelCount).map { scratch.appendingPathComponent("channel-\($0).pcm") }
            var handles: [FileHandle] = []
            defer {
                handles.forEach { try? $0.close() }
                urls.forEach { try? FileManager.default.removeItem(at: $0) }
            }
            for url in urls {
                guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                    throw AudioEnhancementError.outputWriteFailed
                }
                handles.append(try FileHandle(forWritingTo: url))
            }
            var pending = Array(repeating: Data(), count: channelCount)
            let processed = try TaptionClearVoiceSpectralGate.processFrames(
                sampleRate: sampleRate, channelCount: channelCount, frameCount: frameCount,
                noiseStrength: Double(controls.noiseReductionLevel - 1) / 9,
                speechGain: 1 + 0.12 * Double(controls.speechEnhancementLevel - 1) / 9, run: run,
                readChannel: { range, channel in
                    let input = try self.read(range)
                    return (0..<range.count).map { input[$0 * self.channelCount + channel] }
                }, writeChannel: { _, channel, samples in
                    samples.withUnsafeBytes { pending[channel].append(contentsOf: $0) }
                    if pending[channel].count >= 65_536 {
                        try handles[channel].write(contentsOf: pending[channel])
                        pending[channel].removeAll(keepingCapacity: true)
                    }
                }, onProgress: onProgress)
            guard processed else { throw AudioEnhancementError.outputWriteFailed }
            for channel in 0..<channelCount {
                try handles[channel].write(contentsOf: pending[channel])
                try handles[channel].close()
            }
            handles = try urls.map { try FileHandle(forReadingFrom: $0) }
            for start in stride(from: 0, to: frameCount, by: 4_096) {
                try run.check()
                try autoreleasepool {
                    let count = min(4_096, frameCount - start)
                    var interleaved = [Int16](repeating: 0, count: count * channelCount)
                    for channel in 0..<channelCount {
                        let data = try handles[channel].read(upToCount: count * 2) ?? Data()
                        guard data.count == count * 2 else { throw AudioEnhancementError.sourceReadFailed }
                        data.withUnsafeBytes { raw in
                            let mono = raw.bindMemory(to: Int16.self)
                            for frame in 0..<count { interleaved[frame * channelCount + channel] = mono[frame] }
                        }
                    }
                    try writer.append(interleaved)
                }
            }
        }
        try run.check()
        writer.close()
        writerIsOpen = false
        return try AudioEnhancementPCMFile(destination)
    }

    static func phase(_ phase: String, run: AudioEnhancementRunToken, frames: Int = 0,
                      fields: [String: AutomationLogValue] = [:]) {
        var fields = fields
        fields["phase"] = .string(phase)
        fields["generation"] = .string(String(run.generation))
        fields["processed_frames"] = .int(frames)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        if status == KERN_SUCCESS {
            fields["rss_bytes"] = .int(Int(info.resident_size))
            fields["footprint_bytes"] = .int(Int(info.phys_footprint))
        }
        AutomationLogger.shared.log("audio_enhancement_stream_phase", fields: fields)
    }

    static func watchMemory(run: AudioEnhancementRunToken) -> DispatchSourceMemoryPressure {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: .critical,
                                                              queue: .global(qos: .utility))
        source.setEventHandler {
            phase("critical_memory_cancelled", run: run)
            run.cancel()
        }
        source.resume()
        return source
    }
}

nonisolated struct AudioEnhancementStreamingMetrics {
    private var count = 0
    private var squares = 0.0
    private var peak = 0.0
    private var clipped = 0

    mutating func append(_ samples: [Int16]) {
        for sample in samples {
            let normalized = Double(sample) / 32_768.0
            squares += normalized * normalized
            peak = max(peak, abs(normalized))
            if sample == .min || sample == .max { clipped += 1 }
        }
        count += samples.count
    }

    func value(sampleRate: Int, channels: Int) -> AudioEnhancementSignalMetrics {
        .init(sampleCount: count, durationSeconds: Double(count) / Double(sampleRate * channels),
              rms: count > 0 ? sqrt(squares / Double(count)) : 0, peak: peak, clippedSampleCount: clipped)
    }
}

nonisolated final class AudioEnhancementPCMFileWriter {
    let sampleRate: Int
    let channelCount: Int
    private let file: AVAudioFile
    private let buffer: AVAudioPCMBuffer

    init(_ url: URL, sampleRate: Int, channelCount: Int, alac: Bool = false) throws {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16,
            sampleRate: Double(sampleRate), channels: AVAudioChannelCount(channelCount), interleaved: true),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096) else {
            throw AudioEnhancementError.outputWriteFailed
        }
        self.buffer = buffer
        var settings = format.settings
        if alac { settings[AVFormatIDKey] = kAudioFormatAppleLossless }
        file = try AVAudioFile(forWriting: url, settings: settings,
                              commonFormat: .pcmFormatInt16, interleaved: true)
    }

    func append(_ samples: [Int16]) throws {
        guard samples.count.isMultiple(of: channelCount),
              let pointer = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
                .first?.mData?.assumingMemoryBound(to: Int16.self) else {
            throw AudioEnhancementError.outputWriteFailed
        }
        for offset in stride(from: 0, to: samples.count, by: 4_096 * channelCount) {
            let count = min(4_096 * channelCount, samples.count - offset)
            buffer.frameLength = AVAudioFrameCount(count / channelCount)
            for i in 0..<count { pointer[i] = samples[offset + i] }
            try file.write(from: buffer)
        }
    }

    func close() { file.close() }
}
