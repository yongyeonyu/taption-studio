import Foundation

extension ContentViewModel {
        func loadVideosAsNLEMulticlip(from urls: [URL]) {
            let videoURLs = urls.filter(PairedFileResolver.isVideoFile)
            guard videoURLs.count > 1 else {
                videoURLs.first.map(loadVideo(from:))
                return
            }

            cancelBackgroundCutBoundaryDetection(
                reason: "media_batch_open_started",
                restoresProgressivePlayback: true
            )
            mediaOpenPreparationTask?.cancel()
            statusMessage = AppUIStrings.loadedVideoMessage(videoURLs.count)
            let loadTask = Task { [weak self] in
                var drafts: [NLEBatchMediaOpenDraft] = []
                drafts.reserveCapacity(videoURLs.count)
                for url in videoURLs {
                    guard !Task.isCancelled else { return }
                    let asset = Self.previewAsset(for: url)
                    let metadata = await VideoFileMetadata.load(from: asset)
                    drafts.append(
                        NLEBatchMediaOpenDraft(
                            source: .file(url),
                            displayName: url.lastPathComponent,
                            metadata: metadata,
                            runtimeAsset: asset
                        )
                    )
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled else { return }
                    self.beginSpeechAnalysisProjectTransition(
                        reason: "media_batch_open"
                    )
                    _ = self.beginMediaLoadSession()
                    let didReplaceTimeline = self.replaceNLETimelineWithBatchMedia(
                        drafts,
                        reason: "file_picker_batch"
                    )
                    if didReplaceTimeline {
                        // Owner directive (2026-07): batch attach loads waveform only;
                        // no automatic VAD / cut-boundary analysis.
                        self.logMediaAttachAutoAnalysisSkipped(
                            entryPoint: "file_picker_batch",
                            waveformStarted: true
                        )
                    }
                    self.mediaOpenPreparationTask = nil
                }
            }
            mediaOpenPreparationTask = loadTask
        }

        func loadPhotoLibraryVideosAsNLEMulticlip(_ videos: [PhotoLibraryVideoPlaybackAsset]) {
            guard videos.count > 1 else {
                videos.first.map(loadPhotoLibraryVideo(_:))
                return
            }

            cancelBackgroundCutBoundaryDetection(
                reason: "media_batch_open_started",
                restoresProgressivePlayback: true
            )
            mediaOpenPreparationTask?.cancel()
            statusMessage = AppUIStrings.loadedVideoMessage(videos.count)
            let loadTask = Task { [weak self] in
                var drafts: [NLEBatchMediaOpenDraft] = []
                drafts.reserveCapacity(videos.count)
                for video in videos {
                    guard !Task.isCancelled else { return }
                    let metadata = await VideoFileMetadata.load(from: video.asset)
                    drafts.append(
                        NLEBatchMediaOpenDraft(
                            source: .photoLibrary(video.localIdentifier),
                            displayName: video.displayName,
                            metadata: metadata,
                            runtimeAsset: video.asset
                        )
                    )
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled else { return }
                    self.beginSpeechAnalysisProjectTransition(
                        reason: "media_batch_open"
                    )
                    _ = self.beginMediaLoadSession()
                    let didReplaceTimeline = self.replaceNLETimelineWithBatchMedia(
                        drafts,
                        reason: "photo_library_batch"
                    )
                    if didReplaceTimeline {
                        // Owner directive (2026-07): batch attach loads waveform only;
                        // no automatic VAD / cut-boundary analysis.
                        self.logMediaAttachAutoAnalysisSkipped(
                            entryPoint: "photo_library_batch",
                            waveformStarted: true
                        )
                    }
                    self.mediaOpenPreparationTask = nil
                }
            }
            mediaOpenPreparationTask = loadTask
        }
}
