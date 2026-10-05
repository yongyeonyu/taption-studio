import AVFoundation
import Foundation

/// Admission only needs a preview. The processing adapter resolves exact
/// source timing before analysis/export, so one stalled removable-file read
/// must not hold every queue card behind an unbounded property load.
nonisolated enum BatchCaptionQueueImportMetadata {
    static func load(
        from asset: AVAsset,
        timeoutNanoseconds: UInt64 = 5_000_000_000,
        read: @escaping @Sendable (AVAsset) async -> VideoFileCoreMetadataLoadResult? = {
            await VideoFileMetadata.loadCore(from: $0)
        }
    ) async -> VideoFileCoreMetadataLoadResult? {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let filename = (asset as? AVURLAsset)?.url.lastPathComponent ?? ""
        AutomationLogger.shared.log("caption_queue_import_metadata_started", fields: [
            "filename": .string(filename)
        ])
        let result = await withTaskGroup(of: VideoFileCoreMetadataLoadResult?.self) { group in
            group.addTask {
                await withTaskCancellationHandler(operation: {
                    let result = await read(asset)
                    return Task.isCancelled ? nil : result
                }, onCancel: { asset.cancelLoading() })
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                return nil
            }
            let result = await group.next() ?? nil
            group.cancelAll()
            return result
        }
        AutomationLogger.shared.log("caption_queue_import_metadata_finished", fields: [
            "filename": .string(filename),
            "resolved": .bool(result != nil),
            "has_video_track": .bool(result?.hasVideoTrack == true),
            "elapsed_ms": .int(Int((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)),
            "cancelled": .bool(Task.isCancelled)
        ])
        return result
    }
}
