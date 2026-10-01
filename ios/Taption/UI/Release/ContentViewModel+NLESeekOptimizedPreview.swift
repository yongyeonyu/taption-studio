import AVFoundation
import Foundation

nonisolated struct NLESeekOptimizedPreviewGenerationRequest:
    @unchecked Sendable
{
    let sourceKey: String
    let asset: AVAsset
    let sourceFPS: Double
    let sourceTotalFrames: Int
    let plan: NLESeekOptimizedPreviewPlan
}

nonisolated struct NLESeekOptimizedPreviewResolution:
    @unchecked Sendable
{
    let cachedAssetsByClipID: [String: AVAsset]
    let generationRequests: [NLESeekOptimizedPreviewGenerationRequest]
    let eligibleSourceCount: Int
    let cachedSourceCount: Int
    let cacheMissReasonCounts: [String: Int]
}

nonisolated struct NLESeekOptimizedPreviewRuntimeState:
    Equatable, Sendable
{
    var generation = 0
    var eligibleSourceCount = 0
    var cachedSourceCount = 0
    var cachedClipCount = 0
    var generationRequestCount = 0
    var completedSourceCount = 0
    var failedSourceCount = 0
    var playbackUsesCache = false
    var generationStatus = "idle"

    static let empty = NLESeekOptimizedPreviewRuntimeState()
}

extension ContentViewModel {
    func resolveNLESeekOptimizedPreviews(
        clips: [AISSProjectMappedClip],
        runtimeAssets: [String: AVAsset],
        runtimeSourceURLs: [String: URL]
    ) -> NLESeekOptimizedPreviewResolution {
        var cachedAssetsByClipID: [String: AVAsset] = [:]
        var generationRequestByIdentity:
            [String: NLESeekOptimizedPreviewGenerationRequest] = [:]
        var eligibleSourceIdentities = Set<String>()
        var cachedSourceIdentities = Set<String>()
        var cacheMissReasonBySourceIdentity: [String: String] = [:]
        // Clips cut from one source share its cache identity: probe the file
        // key and the on-disk cache once per identity instead of per clip.
        var fileCacheKeyByInput: [String: String] = [:]
        var cachedAssetBySourceIdentity: [String: AVAsset] = [:]

        for clip in clips where clip.kind == .video {
            guard clip.sourceMediaFrameCount > 0,
                  let sourceSize = clip.sourceSize,
                  let plan = NLESeekOptimizedPreviewPolicy.plan(
                      sourceSize: sourceSize,
                      fps: clip.fps
                  ) else {
                continue
            }
            let sourceKey: String?
            if let sourceURL = clip.sourceURL, !sourceURL.isFileURL {
                // PHAsset identifiers are case-sensitive. Preserve the exact
                // URL spelling instead of using the runtime registry's
                // case-folded lookup key as a persistent cache identity.
                sourceKey = sourceURL.absoluteString
                    .precomposedStringWithCanonicalMapping
            } else {
                let baseKey = nleClipSourceKeyByID[clip.id]
                    ?? clip.sourceURL.map(Self.nleRuntimeSourceKey(for:))
                    ?? "source-instance:\(clip.sourceInstanceID)"
                let resolvedFileURL = runtimeSourceURLs[clip.id]
                    ?? (runtimeAssets[clip.id] as? AVURLAsset)?.url
                    ?? clip.sourceURL
                if let resolvedFileURL, resolvedFileURL.isFileURL {
                    let sourceDuration = FrameClockSync.time(
                        for: clip.sourceMediaFrameCount,
                        fps: clip.fps
                    )
                    let input = [
                        baseKey,
                        resolvedFileURL.absoluteString,
                        String(sourceDuration.bitPattern)
                    ].joined(separator: "\u{0}")
                    if let cached = fileCacheKeyByInput[input] {
                        sourceKey = cached
                    } else {
                        let key = NLESeekOptimizedPreviewSourceIdentity.fileCacheKey(
                            baseKey: baseKey,
                            sourceURL: resolvedFileURL,
                            sourceDuration: sourceDuration
                        )
                        fileCacheKeyByInput[input] = key
                        sourceKey = key
                    }
                } else {
                    sourceKey = nil
                }
            }
            guard let sourceKey else { continue }
            let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)
            let sourceIdentity = [
                sourceKey,
                "\(Int((sourceFPS * 1_000).rounded()))",
                "\(clip.sourceMediaFrameCount)",
                plan.label
            ].joined(separator: "|")
            eligibleSourceIdentities.insert(sourceIdentity)
            if let cachedAsset = cachedAssetBySourceIdentity[sourceIdentity] {
                cachedAssetsByClipID[clip.id] = cachedAsset
                continue
            }
            if cacheMissReasonBySourceIdentity[sourceIdentity] == nil {
                switch NLESeekOptimizedPreviewCache.lookupResult(
                    sourceKey: sourceKey,
                    sourceFPS: sourceFPS,
                    sourceTotalFrames: clip.sourceMediaFrameCount,
                    plan: plan
                ) {
                case .hit(let cachedURL):
                    let cachedAsset = AVURLAsset(url: cachedURL)
                    cachedAssetBySourceIdentity[sourceIdentity] = cachedAsset
                    cachedAssetsByClipID[clip.id] = cachedAsset
                    cachedSourceIdentities.insert(sourceIdentity)
                    continue
                case .miss(let reason):
                    cacheMissReasonBySourceIdentity[sourceIdentity] =
                        reason.rawValue
                }
            }
            guard generationRequestByIdentity[sourceIdentity] == nil else {
                continue
            }
            let sourceAsset: AVAsset?
            if let runtimeAsset = runtimeAssets[clip.id] {
                sourceAsset = runtimeAsset
            } else if let runtimeURL = runtimeSourceURLs[clip.id] {
                sourceAsset = CameraProxyVideoAsset.make(url: runtimeURL)
            } else if let sourceURL = clip.sourceURL, sourceURL.isFileURL {
                sourceAsset = CameraProxyVideoAsset.make(url: sourceURL)
            } else {
                sourceAsset = nil
            }
            guard let sourceAsset else { continue }
            generationRequestByIdentity[sourceIdentity] =
                NLESeekOptimizedPreviewGenerationRequest(
                    sourceKey: sourceKey,
                    asset: sourceAsset,
                    sourceFPS: sourceFPS,
                    sourceTotalFrames: clip.sourceMediaFrameCount,
                    plan: plan
                )
        }

