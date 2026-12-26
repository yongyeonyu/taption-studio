import Foundation

nonisolated struct EffectiveSubtitlePresentationSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let translationTrackID: UUID?
    let outputStyle: SubtitleTranslationOutputStyle?
    let subtitles: [SubtitleSegment]
    let translatedCueCount: Int

    var hasTranslation: Bool {
        translationTrackID != nil && translatedCueCount > 0
    }
}

extension ContentViewModel {
    var effectiveSubtitleTranslationSourceLanguage: SubtitleSourceLanguageProvenance {
        let recognition = whisperRecognitionLanguageResolution()
        let known: SubtitleSourceLanguageProvenance?
        if recognition.isPinned {
            known = SubtitleSourceLanguageProvenance(
                languageTag: recognition.localeIdentifier,
                origin: .recognitionMetadata
            )
        } else {
            known = subtitleTranslationState.sourceLanguage
        }
        return SubtitleSourceLanguageResolver.resolve(
            known: known,
            subtitles: subtitles,
            appLanguageTag: Locale.preferredLanguages.first
                ?? Locale.current.identifier
        )
    }

    func subtitleTranslationRunRequestOrError() -> Result<SubtitleTranslationRunRequest, AutoCaptionTranslationError> {
        let state = subtitleTranslationState
        guard state.isEnabled,
              state.providerID.isShippingEnabled else {
            return .failure(.providerUnavailable)
        }
        let request = SubtitleTranslationRunRequest(
            sourceSegments: subtitles,
            sourceRevision: subtitleSourceRevision,
            sourceLanguage: effectiveSubtitleTranslationSourceLanguage,
            targetLanguageTags: state.targetLanguageTags,
            outputStyle: state.outputStyle,
            providerID: state.providerID
        )
        if let error = request.validationError() {
            return .failure(error)
        }
        return .success(request)
    }

    func subtitleTranslationRunRequest() -> SubtitleTranslationRunRequest? {
        try? subtitleTranslationRunRequestOrError().get()
    }

    func setSubtitleTranslationEnabled(_ enabled: Bool) {
        var state = subtitleTranslationState
        state.isEnabled = enabled
        if !enabled {
            state.activeTrackID = nil
        }
        publishSubtitleTranslationState(state)
    }

    func setSubtitleTranslationOutputStyle(_ style: SubtitleTranslationOutputStyle) {
        var state = subtitleTranslationState
        state.setOutputStyle(style)
        publishSubtitleTranslationState(state)
    }

    func setSubtitleTranslationProvider(_ provider: SubtitleTranslationProviderID) {
        guard provider.isShippingEnabled else { return }
        var state = subtitleTranslationState
        guard state.providerID != provider else { return }
        state.providerID = provider
        state.activeTrackID = nil
        publishSubtitleTranslationState(state)
    }

    @discardableResult
    func addSubtitleTranslationTarget(_ languageTag: String) -> Bool {
        var state = subtitleTranslationState
        let inserted = state.addTargetLanguage(languageTag)
        if inserted {
            state.sourceLanguage = effectiveSubtitleTranslationSourceLanguage
            publishSubtitleTranslationState(state)
        }
        return inserted
    }

    func removeSubtitleTranslationTarget(_ languageTag: String) {
        var state = subtitleTranslationState
        state.removeTargetLanguage(languageTag)
        state.tracks.removeAll {
            $0.targetLanguageTag.caseInsensitiveCompare(languageTag)
                == .orderedSame
        }
        publishSubtitleTranslationState(state)
    }

