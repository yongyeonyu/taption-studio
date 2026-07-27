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

        for clip in clips where clip.kind == .video {
            guard clip.sourceMediaFrameCount > 0,
                  let sourceSize = clip.sourceSize,
                  let plan = NLESeekOptimizedPreviewPolicy.plan(
                      sourceSize: sourceSize,
                      fps: clip.fps
                  ) else {
                continue
            }
            let sourceKey: String
            if let sourceURL = clip.sourceURL, !sourceURL.isFileURL {
                // PHAsset identifiers are case-sensitive. Preserve the exact
                // URL spelling instead of using the runtime registry's
                // case-folded lookup key as a persistent cache identity.
                sourceKey = sourceURL.absoluteString
                    .precomposedStringWithCanonicalMapping
            } else if let registeredKey = nleClipSourceKeyByID[clip.id] {
                sourceKey = registeredKey
            } else if let sourceURL = clip.sourceURL {
                sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
            } else {
                sourceKey = "source-instance:\(clip.sourceInstanceID)"
            }
            let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)
            let sourceIdentity = [
                sourceKey,
                "\(Int((sourceFPS * 1_000).rounded()))",
                "\(clip.sourceMediaFrameCount)",
                plan.label
            ].joined(separator: "|")
            eligibleSourceIdentities.insert(sourceIdentity)

            if let cachedURL = NLESeekOptimizedPreviewCache.lookup(
                sourceKey: sourceKey,
                sourceFPS: sourceFPS,
                sourceTotalFrames: clip.sourceMediaFrameCount,
                plan: plan
            ) {
                cachedAssetsByClipID[clip.id] = AVURLAsset(url: cachedURL)
                continue
            }
            guard generationRequestByIdentity[sourceIdentity] == nil else {
                continue
            }
            let sourceAsset: AVAsset?
            if let runtimeAsset = runtimeAssets[clip.id] {
                sourceAsset = runtimeAsset
            } else if let runtimeURL = runtimeSourceURLs[clip.id] {
                sourceAsset = AVURLAsset(url: runtimeURL)
            } else if let sourceURL = clip.sourceURL, sourceURL.isFileURL {
                sourceAsset = AVURLAsset(url: sourceURL)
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
            eligibleSourceCount: eligibleSourceIdentities.count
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
                    let outputURL = try await NLESeekOptimizedPreviewService
                        .generateAndStore(
                            asset: request.asset,
                            sourceKey: request.sourceKey,
                            sourceFPS: request.sourceFPS,
                            sourceTotalFrames: request.sourceTotalFrames,
                            plan: request.plan
                        )
                    let byteCount = (
                        (try? FileManager.default.attributesOfItem(
                            atPath: outputURL.path
                        )[.size]) as? NSNumber
                    )?.intValue ?? 0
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
                            "output_file_size_bytes": .int(byteCount),
                            "status": .string("ok")
                        ]
                    )
                } catch is CancellationError {
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: [
                            "generation": .int(generation),
                            "source_key": .string(request.sourceKey),
                            "status": .string("cancelled")
                        ]
                    )
                    break
                } catch {
                    self?.logAutomation(
                        "nle_seek_preview_generation_completed",
                        fields: [
                            "generation": .int(generation),
                            "source_key": .string(request.sourceKey),
                            "reason": .string(error.localizedDescription),
                            "status": .string("error")
                        ]
                    )
                }
            }
            if self?.nleMultisourceCompositionGeneration == generation {
                self?.nleSeekOptimizedPreviewGenerationTask = nil
            }
        }
    }
}