        return NLESeekOptimizedPreviewResolution(
            cachedAssetsByClipID: cachedAssetsByClipID,
            generationRequests: generationRequestByIdentity.values.sorted {
                $0.sourceKey < $1.sourceKey
            },
            eligibleSourceCount: eligibleSourceIdentities.count,
            cachedSourceCount: cachedSourceIdentities.count,
            cacheMissReasonCounts: cacheMissReasonBySourceIdentity.values
                .reduce(into: [:]) { counts, reason in
                    counts[reason, default: 0] += 1
                }
        )
    }

    func scheduleNLESeekOptimizedPreviewGeneration(
        requests: [NLESeekOptimizedPreviewGenerationRequest],
        generation: Int
    ) {
        guard !requests.isEmpty else { return }
        nleSeekOptimizedPreviewGenerationTask?.cancel()
        logAutomation(
            "nle_seek_preview_generation_scheduled",
            fields: [
                "generation": .int(generation),
                "source_count": .int(requests.count),
                "status": .string("scheduled")
            ]
        )
        nleSeekOptimizedPreviewRuntimeState.generationStatus = "scheduled"
        nleSeekOptimizedPreviewRuntimeState.generationRequestCount =
            requests.count
        nleSeekOptimizedPreviewRuntimeState.completedSourceCount = 0
        nleSeekOptimizedPreviewRuntimeState.failedSourceCount = 0
        nleSeekOptimizedPreviewGenerationTask = Task(
            priority: .utility
        ) { [weak self] in
            // Do not let multi-minute hardware encodes compete with project
            // open, the owner's first gesture or an active edit. Requiring one
            // continuous idle window also keeps short gaps between benchmark
            // lanes from admitting background work.
            await BackgroundAnalysisInteractionGate.shared
                .waitUntilInteractionHasBeenIdle(
                    forNanoseconds: 10_000_000_000
                )
            guard !Task.isCancelled,
                  self?.nleMultisourceCompositionGeneration == generation else {
                return
            }
            self?.nleSeekOptimizedPreviewRuntimeState.generationStatus =
                "encoding"
            for (index, request) in requests.enumerated() {
                guard !Task.isCancelled,
                      self?.nleMultisourceCompositionGeneration
                        == generation else {
                    break
                }
                self?.logAutomation(
                    "nle_seek_preview_generation_started",
                    fields: [
                        "generation": .int(generation),
                        "source_index": .int(index),
                        "source_count": .int(requests.count),
                        "source_key": .string(request.sourceKey),
                        "target_resolution": .string(request.plan.label),
                        "source_total_frames": .int(
                            request.sourceTotalFrames
                        ),
                        "status": .string("started")
                    ]
                )
                do {
                    let artifact = try await NLESeekOptimizedPreviewService
                        .generateArtifactAndStore(
                            asset: request.asset,
                            sourceKey: request.sourceKey,
                            sourceFPS: request.sourceFPS,
                            sourceTotalFrames: request.sourceTotalFrames,
                            plan: request.plan
                        )
                    let currentGeneration = self?
                        .nleMultisourceCompositionGeneration
                    let terminalStatus =
                        NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                            taskIsCancelled: Task.isCancelled,
                            currentGeneration: currentGeneration,
                            expectedGeneration: generation
                        )
                    if let terminalStatus {
                        if terminalStatus == "cancelled",
                           currentGeneration == generation {
                            self?.nleSeekOptimizedPreviewRuntimeState
                                .generationStatus = "cancelled"
                        }
                        self?.logAutomation(
                            "nle_seek_preview_generation_completed",
                            fields: [
                                "generation": .int(generation),
                                "source_index": .int(index),
                                "source_count": .int(requests.count),
                                "source_key": .string(request.sourceKey),
                                "status": .string(terminalStatus),
                                "terminal_reason": .string(terminalStatus)
                            ]
                        )
                        break
                    }
                    self?.nleSeekOptimizedPreviewRuntimeState
                        .completedSourceCount += 1
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: [
                            "generation": .int(generation),
                            "source_index": .int(index),
                            "source_count": .int(requests.count),
                            "source_key": .string(request.sourceKey),
                            "target_resolution": .string(
                                request.plan.label
                            ),
                            "video_sample_count": .int(
                                artifact.videoSampleCount
                            ),
                            "audio_sample_count": .int(
                                artifact.audioSampleCount
                            ),
                            "encode_elapsed_ms": .int(
                                artifact.elapsedMilliseconds
                            ),
                            "output_file_size_bytes": .int(
                                artifact.byteCount
                            ),
                            "status": .string("ok")
                        ]
                    )
                } catch let error as NLESeekOptimizedPreviewError
                    where error.context.failureKind == .cancellation {
                    let terminalStatus =
                        NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                            taskIsCancelled: Task.isCancelled,
                            currentGeneration: self?
                                .nleMultisourceCompositionGeneration,
                            expectedGeneration: generation
                        )
                    if let terminalStatus {
                        if terminalStatus == "cancelled",
                           self?.nleMultisourceCompositionGeneration
                                == generation {
                            self?.nleSeekOptimizedPreviewRuntimeState
                                .generationStatus = "cancelled"
                        }
                        self?.logAutomation(
                            "nle_seek_preview_generation_completed",
                            fields: [
                                "generation": .int(generation),
                                "source_index": .int(index),
                                "source_count": .int(requests.count),
                                "source_key": .string(request.sourceKey),
                                "status": .string(terminalStatus),
                                "terminal_reason": .string(terminalStatus)
                            ]
                        )
                        break
                    }
                    self?.nleSeekOptimizedPreviewRuntimeState
                        .generationStatus = "cancelled"
                    var fields = Self.nleSeekPreviewErrorFields(error)
                    fields["generation"] = .int(generation)
                    fields["source_key"] = .string(request.sourceKey)
                    fields["status"] = .string("cancelled")
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: fields
                    )
                    break
                } catch is CancellationError {
                    let terminalStatus =
                        NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                            taskIsCancelled: Task.isCancelled,
                            currentGeneration: self?
                                .nleMultisourceCompositionGeneration,
                            expectedGeneration: generation
                        )
                    if let terminalStatus {
                        if terminalStatus == "cancelled",
                           self?.nleMultisourceCompositionGeneration
                                == generation {
                            self?.nleSeekOptimizedPreviewRuntimeState
                                .generationStatus = "cancelled"
                        }
                        self?.logAutomation(
                            "nle_seek_preview_generation_completed",
                            fields: [
                                "generation": .int(generation),
                                "source_index": .int(index),
                                "source_count": .int(requests.count),
                                "source_key": .string(request.sourceKey),
                                "status": .string(terminalStatus),
                                "terminal_reason": .string(terminalStatus)
                            ]
                        )
                        break
                    }
                    self?.nleSeekOptimizedPreviewRuntimeState
                        .generationStatus = "cancelled"
                    var fields: [String: AutomationLogValue] = [
                        "generation": .int(generation),
                        "source_key": .string(request.sourceKey),
                        "failure_kind": .string(
                            NLESeekOptimizedPreviewFailureKind
                                .cancellation.rawValue
                        ),
                        "cache_maximum_byte_count": .int(
                            Int(NLESeekOptimizedPreviewCache.maximumByteCount)
                        ),
                        "generated_temp_byte_count": .int(-1),
                        "reader_status": .string(""),
                        "writer_status": .string(""),
                        "ns_error_domain": .string(""),
                        "ns_error_code": .int(-1),
                        "status": .string("cancelled")
                    ]
                    fields["ns_error_chain"] = .string("")
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: fields
                    )
                    break
                } catch {
                    let terminalStatus =
                        NLESeekOptimizedPreviewGenerationGate.terminalStatus(
                            taskIsCancelled: Task.isCancelled,
                            currentGeneration: self?
                                .nleMultisourceCompositionGeneration,
                            expectedGeneration: generation
                        )
                    if let terminalStatus {
                        self?.logAutomation(
                            "nle_seek_preview_generation_completed",
                            fields: [
                                "generation": .int(generation),
                                "source_index": .int(index),
                                "source_count": .int(requests.count),
                                "source_key": .string(request.sourceKey),
                                "status": .string(terminalStatus),
                                "terminal_reason": .string(terminalStatus)
                            ]
                        )
                        break
                    }
                    self?.nleSeekOptimizedPreviewRuntimeState
                        .failedSourceCount += 1
                    var fields = Self.nleSeekPreviewErrorFields(error)
                    fields["generation"] = .int(generation)
                    fields["source_key"] = .string(request.sourceKey)
                    fields["status"] = .string("error")
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: fields
                    )
                }
            }
            if self?.nleMultisourceCompositionGeneration == generation {
                if self?.nleSeekOptimizedPreviewRuntimeState
                    .generationStatus != "cancelled" {
                    self?.nleSeekOptimizedPreviewRuntimeState
                        .generationStatus =
                            self?.nleSeekOptimizedPreviewRuntimeState
                                .failedSourceCount == 0
                            ? "completed"
                            : "completed_with_error"
                }
                self?.nleSeekOptimizedPreviewGenerationTask = nil
            }
        }
    }

    private static func nleSeekPreviewErrorFields(
        _ error: Swift.Error
    ) -> [String: AutomationLogValue] {
        guard let typedError = error as? NLESeekOptimizedPreviewError else {
            return [
                "failure_kind": .string(
                    NLESeekOptimizedPreviewFailureKind.filesystem.rawValue
                ),
                "reason": .string(error.localizedDescription),
                "generated_temp_byte_count": .int(-1),
                "cache_maximum_byte_count": .int(
                    Int(NLESeekOptimizedPreviewCache.maximumByteCount)
                ),
                "reader_status": .string(""),
                "writer_status": .string(""),
                "ns_error_domain": .string(""),
                "ns_error_code": .int(-1),
                "ns_error_chain": .string("")
            ]
        }
        let context = typedError.context
        let firstNSError = context.nsErrorChain.first
        let chain = context.nsErrorChain.map {
            "\($0.domain):\($0.code)"
        }.joined(separator: " > ")
        return [
            "failure_kind": .string(context.failureKind.rawValue),
            "reason": .string(context.message),
            "generated_temp_byte_count": .int(
                Int(context.generatedTemporaryByteCount ?? -1)
            ),
            "cache_maximum_byte_count": .int(
                Int(
                    context.cacheMaximumByteCount
                        ?? NLESeekOptimizedPreviewCache.maximumByteCount
                )
            ),
            "reader_status": .string(context.readerStatus ?? ""),
            "writer_status": .string(context.writerStatus ?? ""),
            "ns_error_domain": .string(firstNSError?.domain ?? ""),
            "ns_error_code": .int(firstNSError?.code ?? -1),
            "ns_error_chain": .string(chain)
        ]
    }
}