    @discardableResult
    func selectSubtitleTranslationTrack(_ trackID: UUID?) -> Bool {
        var state = subtitleTranslationState
        guard let trackID else {
            state.activeTrackID = nil
            publishSubtitleTranslationState(state)
            return true
        }
        guard let track = state.tracks.first(where: { $0.id == trackID }),
              track.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
              ) else { return false }
        state.activeTrackID = trackID
        publishSubtitleTranslationState(state)
        return true
    }

    @discardableResult
    func installSubtitleTranslationRunResult(
        _ result: SubtitleTranslationRunResult
    ) -> Bool {
        var state = subtitleTranslationState
        var installedCount = 0
        for track in result.tracks where track.sourceRevision == result.sourceRevision {
            guard let rebased = track.rebasedAfterConcurrentSourceEdits(
                to: subtitles,
                sourceRevision: subtitleSourceRevision
            ), rebased.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
            ) else { continue }
            if state.install(rebased) {
                installedCount += 1
            }
        }
        guard installedCount > 0 else { return false }
        state.sourceLanguage = result.tracks.first?.sourceLanguage
            ?? state.sourceLanguage
        publishSubtitleTranslationState(state)
        var persistedToProject = false
        if let projectURL = loadedAISSProjectURL {
            persistedToProject = SubtitleTranslationTrackStore.save(
                state,
                projectURL: projectURL
            )
            if persistedToProject {
                savedSubtitleTranslationState = state
                hasUnsavedSubtitleTranslationChanges = false
                EditorStatusEventCenter.post(
                    AppUIStrings.autoTranslationTracksAutosavedMessage
                )
            }
        }
        logAutomation(
            "subtitle_translation_tracks_autosaved",
            fields: [
                "persisted_to_project": .bool(persistedToProject),
                "track_count": .int(state.tracks.filter { !$0.isStale }.count),
                "target_languages": .string(
                    state.tracks
                        .filter { !$0.isStale }
                        .map(\.targetLanguageTag)
                        .joined(separator: ",")
                ),
                "status": .string(persistedToProject ? "saved_project" : "autosave_backup")
            ]
        )
        return true
    }

    /// Replaces one track with its reviewed copy (`FEAT-028` Phase 3). Only an
    /// existing, current track with the same ID and source is accepted, so the
    /// source subtitles never change; the state is saved like any other edit
    /// and the changed translated texts are one Undo step.
    @discardableResult
    func replaceReviewedSubtitleTranslationTrack(
        _ track: SubtitleTranslationTrack
    ) -> Bool {
        var state = subtitleTranslationState
        guard let index = state.tracks.firstIndex(where: { $0.id == track.id }),
              !state.tracks[index].isStale,
              state.tracks[index].cues.map(\.sourceSegment)
                == track.cues.map(\.sourceSegment),
              track.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
              ) else { return false }
        let edit = SubtitleTranslationTextEdit(
            trackID: track.id,
            changes: zip(state.tracks[index].cues, track.cues).compactMap { old, new in
                old.translatedText == new.translatedText ? nil : .init(
                    cueID: old.id, before: old.translatedText, after: new.translatedText
                )
            }
        )
        state.tracks[index] = track
        publishSubtitleTranslationState(state)
        registerSubtitleTranslationTextEdit(edit)
        return true
    }

    /// Undo/Redo of a review apply: installs the recorded translated texts in
    /// the same track. All or nothing; a track that was removed or regenerated,
    /// or whose text no longer matches the entry, is left as it is. Revision,
    /// stale state, source segments and the source subtitles are not touched.
    func restoreSubtitleTranslationTexts(_ edit: SubtitleTranslationTextEdit) {
        var state = subtitleTranslationState
        guard let index = state.tracks.firstIndex(where: { $0.id == edit.trackID }) else { return }
        let track = state.tracks[index]
        var replacements: [UUID: SubtitleTranslationTextEdit.Change] = [:]
        for change in edit.changes { replacements[change.cueID] = change }
        var matched = 0
        let cues = track.cues.map { cue -> SubtitleTranslationCue in
            guard let change = replacements[cue.id],
                  cue.translatedText == change.before else { return cue }
            matched += 1
            return SubtitleTranslationCue(
                sourceSegment: cue.sourceSegment,
                translatedText: change.after,
                requestSucceeded: cue.requestSucceeded,
                failureDetail: cue.failureDetail
            )
        }
        guard matched == replacements.count, matched == edit.changes.count else { return }
        state.tracks[index] = SubtitleTranslationTrack(
            id: track.id,
            sourceTrackID: track.sourceTrackID,
            sourceRevision: track.sourceRevision,
            sourceLanguage: track.sourceLanguage,
            targetLanguageTag: track.targetLanguageTag,
            providerID: track.providerID,
            outputStyle: track.outputStyle,
            createdAt: track.createdAt,
            isStale: track.isStale,
            cues: cues
        )
        publishSubtitleTranslationState(state)
    }

    func activeSubtitleTranslationSegments() -> [SubtitleSegment]? {
        guard subtitleTranslationState.isEnabled,
              let track = subtitleTranslationState.activeTrack,
              track.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
              ) else { return nil }
        return track.presentationSegments()
    }

    /// Resolves the active track once for a presentation boundary. The source
    /// document remains canonical; only the copied rows passed to a visual or
    /// export consumer receive translated text.
    func effectiveSubtitlePresentationSnapshot(
        for source: [SubtitleSegment]
    ) -> EffectiveSubtitlePresentationSnapshot {
        guard let track = validatedActiveSubtitleTranslationTrack() else {
            return EffectiveSubtitlePresentationSnapshot(
                sourceRevision: subtitleSourceRevision,
                translationTrackID: nil,
                outputStyle: nil,
                subtitles: source,
                translatedCueCount: 0
            )
        }
        var translatedByID: [UUID: String] = [:]
        translatedByID.reserveCapacity(track.cues.count)
        for cue in track.cues {
            guard translatedByID[cue.id] == nil else {
                return EffectiveSubtitlePresentationSnapshot(
                    sourceRevision: subtitleSourceRevision,
                    translationTrackID: nil,
                    outputStyle: nil,
                    subtitles: source,
                    translatedCueCount: 0
                )
            }
            translatedByID[cue.id] = cue.translatedText
        }
        var translatedCueCount = 0
        let presented = source.map { segment in
            guard !segment.isGap,
                  let translatedText = translatedByID[segment.id] else {
                return segment
            }
            translatedCueCount += 1
            return segment.updatingText(
                SubtitleTranslationTrack.presentationText(
                    translatedText: translatedText,
                    sourceText: segment.text,
                    style: track.outputStyle
                )
            )
        }
        return EffectiveSubtitlePresentationSnapshot(
            sourceRevision: subtitleSourceRevision,
            translationTrackID: track.id,
            outputStyle: track.outputStyle,
            subtitles: presented,
            translatedCueCount: translatedCueCount
        )
    }

    func effectiveSubtitlePresentationSubtitles(
        for source: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        effectiveSubtitlePresentationSnapshot(for: source).subtitles
    }

    /// Fast single-row lookup used by playback boundary and scrub
    /// transactions. It avoids rebuilding a document-wide presentation array
    /// on every input sample while still rejecting a cue whose canonical
    /// identity or source text no longer matches the active track.
    func effectiveSubtitlePresentationSegment(
        _ source: SubtitleSegment
    ) -> SubtitleSegment {
        guard !source.isGap,
              let track = activeSubtitleTranslationPresentationTrack(),
              let cue = track.cues.first(where: { $0.id == source.id }),
              cue.sourceSegment.id == source.id,
              cue.sourceSegment.index == source.index,
              cue.sourceSegment.start == source.start,
              cue.sourceSegment.end == source.end,
              cue.sourceSegment.text == source.text,
              cue.sourceSegment.speaker == source.speaker,
              cue.sourceSegment.speakerLineAssignments
                == source.speakerLineAssignments,
              cue.sourceSegment.speakerAvatarLinePerformances
                == source.speakerAvatarLinePerformances,
              cue.sourceSegment.isGap == source.isGap,
              cue.sourceSegment.source == source.source else {
            return source
        }
        return source.updatingText(
            SubtitleTranslationTrack.presentationText(
                translatedText: cue.translatedText,
                sourceText: source.text,
                style: track.outputStyle
            )
        )
    }

    func activeSubtitleTranslationPresentationTrack()
        -> SubtitleTranslationTrack? {
        guard subtitleTranslationState.isEnabled,
              let track = subtitleTranslationState.activeTrack,
              track.sourceRevision == subtitleSourceRevision,
              !track.isStale,
              track.isComplete else {
            return nil
        }
        return track
    }

    private func validatedActiveSubtitleTranslationTrack()
        -> SubtitleTranslationTrack? {
        guard let track = activeSubtitleTranslationPresentationTrack(),
              track.validates(
                  sourceSegments: subtitles,
                  sourceRevision: subtitleSourceRevision
              ) else {
            return nil
        }
        return track
    }

    var subtitleTranslationPresentationRevision: Int? {
        guard subtitleTranslationState.isEnabled,
              let track = subtitleTranslationState.activeTrack,
              track.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
              ) else { return nil }
        // The translated text is part of the token: a review apply and its
        // Undo/Redo change only that text, with the same track ID and source
        // revision, and retained preview/timeline rows are keyed by this value.
        var revision = track.id.uuidString.utf8.reduce(
            subtitleSourceRevision &* 1_000_003
        ) { partial, byte in
            partial &* 31 &+ Int(byte)
        }
        for cue in track.cues {
            revision = cue.translatedText.utf8.reduce(revision &* 1_000_003) {
                $0 &* 31 &+ Int($1)
            }
        }
        return revision
    }

    func invalidateSubtitleTranslationTracksIfNeeded() {
        var state = subtitleTranslationState
        let previous = state
        state.markTracksStale(exceptSourceRevision: subtitleSourceRevision)
        if state != previous {
            publishSubtitleTranslationState(state)
        }
    }

    func restoreSubtitleTranslationTracksIfAvailable(projectURL: URL) {
        guard var restored = SubtitleTranslationTrackStore.restore(
            projectURL: projectURL
        ) else {
            installRestoredSubtitleTranslationState(.initial)
            return
        }
        restored.tracks = restored.tracks.compactMap { track in
            guard track.matchesSourceSegmentsIgnoringRevision(subtitles) else {
                return nil
            }
            return track.rebased(toSourceRevision: subtitleSourceRevision)
        }
        if let activeTrackID = restored.activeTrackID,
           !restored.tracks.contains(where: { $0.id == activeTrackID }) {
            restored.activeTrackID = nil
        }
        installRestoredSubtitleTranslationState(restored)
    }

    func clearSubtitleTranslationTracks() {
        installRestoredSubtitleTranslationState(AutoCaptionSettingsStore.loadTranslationDefaults(defaults: autoCaptionPreferenceDefaults))
    }

    func publishSubtitleTranslationState(
        _ state: SubtitleTranslationProjectState
    ) {
        guard state != subtitleTranslationState else { return }
        subtitleTranslationState = state
        hasUnsavedSubtitleTranslationChanges =
            state != savedSubtitleTranslationState
        scheduleAutosaveBackupIfNeeded()
    }

    private func installRestoredSubtitleTranslationState(
        _ state: SubtitleTranslationProjectState
    ) {
        subtitleTranslationState = state
        savedSubtitleTranslationState = state
        hasUnsavedSubtitleTranslationChanges = false
    }

    var subtitleTranslationSRTExportStem: String? {
        if let mediaStem = exactLoadedMediaStem?.trimmingCharacters(in: .whitespacesAndNewlines),
           !mediaStem.isEmpty {
            return mediaStem
        }
        if let projectStem = loadedAISSProjectURL?.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !projectStem.isEmpty {
            return projectStem
        }
        if let srtStem = activeSRTSaveURL?.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !srtStem.isEmpty {
            return srtStem
        }
        return nil
    }

    var exportableSubtitleTranslationTracks: [SubtitleTranslationTrack] {
        let state = subtitleTranslationState
        let validTracks = state.tracks.filter {
            $0.validates(
                sourceSegments: subtitles,
                sourceRevision: subtitleSourceRevision
            )
        }
        var selectedByLanguage: [String: SubtitleTranslationTrack] = [:]
        for track in validTracks {
            let key = track.targetLanguageTag.lowercased()
            if let existing = selectedByLanguage[key] {
                let candidateMatchesCurrent =
                    track.outputStyle == state.outputStyle
                    && track.providerID == state.providerID
                let existingMatchesCurrent =
                    existing.outputStyle == state.outputStyle
                    && existing.providerID == state.providerID
                if (candidateMatchesCurrent && !existingMatchesCurrent)
                    || (candidateMatchesCurrent == existingMatchesCurrent
                        && track.createdAt >= existing.createdAt) {
                    selectedByLanguage[key] = track
                }
            } else {
                selectedByLanguage[key] = track
            }
        }
        var ordered: [SubtitleTranslationTrack] = []
        var emittedKeys = Set<String>()
        for targetTag in state.targetLanguageTags {
            let key = SubtitleSourceLanguageProvenance
                .normalizedLanguageTag(targetTag)
                .lowercased()
            if let track = selectedByLanguage[key],
               emittedKeys.insert(key).inserted {
                ordered.append(track)
            }
        }
        let remaining = selectedByLanguage
            .filter { !emittedKeys.contains($0.key) }
            .sorted {
                $0.value.targetLanguageTag.localizedStandardCompare(
                    $1.value.targetLanguageTag
                ) == .orderedAscending
            }
            .map(\.value)
        ordered.append(contentsOf: remaining)
        return ordered
    }

    var hasExportableSubtitleTranslationTracks: Bool {
        !exportableSubtitleTranslationTracks.isEmpty
    }

    func subtitleTranslationSRTPlans(
        displayLocaleIdentifier: String
    ) throws -> [SubtitleTranslationSRTDocumentPlan] {
        guard let stem = subtitleTranslationSRTExportStem else {
            throw SubtitleTranslationSRTExportError.emptyFilename
        }
        let currentTracks = exportableSubtitleTranslationTracks
        return try SubtitleTranslationSRTExporter.plans(
            tracks: currentTracks,
            baseStem: stem,
            localizedLanguageName: { languageTag in
                let displayLocale = Locale(identifier: displayLocaleIdentifier)
                let language = Locale.Language(identifier: languageTag)
                return displayLocale.localizedString(forIdentifier: languageTag)
                    ?? displayLocale.localizedString(
                        forLanguageCode: language.languageCode?.identifier
                            ?? languageTag
                    )
            }
        )
    }

    /// `ARTSRT1208`: after the translation SRT files are saved. Text art in
    /// the source captions can lose its shape in them.
    func noteSubtitleTranslationSRTExportSaved(
        fileCount: Int = 0,
        filenames: [String] = []
    ) {
        if let notice = TextArtSRTExportNotice.translationExportCompleted(texts: subtitles.lazy.map(\.text)) {
            statusMessage = notice
        } else if fileCount > 0 {
            EditorStatusEventCenter.post(
                AppUIStrings.autoTranslationSRTExportCompletedTemplate,
                replacements: ["{count}": String(fileCount)]
            )
        }
        if fileCount > 0 || !filenames.isEmpty {
            logAutomation(
                "subtitle_translation_srt_export_completed",
                fields: [
                    "file_count": .int(max(fileCount, filenames.count)),
                    "filenames": .string(filenames.joined(separator: ",")),
                    "status": .string("ok")
                ]
            )
        }
    }
}
