import Foundation
import TaptionSubtitlePolicy

// MARK: - Word correction note application (자막학습 companion A)
//
// New extension file (no existing file edited): exposes the manual
// "re-apply corrections" entry point. The recognition-completion path now
// invokes the asynchronous, revision-gated auto-apply entry point when the
// user preference is enabled.
extension ContentViewModel {
    /// Runs only when explicitly launched by the validation harness. This is a
    /// one-shot, text-only framework probe and never reads or mutates a project.
    func runSubtitleLearningDeviceProbeIfRequested() {
        guard ProcessInfo.processInfo.environment["TAPTION_SUBTITLE_LEARNING_DEVICE_PROBE"] == "1",
              !hasRunSubtitleLearningDeviceProbe else {
            return
        }
        hasRunSubtitleLearningDeviceProbe = true

        Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .utility) {
                let spellInput = "This sentnce has a typo."
                let grammarInput = "She don't likes this subtitle."
                let translationInput = "안녕하세요."
                let spellAvailability = await SpellCheckStage.availabilityDescription(for: "en")
                let translationAvailability = await TranslateStage.availabilityDescription(
                    sourceLanguage: "ko",
                    targetLanguage: "en"
                )
                let grammarAvailability = GrammarRewriteStage.availabilityDescription()
                let spellOutput = await SpellCheckStage().enhance(spellInput, language: "en")
                let translationOutput = await TranslateStage(targetLanguage: "en")
                    .enhance(translationInput, language: "ko")
                let grammarOutput = await GrammarRewriteStage()
                    .enhance(grammarInput, language: "en")
                return (
                    spellInput,
                    spellOutput,
                    spellAvailability,
                    grammarInput,
                    grammarOutput,
                    grammarAvailability,
                    translationInput,
                    translationOutput,
                    translationAvailability
                )
            }.value
            guard let self else { return }
            self.logAutomation(
                "subtitle_learning_framework_probe",
                fields: [
                    "spell_input": .string(result.0),
                    "spell_output": .string(result.1),
                    "spell_changed": .bool(result.0 != result.1),
                    "spell_capability": .string(result.2),
                    "grammar_input": .string(result.3),
                    "grammar_output": .string(result.4),
                    "grammar_changed": .bool(result.3 != result.4),
                    "grammar_capability": .string(result.5),
                    "translation_input": .string(result.6),
                    "translation_output": .string(result.7),
                    "translation_changed": .bool(result.6 != result.7),
                    "translation_capability": .string(result.8),
                    "status": .string("completed")
                ]
            )
        }
    }

    /// Directory that backs the user's word-correction note.
    nonisolated static func wordCorrectionNoteDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("SubtitleLearning", isDirectory: true)
    }

    var wordCorrectionNoteStore: WordCorrectionNoteStore {
        WordCorrectionNoteStore(directory: Self.wordCorrectionNoteDirectory())
    }

    /// R1 — the WhisperKit initial prompt derived from the user's correction note,
    /// scoped to the recognition language. Fed into `DecodingOptions.promptTokens`
    /// so the decoder is biased toward the spellings the user keeps fixing. nil
    /// when the note contributes no usable terms.
    func whisperRecognitionVocabularyPrompt() -> String? {
        // Scope the glossary to the same language recognition is pinned to (R4),
        // so "Automatic" on a non-Korean device still selects the right rules.
        let language = SubtitleLearningRuntime.languageKey(for: whisperRecognitionResolvedLocaleIdentifier())
        return WhisperRecognitionVocabularyPromptPolicy.prompt(
            from: WordCorrectionLearningPolicy.wordOnly(wordCorrectionLearning.frozenNote ?? wordCorrectionNoteStore.load()),
            language: language
        )
    }

    var autoApplyWordCorrectionsAfterRecognition: Bool {
        wordCorrectionLearning.frozenAutoApply
            ?? SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition
    }

    func captureWordCorrectionRecognitionBaseline(generationID: UUID, language: String?) async {
        let segments = subtitles
        let revision = subtitleSourceRevision
        let fps = canvasVideoState.normalizedFPS
        let previous = wordCorrectionLearning.baseline
        let mediaIdentity = selectedPhotoLibraryVideoIdentifier.map { "photos:\($0)" }
            ?? selectedVideoURL?.standardizedFileURL.absoluteString
            ?? loadedAISSProjectURL?.standardizedFileURL.absoluteString
            ?? "session:\(generationID.uuidString)"
        let baseline = await Task.detached(priority: .utility) {
            WordCorrectionRecognitionBaseline.capture(segments, mediaIdentity: mediaIdentity,
                generationID: generationID, language: language, fps: fps, previous: previous)
        }.value
        guard !Task.isCancelled, subtitleSourceRevision == revision else { return }
        wordCorrectionLearning.restore(baseline)
    }

    /// Loads and evaluates a full-document correction note away from the main
    /// actor, then installs one canonical mutation only if the source revision
    /// still matches the snapshot used for calculation.
    @discardableResult
    func applyWordCorrectionsAsync(language: String? = nil, note: WordCorrectionNote? = nil) async -> Int {
        let before = subtitles
        let sourceRevision = subtitleSourceRevision
        let store = wordCorrectionNoteStore
        let frozenNote = note ?? wordCorrectionLearning.frozenNote
        let outcome = await Task.detached(priority: .utility) {
            WordCorrectionSubtitleApplier.apply(
                WordCorrectionLearningPolicy.wordOnly(frozenNote ?? store.load()),
                to: before,
                language: language
            )
        }.value
        guard !Task.isCancelled, subtitleSourceRevision == sourceRevision else {
            return 0
        }
        return installWordCorrectionOutcome(outcome, before: before, language: language)
    }

    private func installWordCorrectionOutcome(
        _ outcome: WordCorrectionSubtitleApplier.Outcome,
        before: [SubtitleSegment],
        language: String?
    ) -> Int {
        guard outcome.didChange else { return 0 }
        suppressCorrectionSuggestionRecording = true
        defer { suppressCorrectionSuggestionRecording = false }
        subtitles = outcome.segments
        registerSubtitleEdit(before: before)
        logAutomation(
            "word_correction_applied",
            fields: [
                "changed_segment_count": .int(outcome.changedSegmentIDs.count),
                "total_corrections": .int(outcome.totalCorrections),
                "language": .string(language ?? "any"),
                "status": .string("ok")
            ]
        )
        return outcome.changedSegmentIDs.count
    }

    /// Debounced editor linter. Local D1 edits lint only the changed span;
    /// unsupported bulk publishes intentionally rebuild the lint snapshot.
    /// The actual scan runs on a utility executor after the edit settles.
    func scheduleSubtitleLintRefresh(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        includeSemanticReview: Bool = false,
        editScript: TimelineSpliceEditScript? = nil
    ) {
        subtitleLintRefreshTask?.cancel()
        let revision = subtitleSourceRevision
        subtitleLintRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled, let self,
                  self.subtitleSourceRevision == revision else {
                return
            }
            // A debounced edit may supersede another edit anywhere in the
            // document. Recheck the latest snapshot off-main, independently
            // of packaging availability and potentially slow semantic review.
            let duplicates = await Task.detached(priority: .utility) {
                SubtitleLintEngine.adjacentDuplicates(in: SubtitleLintEngine.inputs(for: after))
            }.value
            guard !Task.isCancelled, self.subtitleSourceRevision == revision else { return }
            var updated = self.subtitleLintFindings
            for (id, values) in updated where values.contains(where: { $0.kind == .adjacentDuplicate }) {
                let remaining = values.filter { $0.kind != .adjacentDuplicate }
                updated[id] = remaining.isEmpty ? nil : remaining
            }
            for (id, finding) in duplicates { updated[id, default: []].append(finding) }
            if self.subtitleLintFindings != updated { self.subtitleLintFindings = updated }
            self.performSubtitleLintRefresh(
                duplicates: duplicates,
                before: before,
                after: after,
                includeSemanticReview: includeSemanticReview,
                editScript: editScript,
                revision: revision
            )
        }
    }

    /// Runs after the debounce window so policy-file resolution, local input
    /// projection and canvas layout preparation never occupy the edit-release
    /// frame. The expensive lint scan itself remains on the utility executor.
    private func performSubtitleLintRefresh(
        duplicates: [UUID: SubtitleLintFinding],
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        includeSemanticReview: Bool,
        editScript: TimelineSpliceEditScript?,
        revision: Int
    ) {
        let language = SubtitleLearningRuntime.languageKey(
            for: whisperRecognitionResolvedLocaleIdentifier()
        )
        guard let policy = SubtitleLearningRuntime.resolvedLintPolicy(
            for: language,
            directory: Self.wordCorrectionNoteDirectory()
        ) else {
            var findings = duplicates.mapValues { [$0] }
            for segment in after where !segment.isGap && segment.end - segment.start <= 0.5 + 1e-9 {
                findings[segment.id, default: []].append(
                    SubtitleLintFinding(kind: .tooShortDuration, observed: max(0, segment.end - segment.start), limit: 0.5)
                )
            }
            subtitleLintFindings = findings
            return
        }

        let lintSegments: [SubtitleSegment]
        let affectedIDs: Set<UUID>
        let replacesWholeSnapshot: Bool
        switch editScript ?? Self.timelineSpliceEditScript(before: before, after: after) {
        case .unchanged, .indexOnly:
            return
        case .textOnly(let offset):
            // Identical neighbourhood to the one-row `.replacement` this shape
            // used to be classified as: the rewritten row plus one row of
            // context on each side.
            let lowerBound = max(0, offset - 1)
            let upperBound = min(after.count, offset + 2)
            lintSegments = Array(after[lowerBound..<upperBound])
            affectedIDs = Set(
                before[max(0, offset - 1)..<min(before.count, offset + 1)].map(\.id)
            ).union(lintSegments.map(\.id))
            replacesWholeSnapshot = false
        case .timingOnly(let span):
            let lowerBound = max(0, span.lowerBound - 1)
            let upperBound = min(after.count, span.upperBound + 2)
            lintSegments = Array(after[lowerBound..<upperBound])
            affectedIDs = Set(lintSegments.map(\.id))
            replacesWholeSnapshot = false
        case .replacement(let beforeRange):
            let commonSuffixCount = before.count - beforeRange.upperBound
            let afterUpperBound = max(beforeRange.lowerBound, after.count - commonSuffixCount)
            let lowerBound = max(0, beforeRange.lowerBound - 1)
            let upperBound = min(after.count, max(lowerBound, afterUpperBound + 1))
            lintSegments = Array(after[lowerBound..<upperBound])
            let oldLowerBound = max(0, beforeRange.lowerBound - 1)
            let oldUpperBound = min(before.count, beforeRange.upperBound + 1)
            affectedIDs = Set(before[oldLowerBound..<oldUpperBound].map(\.id))
                .union(lintSegments.map(\.id))
            replacesWholeSnapshot = false
        case .replacementWithIndexNormalization(let beforeRange):
            let commonSuffixCount = before.count - beforeRange.upperBound
            let afterUpperBound = max(beforeRange.lowerBound, after.count - commonSuffixCount)
            let lowerBound = max(0, beforeRange.lowerBound - 1)
            let upperBound = min(after.count, max(lowerBound, afterUpperBound + 1))
            lintSegments = Array(after[lowerBound..<upperBound])
            let oldLowerBound = max(0, beforeRange.lowerBound - 1)
            let oldUpperBound = min(before.count, beforeRange.upperBound + 1)
            affectedIDs = Set(before[oldLowerBound..<oldUpperBound].map(\.id))
                .union(lintSegments.map(\.id))
            replacesWholeSnapshot = false
        case .unsupported:
            lintSegments = after
            affectedIDs = []
            replacesWholeSnapshot = true
        }
        let inputs = SubtitleLintEngine.inputs(for: lintSegments)
        let lowConfidenceIDs = whisperLowConfidenceSegmentIDs
        let styleSettings = subtitleStyleSettings.normalized
        let sourceResolution = videoState.resolution
        let sourceWidth = sourceResolution.width.isFinite && sourceResolution.width > 0
            ? Int(sourceResolution.width.rounded())
            : 1280
        let sourceHeight = sourceResolution.height.isFinite && sourceResolution.height > 0
            ? Int(sourceResolution.height.rounded())
            : 720
        let layoutPlan = SubtitleOverlayLayoutPlan.make(
            settings: styleSettings,
            renderWidth: sourceWidth,
            sourceVideoWidth: sourceWidth,
            sourceVideoHeight: sourceHeight
        )

        subtitleLintRefreshTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            var findings = await Task.detached(priority: .utility) {
                var result = SubtitleLintEngine.lintDocument(
                    inputs, policy: policy, includeAdjacentDuplicates: false
                )
                for segment in lintSegments where !segment.isGap {
                    let physicalLines = SubtitleVideoExportRenderer.renderedLineCount(
                        for: segment,
                        settings: styleSettings,
                        width: layoutPlan.renderWidth,
                        height: layoutPlan.renderHeight,
                        referenceHeight: CGFloat(layoutPlan.referenceVideoHeight)
                    )
                    if SubtitleLintEngine.reportsCanvasWrap(
                        physicalLines: physicalLines, text: segment.text
                    ) {
                        result[segment.id]?.removeAll { $0.kind == .tooManyLines }
                        result[segment.id, default: []].append(
                            SubtitleLintFinding(
                                kind: .wrapsOnCanvas,
                                observed: Double(physicalLines),
                                limit: 1
                            )
                        )
                    }
                    if lowConfidenceIDs.contains(segment.id) {
                        result[segment.id, default: []].append(
                            SubtitleLintFinding(
                                kind: .lowConfidence,
                                observed: 0,
                                limit: SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold
                            )
                        )
                    }
                }
                return result
            }.value
            guard !Task.isCancelled else { return }

            for segment in lintSegments
                where !segment.isGap && lowConfidenceIDs.contains(segment.id) {
                let words = await SpellCheckStage.suspectedWords(
                    in: segment.text,
                    language: language
                )
                if !words.isEmpty {
                    findings[segment.id, default: []].append(
                        SubtitleLintFinding(
                            kind: .possibleMisspelling,
                            observed: Double(words.count),
                            limit: 0,
                            detail: words.prefix(3).joined(separator: ", ")
                        )
                    )
                }
                guard includeSemanticReview, !Task.isCancelled else { continue }
                if let reason = await SemanticSubtitleReviewStage.review(
                    text: segment.text,
                    language: language
                ) {
                    findings[segment.id, default: []].append(
                        SubtitleLintFinding(
                            kind: .possibleRecognitionError,
                            observed: 1,
                            limit: 0,
                            detail: reason
                        )
                    )
                }
            }
            await Self.appendDictionarySpellingFindings(
                to: &findings,
                segments: lintSegments,
                skipping: lowConfidenceIDs,
                language: language
            )
            guard !Task.isCancelled, let self, self.subtitleSourceRevision == revision else {
                return
            }
            for (id, finding) in duplicates where replacesWholeSnapshot || affectedIDs.contains(id) {
                findings[id, default: []].append(finding)
            }
            if replacesWholeSnapshot {
                if self.subtitleLintFindings != findings {
                    self.subtitleLintFindings = findings
                }
            } else {
                var updated = self.subtitleLintFindings
                for id in affectedIDs { updated[id] = nil }
                for (id, value) in findings { updated[id] = value }
                if self.subtitleLintFindings != updated {
                    self.subtitleLintFindings = updated
                }
            }
        }
    }

    /// How many captions go to `UITextChecker` per main-actor slice.
    ///
    /// The checker is main-thread only, so the whole-document 맞춤법 pass is cut
    /// into slices with a cooperative yield between them: 64 captions is ~2 ms
    /// of measured checker work, short enough that a scroll or a keystroke does
    /// not wait behind it, while still amortizing the actor hop.
    static let subtitleSpellCheckBatchSize = 64

    /// Owner (build 38) 맞춤법 틀림, dictionary half.
    ///
    /// The pre-existing `possibleMisspelling` rule only ever looked at Whisper
    /// low-confidence rows, so an imported subtitle file or an Apple Speech
    /// result never got a spelling warning at all. This pass covers every other
    /// caption; those low-confidence rows are skipped here precisely so a row
    /// can never show two spelling reasons at once.
    ///
    /// Capability is read at runtime, never assumed: `SpellCheckStage` resolves
    /// the caption language against `UITextChecker.availableLanguages`. Up to
    /// iOS 26 that list had no Korean, Japanese or Chinese entry (probe:
    /// `ios/Reports/20260804-owner-batch/subtitle-warning-linguistic-capability-probe.txt`);
    /// iOS 27 lists Korean. Where the OS has no dictionary this pass produces
    /// nothing and the deterministic `SubtitleLinguisticWarningPolicy`
    /// orthography rules are the only 맞춤법 coverage; where it does, Hangul
    /// words still pass the policy's conservative
    /// `koreanDictionarySuspect` gate before they become a finding.
    private static func appendDictionarySpellingFindings(
        to findings: inout [UUID: [SubtitleLintFinding]],
        segments: [SubtitleSegment],
        skipping skippedIDs: Set<UUID>,
        language: String?
    ) async {
        let candidates = segments.filter { segment in
            !segment.isGap
                && !skippedIDs.contains(segment.id)
                && !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !candidates.isEmpty,
              !Task.isCancelled,
              await SpellCheckStage.hasDictionary(for: language) else {
            return
        }
        var index = 0
        while index < candidates.count, !Task.isCancelled {
            let upperBound = min(index + subtitleSpellCheckBatchSize, candidates.count)
            let batch = Array(candidates[index..<upperBound])
            let scanned = await SpellCheckStage.suspectedWords(
                inBatch: batch.map(\.text),
                language: language
            )
            for (offset, words) in scanned.enumerated() where !words.isEmpty {
                let suspects = SubtitleLinguisticWarningPolicy.dictionarySpellingSuspects(
                    words,
                    in: batch[offset].text
                )
                guard !suspects.isEmpty else { continue }
                findings[batch[offset].id, default: []].append(
                    SubtitleLintFinding(
                        kind: .spellingError,
                        observed: Double(suspects.count),
                        limit: 0,
                        detail: suspects.prefix(3).joined(separator: ", "),
                        evidence: .dictionary
                    )
                )
            }
            index = upperBound
            await Task.yield()
        }
    }

    func refreshSubtitleLintForCurrentDocument(includeSemanticReview: Bool = true) {
        scheduleSubtitleLintRefresh(
            before: [],
            after: subtitles,
            includeSemanticReview: includeSemanticReview
        )
    }

    func prepareBilingualSubtitleTrack(
        targetLanguage: String,
        sourceLanguage: String?
    ) {
        let target = targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        var state = subtitleTranslationState
        state.isEnabled = true
        state.setOutputStyle(.translationAndOriginal)
        state.targetLanguageTags = [target]
        if let sourceLanguage,
           !sourceLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            state.sourceLanguage = SubtitleSourceLanguageProvenance(
                languageTag: sourceLanguage,
                origin: .importMetadata
            )
        } else {
            state.sourceLanguage = effectiveSubtitleTranslationSourceLanguage
        }
        publishSubtitleTranslationState(state)
        statusMessage = AppUIStrings.bilingualSubtitlePreparingMessage
    }

    /// Installs only a translation result derived from the current canonical
    /// subtitle revision. A stale `.translationTask` completion is discarded.
    @discardableResult
    func installPreparedBilingualSubtitleTrack(
        _ translated: [BilingualCaption],
        sourceRevision: Int,
        targetLanguage: String
    ) -> Bool {
        guard subtitleSourceRevision == sourceRevision else { return false }
        let translatedCount = translated.filter {
            let translatedText = $0.translatedText.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            return !translatedText.isEmpty
                && translatedText != $0.sourceText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
        }.count
        let target = SubtitleSourceLanguageProvenance.normalizedLanguageTag(
            targetLanguage
        )
        var state = subtitleTranslationState
        state.isEnabled = true
        state.setOutputStyle(.translationAndOriginal)
        state.targetLanguageTags = [target]
        state.sourceLanguage = effectiveSubtitleTranslationSourceLanguage
        guard translatedCount > 0 else {
            let removedTrackIDs = Set(
                state.tracks.lazy.filter {
                    $0.targetLanguageTag.caseInsensitiveCompare(target)
                        == .orderedSame
                }.map(\.id)
            )
            state.tracks.removeAll {
                removedTrackIDs.contains($0.id)
            }
            if let activeTrackID = state.activeTrackID,
               removedTrackIDs.contains(activeTrackID) {
                state.activeTrackID = nil
            }
            publishSubtitleTranslationState(state)
            statusMessage = AppUIStrings.subtitleLearningOriginalCaptionsMessage
            logAutomation(
                "bilingual_subtitle_track_prepared",
                fields: [
                    "target_language": .string(targetLanguage),
                    "caption_count": .int(translated.count),
                    "translated_count": .int(0),
                    "status": .string("identity_fallback")
                ]
            )
            return true
        }
        let translatedByID = Dictionary(
            uniqueKeysWithValues: translated.map { ($0.id, $0) }
        )
        let source = subtitles.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
        let cues = source.map { segment in
            let translatedCaption = translatedByID[segment.id]
            let translatedText = translatedCaption?.translatedText ?? ""
            return SubtitleTranslationCue(
                sourceSegment: segment,
                translatedText: translatedText,
                requestSucceeded: translatedCaption != nil
                    && !translatedText.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty,
                failureDetail: translatedCaption == nil
                    ? "missing_response"
                    : nil
            )
        }
        let track = SubtitleTranslationTrack(
            sourceRevision: sourceRevision,
            sourceLanguage: state.sourceLanguage
                ?? effectiveSubtitleTranslationSourceLanguage,
            targetLanguageTag: target,
            providerID: .apple,
            outputStyle: .translationAndOriginal,
            cues: cues
        )
        guard track.validates(
            sourceSegments: subtitles,
            sourceRevision: sourceRevision
        ), state.install(track) else { return false }
        publishSubtitleTranslationState(state)
        statusMessage = AppUIStrings.subtitleLearningBilingualReadyMessage(
            translatedCount
        )
        logAutomation(
            "bilingual_subtitle_track_prepared",
            fields: [
                "target_language": .string(targetLanguage),
                "caption_count": .int(cues.count),
                "translated_count": .int(translatedCount),
                "status": .string("ok")
            ]
        )
        return true
    }

    func invalidatePreparedBilingualTrackIfNeeded() {
        invalidateSubtitleTranslationTracksIfNeeded()
    }

    func subtitlesApplyingPreparedBilingualTrack(
        _ source: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        guard let translated = activeSubtitleTranslationSegments() else { return source }
        let translatedByID = Dictionary(
            uniqueKeysWithValues: translated.map { ($0.id, $0.text) }
        )
        return source.map { segment in
            guard !segment.isGap,
                  let translation = translatedByID[segment.id] else {
                return segment
            }
            return segment.updatingText(translation)
        }
    }

    func preparedBilingualSRT(for source: [SubtitleSegment]) -> String? {
        guard let translated = activeSubtitleTranslationSegments(),
              translated.count == source.filter({ !$0.isGap }).count else {
            return nil
        }
        let sourceTextByID = Dictionary(
            uniqueKeysWithValues: source.map { ($0.id, $0.text) }
        )
        guard translated.contains(where: {
            sourceTextByID[$0.id] != $0.text
        }) else { return nil }
        return SRTExport.contents(for: translated)
    }
}
