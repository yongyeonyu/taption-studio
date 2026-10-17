import Foundation

/// WebVTT subtitle import (CMP-004). It reuses the SRT import limits and
/// decoder, validates every cue before the first mutation, and installs the
/// result through the same `replaceImportedSubtitles` transaction as SRT, so
/// frame quantisation, Undo reset and autosave flushing are identical.
extension ContentViewModel {
    @discardableResult
    func loadWebVTT(from url: URL) -> Bool {
        let document: WebVTTParser.Document
        do {
            let data = try textFileData(
                from: url,
                maximumByteCount: SRTDocumentPreview.maximumByteCount
            )
            guard let content = SRTTextDecoder.decode(data) else {
                throw SRTDocumentPreview.LoadError.unsupportedEncoding
            }
            do {
                document = try WebVTTParser.parse(content)
            } catch {
                throw SRTDocumentPreview.LoadError.invalidSubtitles
            }
            guard document.segments.allSatisfy({
                SRTDocumentPreview.isValidCue(start: $0.start, end: $0.end)
            }), !document.segments.isEmpty else {
                throw SRTDocumentPreview.LoadError.invalidSubtitles
            }
        } catch {
            statusMessage = WebVTTImportMessages.failure(for: error)
            logAutomation(
                "webvtt_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return false
        }

        // Past this point nothing can reject the file; mutate like loadSrt.
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        // A VTT is not an SRT save target: later saves must not write SRT
        // text into the opened .vtt file.
        clearSelectedSrtURL()
        subtitleStyleSettings = subtitleStyleSettings.normalized
        let missingSpeakerAvatarPackCount = restoreProjectSpeakerAvatarPacks(projectURL: nil)
        replaceImportedSubtitles(
            document.segments,
            quantizationContext: "webvtt_load"
        )
        analyzeCurrentSpeakerAvatarPerformancesIfNeeded()
        createPreloadedVoiceInputPlaceholderIfNeeded()
        if missingSpeakerAvatarPackCount > 0 {
            statusMessage = AppUIStrings.speakerAvatarPackMissingWarning(missingSpeakerAvatarPackCount)
        } else if document.unassignedSpeakerNameCount > 0 {
            statusMessage = WebVTTImportMessages.loadedWithUnassignedSpeakers(
                url.lastPathComponent,
                subtitleCount: subtitles.count,
                unassignedSpeakerCount: document.unassignedSpeakerNameCount
            )
        } else {
            statusMessage = WebVTTImportMessages.loaded(
                url.lastPathComponent,
                subtitleCount: subtitles.count
            )
        }
        logAutomation(
            "webvtt_loaded",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "segment_count": .int(subtitles.count),
                "unassigned_speaker_count": .int(document.unassignedSpeakerNameCount),
                "first_start": .double(subtitles.first?.start ?? 0),
                "last_end": .double(subtitles.last?.end ?? 0),
                "status": .string("ok")
            ]
        )
        return true
    }

    /// Opens picked files, importing `.vtt` subtitles first (as an SRT is
    /// loaded before its video in a pair) and routing everything else through
    /// the existing batch import. Several `.vtt` files: the first one opens.
    func handleImportedFilesRoutingWebVTT(_ urls: [URL]) {
        let webVTTURLs = urls.filter(SRTDocumentPreview.isWebVTT)
        guard let webVTTURL = webVTTURLs.first else {
            handleImportedFiles(urls)
            return
        }
        let remaining = urls.filter { !SRTDocumentPreview.isWebVTT($0) }
        let didLoad = loadWebVTT(from: webVTTURL)
        if !remaining.isEmpty {
            handleImportedFiles(remaining)
        }
        if webVTTURLs.count > 1, didLoad, remaining.isEmpty {
            statusMessage = WebVTTImportMessages.extraFilesIgnored(
                webVTTURL.lastPathComponent,
                ignoredCount: webVTTURLs.count - 1
            )
        }
    }
}

/// Status copy for WebVTT import. English sources; the catalog entries live in
/// `Language/screens/cmp_a.json` (templates use `{valueN}` placeholders).
enum WebVTTImportMessages {
    static func loaded(_ filename: String, subtitleCount: Int) -> String {
        "WebVTT loaded: \(filename) (\(subtitleCount) items)"
    }

    static func loadedWithUnassignedSpeakers(
        _ filename: String,
        subtitleCount: Int,
        unassignedSpeakerCount: Int
    ) -> String {
        "WebVTT loaded: \(filename) (\(subtitleCount) items). \(unassignedSpeakerCount) speaker names beyond the four speaker slots were imported without a speaker."
    }

    static func extraFilesIgnored(_ filename: String, ignoredCount: Int) -> String {
        "WebVTT loaded: \(filename). \(ignoredCount) other WebVTT files were ignored."
    }

    static func failure(for error: Error) -> String {
        guard let loadError = error as? SRTDocumentPreview.LoadError else {
            return "WebVTT import failed: \(error.localizedDescription)"
        }
        switch loadError {
        case .tooLarge:
            return "WebVTT import failed: The file is larger than 16 MB."
        case .unsupportedEncoding:
            return "WebVTT import failed: The text encoding is not supported."
        case .invalidSubtitles:
            return "WebVTT import failed: The file is not a valid WebVTT subtitle file."
        case .unavailable:
            return "WebVTT import failed: The file could not be read."
        }
    }
}
