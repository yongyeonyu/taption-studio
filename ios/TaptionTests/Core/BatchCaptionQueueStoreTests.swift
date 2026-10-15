import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import CryptoKit
import Testing
@testable import Taption

struct BatchCaptionQueueStoreTests {
    @Test func automaticRetryLedgerRoundTripsAndLegacyItemsDefaultToNoRetry() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var item = BatchCaptionQueueItem(source: .photos("owned"), displayName: "A.mov")
        item.automaticRetryCount = 1
        item.automaticRetryFailure = .init(error: BatchCaptionQueueStageFailure(
            stage: .autoCaption, reason: "first_failure", detail: "First failure"), phase: .analyzing)
        var job = BatchCaptionQueueJob()
        job.items = [item]
        try await store.save(job)
        let restored = try #require(try await store.restore())
        #expect(restored.items[0].automaticRetryCount == 1)
        #expect(restored.items[0].automaticRetryFailure == item.automaticRetryFailure)
        var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])
        legacy.removeValue(forKey: "automaticRetryCount")
        legacy.removeValue(forKey: "automaticRetryFailure")
        let decoded = try JSONDecoder().decode(BatchCaptionQueueItem.self,
            from: JSONSerialization.data(withJSONObject: legacy))
        #expect(decoded.automaticRetryCount == nil && decoded.automaticRetryFailure == nil)
        #expect(decoded.id == item.id && decoded.source == item.source)
    }

    @Test func snapshotValidationRejectsCrossArchiveIdentityAndFailedArchives() throws {
        var job = BatchCaptionQueueJob()
        let item = BatchCaptionQueueItem(source: .photos("source"), displayName: "Clip.mov")
        job.items = [item]
        try BatchCaptionQueueSnapshotPolicy.validate(job, expectedID: job.id)
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionQueueSnapshotPolicy.validate(job, expectedID: UUID())
        }
        var archived = item
        archived.phase = .completed
        job.archivedItems = [archived]
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionQueueSnapshotPolicy.validate(job)
        }
        archived = BatchCaptionQueueItem(source: .photos("other"), displayName: "Other.mov")
        archived.phase = .failed
        job.archivedItems = [archived]
        #expect(throws: BatchCaptionQueueError.invalidSnapshot) {
            try BatchCaptionQueueSnapshotPolicy.validate(job)
        }
        archived.phase = .noSpeech
        job.archivedItems = [archived]
        try BatchCaptionQueueSnapshotPolicy.validate(job)
    }

    @Test(arguments: [BatchCaptionQueuePhase.draft, .running, .paused, .stopped, .completed], [false, true])
    func recoveryPreservesResultsAcrossEveryQueuePhase(phase: BatchCaptionQueuePhase, dismissed: Bool) {
        let phases: [BatchCaptionQueueItemPhase] = [
            .ready, .preparing, .analyzing, .snapshotting, .exporting, .saving, .completed, .failed, .paused, .noSpeech
        ]
        let expectedPhases: [BatchCaptionQueueItemPhase] = [
            .ready, .paused, .paused, .paused, .paused, .paused, .completed, .failed, .paused, .noSpeech
        ]
        var job = BatchCaptionQueueJob()
        job.phase = phase
        job.resumeOnForeground = true
        job.elapsedSeconds = 42
        job.items = phases.map { itemPhase in
            var item = BatchCaptionQueueItem(source: .photos("source"), displayName: "Clip.mov")
            item.phase = itemPhase
            item.hasUserEdits = true
            item.editGeneration = 3
            item.photosAssetIdentifier = "delivered"
            return item
        }
        job.archivedItems = [job.items[6]]
        var expected = job
        expected.phase = dismissed ? .stopped : (phase == .running ? .paused : phase)
        expected.resumeOnForeground = false
        for index in expected.items.indices { expected.items[index].phase = expectedPhases[index] }
        #expect(BatchCaptionQueueSnapshotPolicy.recovered(job, panelDismissed: dismissed) == expected)
    }

    @Test func pendingDeletionRetainsEditsAndCompletesOnlyItsOwnGeneration() throws {
        var state = BatchCaptionProjectDeletionState()
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("source"), displayName: "Clip.mov")
        item.hasUserEdits = true
        item.editGeneration = 3
        item.lastUserEditAt = Date(timeIntervalSince1970: 1234)
        job.items = [item]
        let otherID = UUID()
        state.beginChild(item.id, generation: 3)
        state.beginChild(item.id, generation: 1)
        state.beginChild(otherID, generation: 2)
        #expect(try state.retainingUndeletedProjects(in: job) == job)
        #expect(throws: BatchCaptionQueueError.interrupted) { try state.requirePublicationAllowed() }
        state.completeChild(item.id)
        #expect(state.childEditGenerations[item.id.uuidString] == 3)
        #expect(state.pending?.childEditGenerations[otherID.uuidString] == 2)
        let retained = try state.retainingUndeletedProjects(in: job)
        #expect(retained.items[0].hasUserEdits == false && retained.items[0].lastUserEditAt == nil)
        job.items[0].editGeneration = 4
        #expect(try state.retainingUndeletedProjects(in: job) == job)
        state.completeChild(otherID)
        try state.requirePublicationAllowed()
        state.beginGroup()
        #expect(try state.retainingUndeletedProjects(in: job) == job)
        state.completeGroup()
        #expect(state.pending == nil && state.groupDeleted)
        #expect(throws: CancellationError.self) { try state.requirePublicationAllowed() }
        #expect(throws: CancellationError.self) { try state.retainingUndeletedProjects(in: job) }
    }

    @Test func dismissalSurvivesLateRunningSaveAndStoreRecreation() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("preserved"), displayName: "Clip.mov")
        item.phase = .analyzing
        job.items = [item]
        job.phase = .running
        job.resumeOnForeground = true
        try await store.save(job)
        try store.setPanelDismissed(true, for: job.id)
        // A worker may still hold this pre-cancellation snapshot.
        try await store.save(job)
        let reopened = BatchCaptionQueueStore(rootURL: fixture.root)
        let restored = try #require(try await reopened.restore())
        #expect(try reopened.isPanelDismissed(for: job.id))
        #expect(restored.phase == .stopped && !restored.resumeOnForeground)
        #expect(restored.items[0].id == item.id && restored.items[0].phase == .paused)
        try reopened.setPanelDismissed(false, for: job.id)
        let explicitlyReopened = try #require(try await reopened.restore())
        #expect(explicitlyReopened.phase == .paused && !explicitlyReopened.resumeOnForeground)
        #expect(!(try reopened.isPanelDismissed(for: job.id)))
    }

    @Test func revisedArtifactsAndPhotosReceiptsPreserveLegacyGeneration() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let job = UUID(), item = UUID(), revision = UUID()
        let legacy = try await store.writeSRT("old", jobID: job, itemID: item)
        try await store.recordPhotosReceipt("old-photo", jobID: job, itemID: item)
        let revised = try await store.writeSRT("new", jobID: job, itemID: item, revisionID: revision)
        #expect(legacy != revised)
        let oldURL = try await store.srtURL(jobID: job, itemID: item)
        let newURL = try await store.srtURL(jobID: job, itemID: item, revisionID: revision)
        #expect(oldURL != newURL)
        #expect(try String(contentsOf: oldURL, encoding: .utf8) == "old")
        #expect(try String(contentsOf: newURL, encoding: .utf8) == "new")
        #expect(try await store.photosReceipt(jobID: job, itemID: item, revisionID: revision) == nil)
        try await store.recordPhotosReceipt("new-photo", jobID: job, itemID: item, revisionID: revision)
        #expect(try await store.photosReceipt(jobID: job, itemID: item) == "old-photo")
        #expect(try await store.photosReceipt(jobID: job, itemID: item, revisionID: revision) == "new-photo")
    }

    @Test func changedDeliveryReplacesOnlyVerifiedOwnedBytes() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let source = fixture.root.appendingPathComponent("new.srt")
        let output = fixture.root.appendingPathComponent("external.srt")
        try Data("old".utf8).write(to: output)
        let old = try BatchCaptionQueueStore.proof(at: output)
        try Data("new".utf8).write(to: source)
        let new = try BatchCaptionQueueStore.proof(at: source)
        try await store.deliverFile(from: source, to: output, proof: new, replacing: old)
        #expect(try String(contentsOf: output, encoding: .utf8) == "new")
        try await store.deliverFile(from: source, to: output, proof: new, replacing: old)
        try Data("user changed".utf8).write(to: output)
        do {
            try await store.deliverFile(from: source, to: output, proof: new, replacing: old)
            Issue.record("Unrelated bytes must not be replaced.")
        } catch { #expect(error as? BatchCaptionQueueError == .outputCollision) }
        #expect(try String(contentsOf: output, encoding: .utf8) == "user changed")
        try Data("corrupt source".utf8).write(to: source)
        do {
            try await store.deliverFile(from: source, to: output, proof: new, replacing: old)
            Issue.record("A stale source proof must fail before replacement.")
        } catch { #expect(error as? BatchCaptionQueueError == .invalidSnapshot) }
        #expect(try String(contentsOf: output, encoding: .utf8) == "user changed")
    }

    @Test func intactOutputsCannotBypassDamagedOrIncompleteProjectStages() {
        var item = BatchCaptionQueueItem(source: .photos("owned"), displayName: "A.mov")
        item.completedStages = [.vad, .autoCaption]
        item.subtitleCount = 3
        let stages: [AutoCaptionMenuRunStage] = [.vad, .autoCaption]
        #expect(BatchCaptionQueueProjectProofs.canReuseOutputs(item: item, requiredStages: stages,
            projectIsValid: true, srtIsValid: true))
        #expect(!BatchCaptionQueueProjectProofs.canReuseOutputs(item: item, requiredStages: stages,
            projectIsValid: false, srtIsValid: true))
        #expect(!BatchCaptionQueueProjectProofs.canReuseOutputs(item: item, requiredStages: stages,
            projectIsValid: true, srtIsValid: false))
        item.completedStages = [.vad]
        #expect(!BatchCaptionQueueProjectProofs.canReuseOutputs(item: item, requiredStages: stages,
            projectIsValid: true, srtIsValid: true))
        item.subtitleCount = 0
        #expect(!item.isNoSpeech)
        item.completedStages.append(.autoCaption)
        #expect(BatchCaptionQueueProjectProofs.canReuseOutputs(item: item, requiredStages: stages,
            projectIsValid: true, srtIsValid: true))
    }

    @Test func invalidatedStageArtifactsRetainNamesReceiptsAndExternalBytes() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        var item = BatchCaptionQueueItem(source: .photos("owned"), displayName: "A.mov")
        item.hasProjectSnapshot = true
        item.completedStages = [.autoCaption]
        item.subtitleCount = 3
        item.outputNames = .init(srtFilename: "A.srt", movieFilename: "A_자막.mov")
        item.srtProof = try await store.writeSRT("old result", jobID: jobID, itemID: item.id)
        item.movieProof = item.srtProof
        item.srtDelivered = true
        item.movieDelivered = true
        item.photosAssetIdentifier = "saved-output"
        item.photosDeliveryAttempted = true
        let names = item.outputNames
        BatchCaptionQueueProjectProofs.invalidateStageResults(in: &item)
        #expect(item.completedStages.isEmpty && !item.hasProjectSnapshot)
        #expect(item.projectProofs == nil && item.subtitleCount == nil)
        #expect(item.srtProof == nil && item.movieProof == nil)
        #expect(!item.srtDelivered && !item.movieDelivered)
        #expect(item.outputNames == names)
        #expect(item.photosAssetIdentifier == "saved-output" && item.photosDeliveryAttempted)
        let url = try await store.srtURL(jobID: jobID, itemID: item.id)
        #expect(try String(contentsOf: url, encoding: .utf8) == "old result")
    }

    @Test func missingRequiredManifestReportsExactPath() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let job = UUID(), item = UUID()
        let project = try await store.projectURL(jobID: job, itemID: item)
        _ = try fixture.writeNativeProject(at: project)
        let manifest = TaptionFCPXMLProjectWriter.manifestURL(for: project)
        try FileManager.default.removeItem(at: manifest)
        do {
            _ = try await store.captureProjectProofs(jobID: job, itemID: item)
            Issue.record("A required manifest cannot be skipped.")
        } catch {
            let diagnostic = error as NSError
            #expect(diagnostic.userInfo[NSFilePathErrorKey] as? String == manifest.path)
            #expect(diagnostic.userInfo[NSUnderlyingErrorKey] != nil)
        }
    }

    @Test func requiredManifestSymlinkOutsideCheckpointIsRejected() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let job = UUID(), item = UUID()
        let project = try await store.projectURL(jobID: job, itemID: item)
        _ = try fixture.writeNativeProject(at: project)
        let manifest = TaptionFCPXMLProjectWriter.manifestURL(for: project)
        let outside = fixture.root.appendingPathComponent("outside.json")
        try Data("external manifest".utf8).write(to: outside)
        try FileManager.default.removeItem(at: manifest)
        try FileManager.default.createSymbolicLink(at: manifest, withDestinationURL: outside)
        do {
            _ = try await store.captureProjectProofs(jobID: job, itemID: item)
            Issue.record("Required checkpoint files must stay inside the item.")
        } catch { #expect(error as? BatchCaptionQueueError == .invalidSnapshot) }
    }

    @Test func changedManifestInvalidatesCapturedProject() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let job = UUID(), item = UUID()
        let project = try await store.projectURL(jobID: job, itemID: item)
        _ = try fixture.writeNativeProject(at: project)
        let proofs = try await store.captureProjectProofs(jobID: job, itemID: item)
        #expect(try await store.validatesProject(proofs, jobID: job, itemID: item))
        try Data("mutated".utf8).write(to: TaptionFCPXMLProjectWriter.manifestURL(for: project))
        #expect(try await store.validatesProject(proofs, jobID: job, itemID: item) == false)
    }

    @Test func editableProjectCopyKeepsEditsWithoutMutatingCheckpointOrOutputs() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("owned"), displayName: "Interview.mov")
        let project = try await store.projectURL(jobID: job.id, itemID: item.id)
        let originalFiles = try fixture.writeNativeProject(at: project)
        item.projectProofs = try await store.captureProjectProofs(jobID: job.id, itemID: item.id)
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.srtProof = try await store.writeSRT("original subtitle", jobID: job.id, itemID: item.id)
        let editable = try await store.editableProjectURL(jobID: job.id, item: item)
        #expect(editable != project)
        for (relative, bytes) in originalFiles {
            #expect(try Data(contentsOf: editable.deletingLastPathComponent().appendingPathComponent(relative)) == bytes)
        }
        let edited = Data("edited foreground project".utf8)
        try edited.write(to: editable, options: .atomic)
        job.archivedItems = [item]
        try await store.save(job)
        let restored = try #require(try await store.restore())
        let archived = try #require(restored.archivedItems?.first)
        let reopened = try await store.editableProjectURL(jobID: job.id, item: archived)
        #expect(reopened == editable)
        #expect(try Data(contentsOf: reopened) == edited)
        #expect(try await store.validatesProject(item.projectProofs, jobID: job.id, itemID: item.id))
        #expect(try BatchCaptionQueueStore.proof(at: await store.srtURL(jobID: job.id, itemID: item.id)) == item.srtProof)
    }

    @Test func legacySchemaOneRestoresWithoutArchivedCardsAndRejectsDuplicateIDs() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var job = BatchCaptionQueueJob()
        let encoded = try JSONEncoder().encode(job)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy.removeValue(forKey: "archivedItems")
        let decoded = try JSONDecoder().decode(BatchCaptionQueueJob.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(decoded.archivedItems == nil)
        var item = BatchCaptionQueueItem(source: .photos("owned"), displayName: "A.mov")
        item.phase = .completed
        job.items = [item]
        job.archivedItems = [item]
        do {
            try await store.save(job)
            Issue.record("Visible and archived cards cannot share an item ID.")
        } catch { #expect(error as? BatchCaptionQueueError == .invalidSnapshot) }
    }

    @Test func settingsSnapshotRoundTripsAudioAndTranslationPreferencesWithoutStaleTracks() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)

        let sourceLanguage = SubtitleSourceLanguageProvenance(
            languageTag: "ko",
            origin: .recognitionMetadata
        )
        let sourceCue = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕하세요")
        let staleTrack = SubtitleTranslationTrack(
            sourceRevision: 42,
            sourceLanguage: sourceLanguage,
            targetLanguageTag: "en",
            providerID: .localLLM,
            outputStyle: .translationAndOriginal,
            isStale: true,
            cues: [SubtitleTranslationCue(
                sourceSegment: sourceCue,
                translatedText: "Hello",
                requestSucceeded: true,
                failureDetail: nil
            )]
        )
        var translation = SubtitleTranslationProjectState.initial
        translation.isEnabled = true
        translation.outputStyle = .translationAndOriginal
        translation.providerID = .localLLM
        translation.sourceLanguage = sourceLanguage
        translation.targetLanguageTags = ["en"]
        translation.tracks = [staleTrack]
        translation.activeTrackID = staleTrack.id

        let audioPipeline = AudioEnhancementPipelineSettings(
            webRTC: AudioEnhancementStageControls(
                enabled: true,
                noiseReductionLevel: 7,
                speechEnhancementLevel: 8
            ),
            clearVoice: AudioEnhancementStageControls(
                enabled: true,
                noiseReductionLevel: 4,
                speechEnhancementLevel: 6
            )
        )
        let settings = BatchCaptionQueueSettings(
            project: .default,
            audioPipeline: audioPipeline,
            applyAudioFilter: true,
            translation: translation
        )
        var job = BatchCaptionQueueJob()
        job.settings = settings
        try await store.save(job)

        let restored = try #require(try await store.restore())
        let restoredSettings = try #require(restored.settings)
        #expect(restoredSettings.project == settings.project)
        #expect(restoredSettings.audioPipeline == audioPipeline)
        #expect(restoredSettings.applyAudioFilter)
        #expect(restoredSettings.translation.isEnabled)
        #expect(restoredSettings.translation.outputStyle == .translationAndOriginal)
        #expect(restoredSettings.translation.providerID == .localLLM)
        #expect(restoredSettings.translation.targetLanguageTags == ["en"])
        #expect(restoredSettings.translation.sourceLanguage == nil)
        #expect(restoredSettings.translation.tracks.isEmpty)
        #expect(restoredSettings.translation.activeTrackID == nil)
    }

    @Test func interruptedRunningJobRestoresPausedWithProgressAndDeliveryReceipts() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let itemID = UUID()
        var item = BatchCaptionQueueItem(
            id: itemID,
            source: .photos("asset-123"),
            displayName: "Interview.mov"
        )
        item.phase = .exporting
        item.completedStages = [.vad, .autoCaption]
        item.outputNames = BatchCaptionQueueOutputNames(
            srtFilename: "Interview.srt",
            movieFilename: "Interview_자막.mov"
        )
        item.srtDelivered = true
        item.movieDelivered = false
        var job = BatchCaptionQueueJob()
        job.phase = .running
        job.resumeOnForeground = true
        job.elapsedSeconds = 91.5
        job.items = [item]
        try await store.save(job)

        let restored = try #require(try await store.restore())
        let restoredItem = try #require(restored.items.first)
        #expect(restored.phase == .paused)
        #expect(!restored.resumeOnForeground)
        #expect(restored.elapsedSeconds == 91.5)
        #expect(restoredItem.phase == .paused)
        #expect(restoredItem.completedStages == [.vad, .autoCaption])
        #expect(restoredItem.outputNames == item.outputNames)
        #expect(restoredItem.srtDelivered)
        #expect(!restoredItem.movieDelivered)
    }

    @Test(arguments: [BatchCaptionQueuePhase.paused, .stopped])
    func coldRestorationDisarmsForegroundResumeWithoutChangingResults(phase: BatchCaptionQueuePhase) async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var item = BatchCaptionQueueItem(source: .photos("pending"), displayName: "Interview.mov")
        item.phase = .paused
        item.completedStages = [.vad]
        item.settingsFingerprint = "retained-settings"
        item.artifactRevisionID = UUID()
        item.outputNames = BatchCaptionQueueOutputNames(srtFilename: "Interview (2).srt", movieFilename: "Interview_자막 (2).mov")
        item.srtDelivered = true
        var completed = BatchCaptionQueueItem(source: .photos("completed"), displayName: "Completed.mov")
        completed.phase = .completed
        completed.completedStages = [.vad, .autoCaption]
        completed.srtDelivered = true
        completed.movieDelivered = true
        var job = BatchCaptionQueueJob()
        job.phase = phase
        job.resumeOnForeground = true
        job.elapsedSeconds = 91.5
        job.items = [item]
        job.archivedItems = [completed]
        try await store.save(job)

        let restored = try #require(try await store.restore())
        #expect(!restored.resumeOnForeground)
        #expect(restored.phase == phase)
        #expect(restored.items == job.items)
        #expect(restored.archivedItems == job.archivedItems)
        #expect(restored.elapsedSeconds == job.elapsedSeconds)
    }

    @Test func saveRejectsDuplicateItemIdentifiers() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let duplicateID = UUID()
        var job = BatchCaptionQueueJob()
        job.items = [
            BatchCaptionQueueItem(id: duplicateID, source: .photos("one"), displayName: "one.mov"),
            BatchCaptionQueueItem(id: duplicateID, source: .photos("two"), displayName: "two.mov")
        ]

        do {
            try await store.save(job)
            Issue.record("Saving duplicate item identifiers should fail.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .invalidSnapshot)
        }
    }

    @Test func writeSRTStoresExactUTF8BytesAndHashesEmptyContent() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()

        let text = "1\n00:00:00,000 --> 00:00:01,000\n안녕하세요\n"
        let textProof = try await store.writeSRT(text, jobID: jobID, itemID: itemID)
        let srtURL = try await store.srtURL(jobID: jobID, itemID: itemID)
        let textData = Data(text.utf8)
        #expect(try Data(contentsOf: srtURL) == textData)
        #expect(textProof == BatchCaptionQueueFileProof(
            byteCount: Int64(textData.count),
            sha256: SHA256.hash(data: textData).map { String(format: "%02x", $0) }.joined()
        ))

        let emptyProof = try await store.writeSRT("", jobID: jobID, itemID: itemID)
        #expect(try Data(contentsOf: srtURL).isEmpty)
        #expect(emptyProof.byteCount == 0)
        #expect(emptyProof.sha256 == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    @Test func corruptedArtifactFailsProofValidation() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()
        let proof = try await store.writeSRT("original bytes", jobID: jobID, itemID: itemID)
        let srtURL = try await store.srtURL(jobID: jobID, itemID: itemID)

        #expect(await store.validates(proof, at: srtURL))
        try Data("corrupted bytes".utf8).write(to: srtURL, options: .atomic)
        #expect(!(await store.validates(proof, at: srtURL)))
    }

    @Test func externalDeliveryNeverReplacesUnrelatedFileAndAdoptsExactBytesIdempotently() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let sourceURL = fixture.root.appendingPathComponent("owned.srt")
        let sourceBytes = Data("job-owned bytes".utf8)
        try sourceBytes.write(to: sourceURL)
        let proof = try BatchCaptionQueueStore.proof(at: sourceURL)

        let adoptedURL = fixture.root.appendingPathComponent("adopted.srt")
        try sourceBytes.write(to: adoptedURL)
        try await store.deliverFile(from: sourceURL, to: adoptedURL, proof: proof)
        try await store.deliverFile(from: sourceURL, to: adoptedURL, proof: proof)
        #expect(try Data(contentsOf: adoptedURL) == sourceBytes)

        let unrelatedURL = fixture.root.appendingPathComponent("unrelated.srt")
        let unrelatedBytes = Data("someone else's file".utf8)
        try unrelatedBytes.write(to: unrelatedURL)
        do {
            try await store.deliverFile(from: sourceURL, to: unrelatedURL, proof: proof)
            Issue.record("An unrelated same-name file should be rejected.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .outputCollision)
        }
        #expect(try Data(contentsOf: unrelatedURL) == unrelatedBytes)
    }

    @Test func retainedMovieIsAnIndependentPrivateCopyWithAValidProof() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let sourceURL = fixture.root.appendingPathComponent("rendered.mov")
        let sourceBytes = Data([0x00, 0x01, 0x02, 0xFE, 0xFF])
        try sourceBytes.write(to: sourceURL)
        let jobID = UUID()
        let itemID = UUID()

        let proof = try await store.retainMovie(from: sourceURL, jobID: jobID, itemID: itemID)
        let retainedURL = try await store.movieURL(jobID: jobID, itemID: itemID)
        #expect(retainedURL != sourceURL)
        #expect(retainedURL.path.contains(jobID.uuidString))
        #expect(try Data(contentsOf: retainedURL) == sourceBytes)
        #expect(await store.validates(proof, at: retainedURL))

        try Data([0x09]).write(to: sourceURL, options: .atomic)
        #expect(try Data(contentsOf: retainedURL) == sourceBytes)
        #expect(await store.validates(proof, at: retainedURL))
    }

    @Test func restoreRejectsInvalidCurrentIdentifierAndUnsupportedSchema() async throws {
        let invalidIdentifierFixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: invalidIdentifierFixture.root) }
        try Data("not-a-uuid".utf8).write(
            to: invalidIdentifierFixture.root.appendingPathComponent("current.txt")
        )
        let invalidIdentifierStore = BatchCaptionQueueStore(rootURL: invalidIdentifierFixture.root)
        do {
            _ = try await invalidIdentifierStore.restore()
            Issue.record("A malformed current job identifier should be rejected.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .invalidSnapshot)
        }

        let invalidSchemaFixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: invalidSchemaFixture.root) }
        let jobID = UUID()
        let jobDirectory = invalidSchemaFixture.root.appendingPathComponent(jobID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: jobDirectory, withIntermediateDirectories: true)
        var snapshot = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(BatchCaptionQueueJob())) as? [String: Any]
        )
        snapshot["schema"] = BatchCaptionQueueJob.schemaVersion + 1
        try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
            .write(to: jobDirectory.appendingPathComponent("queue.json"))
        try Data(jobID.uuidString.utf8).write(
            to: invalidSchemaFixture.root.appendingPathComponent("current.txt")
        )
        let invalidSchemaStore = BatchCaptionQueueStore(rootURL: invalidSchemaFixture.root)
        do {
            _ = try await invalidSchemaStore.restore()
            Issue.record("An unsupported queue schema should be rejected.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .invalidSnapshot)
        }
    }

    @Test func nativeProjectProofsHashFCPXMLManifestAndOwnedAssets() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()
        let projectURL = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: projectURL)

        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        let expectedProofs = files.mapValues { bytes in
            BatchCaptionQueueFileProof(
                byteCount: Int64(bytes.count),
                sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            )
        }
        #expect(proofs == expectedProofs)
        let isValid = try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)
        #expect(isValid)

        var item = BatchCaptionQueueItem(id: itemID, source: .photos("project-source"), displayName: "Interview.mov")
        item.hasProjectSnapshot = true
        item.projectProofs = proofs
        var job = BatchCaptionQueueJob(id: jobID)
        job.items = [item]
        try await store.save(job)
        let restoredJob = try await store.restore()
        let restored = try #require(restoredJob)
        let restoredItem = try #require(restored.items.first)
        #expect(restoredItem.hasProjectSnapshot)
        #expect(restoredItem.projectProofs == expectedProofs)
        let restoredIsValid = try await store.validatesProject(
            restoredItem.projectProofs, jobID: restored.id, itemID: restoredItem.id
        )
        #expect(restoredIsValid)
    }

    @Test func nativeProjectProofsRejectMissingRequiredProjectOrManifest() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()
        let projectURL = try await store.projectURL(jobID: jobID, itemID: itemID)
        _ = try fixture.writeNativeProject(at: projectURL)
        let complete = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        for required in ["project.fcpxml", "project.assets/manifest.json"] {
            var incomplete = complete
            incomplete.removeValue(forKey: required)
            let valid = try await store.validatesProject(incomplete, jobID: jobID, itemID: itemID)
            #expect(!valid, "A partial proof set must not authorize completed-stage reuse")
        }
    }

    @Test func nativeProjectProofsExcludePosterCacheChanges() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()
        let projectURL = try await store.projectURL(jobID: jobID, itemID: itemID)
        _ = try fixture.writeNativeProject(at: projectURL)
        let assets = projectURL.deletingLastPathComponent().appendingPathComponent("project.assets")
        let posterURL = assets.appendingPathComponent("home-poster.jpg")
        try Data("first poster".utf8).write(to: posterURL)
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)

        try Data("replacement poster".utf8).write(to: posterURL, options: .atomic)
        try Data("new poster cache".utf8).write(to: assets.appendingPathComponent("home-poster-dark.jpg"))
        let recaptured = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        let isValid = try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)
        #expect(!proofs.keys.contains { URL(fileURLWithPath: $0).lastPathComponent.hasPrefix("home-poster") })
        #expect(recaptured == proofs)
        #expect(isValid)
    }

    @Test func nativeProjectProofsRejectSameSizeCorruptionOfEveryOwnedFile() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()
        let projectURL = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: projectURL)
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)

        for relative in files.keys.sorted() {
            let original = try #require(files[relative])
            var corrupted = original
            corrupted[corrupted.startIndex] ^= 0x01
            #expect(corrupted.count == original.count)
            let url = projectURL.deletingLastPathComponent().appendingPathComponent(relative)
            try corrupted.write(to: url, options: .atomic)
            let corruptedIsValid = try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)
            #expect(!corruptedIsValid, "Changed owned file must invalidate the project: \(relative)")

            try original.write(to: url, options: .atomic)
            let restoredIsValid = try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)
            #expect(restoredIsValid)
        }
    }

    @Test func photosReceiptJournalSurvivesStoreRecreationBeforeQueueDeliveryCommit() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        var item = BatchCaptionQueueItem(source: .photos("source-asset"), displayName: "Interview.mov")
        item.phase = .saving
        item.photosDeliveryAttempted = true
        var job = BatchCaptionQueueJob()
        job.phase = .running
        job.items = [item]
        try await store.save(job)
        let identifier = "saved-asset/L0/001"
        try await store.recordPhotosReceipt(identifier, jobID: job.id, itemID: item.id)

        let reopenedStore = BatchCaptionQueueStore(rootURL: fixture.root)
        let receipt = try await reopenedStore.photosReceipt(jobID: job.id, itemID: item.id)
        let restoredJob = try await reopenedStore.restore()
        let restored = try #require(restoredJob)
        let restoredItem = try #require(restored.items.first)
        #expect(receipt == identifier)
        #expect(restoredItem.phase == .paused)
        #expect(restoredItem.photosDeliveryAttempted)
        #expect(!restoredItem.movieDelivered)
        #expect(restoredItem.photosAssetIdentifier == nil)
        let directory = try await reopenedStore.itemDirectory(jobID: job.id, itemID: item.id)
        let journal = try String(contentsOf: directory.appendingPathComponent("photos-receipt.txt"), encoding: .utf8)
        #expect(journal == identifier)
    }

    @Test func emptyPhotosReceiptFailsWithoutCreatingOrReplacingJournal() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID()
        let itemID = UUID()

        do {
            try await store.recordPhotosReceipt("", jobID: jobID, itemID: itemID)
            Issue.record("An empty Photos receipt must be rejected.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .ambiguousDelivery)
        }
        let absentReceipt = try await store.photosReceipt(jobID: jobID, itemID: itemID)
        #expect(absentReceipt == nil)

        try await store.recordPhotosReceipt("confirmed-asset", jobID: jobID, itemID: itemID)
        do {
            try await store.recordPhotosReceipt("", jobID: jobID, itemID: itemID)
            Issue.record("An empty receipt must not replace a confirmed Photos asset.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .ambiguousDelivery)
        }
        let preservedReceipt = try await store.photosReceipt(jobID: jobID, itemID: itemID)
        #expect(preservedReceipt == "confirmed-asset")
    }

    @Test func nativeProofRelativePathsMatchAliasRootsAndRejectEscapingFiles() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let directory = fixture.root.appendingPathComponent("canonical-project-owner", isDirectory: true)
        let alias = fixture.root.appendingPathComponent("alias", isDirectory: true)
        let file = directory.appendingPathComponent("project.assets/manifest.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: file)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: directory)
        #expect(try BatchCaptionQueueStore.relativeProjectPath(file: file, directory: alias)
            == "project.assets/manifest.json")
        #expect(try BatchCaptionQueueStore.relativeProjectPath(
            file: alias.appendingPathComponent("project.assets/manifest.json"), directory: directory)
            == "project.assets/manifest.json")
        do {
            _ = try BatchCaptionQueueStore.relativeProjectPath(
                file: fixture.root.appendingPathComponent("outside.json"), directory: alias)
            Issue.record("A native proof must remain inside its canonical item directory.")
        } catch {
            #expect(error as? BatchCaptionQueueError == .invalidSnapshot)
        }
    }

    @Test func nativeProjectProofCaptureAndValidationAcceptAnAliasedStoreRoot() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let root = fixture.root.appendingPathComponent("canonical-owner", isDirectory: true)
        let alias = fixture.root.appendingPathComponent("alias", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: root)
        let store = BatchCaptionQueueStore(rootURL: alias)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: project)
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        #expect(Set(proofs.keys) == Set(files.keys))
        #expect(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID))
    }

    @Test func nativeProjectProofsExcludeOnlyOwnedAtomicWaveformStagingFiles() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: project)
        let assets = project.deletingLastPathComponent().appendingPathComponent("project.assets")
        let names = ["waveform-peaks.tpwpeak", "waveform-peaks.manifest.json",
                     "waveform-source-peaks-fixture.tpwpeak", "waveform-source-peaks-fixture.manifest.json"]
        var transient = [URL]()
        for name in names {
            try Data("durable waveform".utf8).write(to: assets.appendingPathComponent(name))
            for marker in [".tmp-", ".backup-"] {
                let url = assets.appendingPathComponent(name + marker + UUID().uuidString)
                try Data("transient waveform writer data".utf8).write(to: url)
                transient.append(url)
            }
        }
        let ordinary = "analysis.tmp-" + UUID().uuidString
        try Data("durable unrelated file".utf8).write(to: assets.appendingPathComponent(ordinary))
        let invalidSuffix = "waveform-peaks.tpwpeak.tmp-not-a-uuid"
        try Data("durable non-staging file".utf8).write(to: assets.appendingPathComponent(invalidSuffix))
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        let expected = Set(files.keys).union((names + [ordinary, invalidSuffix]).map { "project.assets/" + $0 })
        #expect(Set(proofs.keys) == expected)
        for url in transient { try FileManager.default.removeItem(at: url) }
        #expect(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID))
        try Data("changed durable waveform".utf8).write(to: assets.appendingPathComponent(names[0]))
        #expect(!(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)))
    }

    @Test func legacyTransientProofsDoNotInvalidateAnIntactNativeCheckpoint() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        _ = try fixture.writeNativeProject(at: project)
        var proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        let transient = "project.assets/waveform-source-peaks-fixture.tpwpeak.tmp-" + UUID().uuidString
        let url = project.deletingLastPathComponent().appendingPathComponent(transient)
        try Data("old staging bytes".utf8).write(to: url)
        proofs[transient] = try BatchCaptionQueueStore.proof(at: url)
        try FileManager.default.removeItem(at: url)
        #expect(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID))
        try FileManager.default.removeItem(at: project.deletingLastPathComponent()
            .appendingPathComponent("project.assets/analysis/vad.json"))
        #expect(!(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)))
    }

    @Test func nativeStagingFilterIgnoresDirectoryURLHintsAndKeepsNestedAssets() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let project = fixture.root.appendingPathComponent("project.fcpxml")
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        let name = "waveform-source-peaks-fixture.tpwpeak.tmp-" + UUID().uuidString
        let stage = assets.appendingPathComponent(name)
        #expect(stage.deletingLastPathComponent().standardizedFileURL.path == assets.standardizedFileURL.path)
        #expect(BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(stage, assets: assets))
        let directoryHint = URL(fileURLWithPath: assets.path, isDirectory: true)
        #expect(BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(stage, assets: directoryHint))
        #expect(!BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(
            assets.appendingPathComponent("nested/" + name), assets: assets))
        #expect(!BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(
            fixture.root.appendingPathComponent(name), assets: assets))
    }

    @Test func nativeProjectProofsExcludeOnlyOwnedSubtitleStructureStaging() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: project)
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        let name = AISSProjectSourceSubtitleStructureMarker.filename
        let transientName = name + ".tmp-" + UUID().uuidString
        let stage = assets.appendingPathComponent(transientName)
        let durableNames = [name, name + ".tmp-invalid", name + ".backup-" + UUID().uuidString]
        for filename in durableNames + [transientName] {
            try Data("owned test bytes".utf8).write(to: assets.appendingPathComponent(filename))
        }
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        #expect(Set(proofs.keys) == Set(files.keys).union(durableNames.map { "project.assets/" + $0 }))
        var legacy = proofs
        legacy["project.assets/" + transientName] = try BatchCaptionQueueStore.proof(at: stage)
        try FileManager.default.removeItem(at: stage)
        #expect(try await store.validatesProject(legacy, jobID: jobID, itemID: itemID))
        try Data("changed durable marker".utf8).write(to: assets.appendingPathComponent(name))
        #expect(!(try await store.validatesProject(proofs, jobID: jobID, itemID: itemID)))
    }

    @Test func nativeProjectProofsIgnoreOwnedSourceSubtitleStagingAcrossCaptureAndEditableCopy() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let store = BatchCaptionQueueStore(rootURL: fixture.root)
        let jobID = UUID(), itemID = UUID()
        let project = try await store.projectURL(jobID: jobID, itemID: itemID)
        let files = try fixture.writeNativeProject(at: project)
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        let digest = "98b53e9a60c0a2e9"
        let durable = "source-subtitle-overlay-\(digest).json"
        let names = [
            "source-subtitles-\(digest).json.tmp-\(UUID().uuidString)",
            "source-subtitles-\(digest).manifest.json.tmp-\(UUID().uuidString)",
            "source-subtitle-overlay-\(digest).json.tmp-\(UUID().uuidString)",
            "source-subtitle-overlay-\(digest).manifest.json.tmp-\(UUID().uuidString)",
        ]
        let invalid = "source-subtitle-overlay-not-a-digest.json.tmp-\(UUID().uuidString)"
        for name in names + [invalid, durable] {
            try Data(name.utf8).write(to: assets.appendingPathComponent(name))
        }
        for name in names {
            #expect(BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(
                assets.appendingPathComponent(name), assets: assets))
        }
        #expect(!BatchCaptionQueueProjectProofs.isOwnedAtomicProjectStagingFile(
            assets.appendingPathComponent(invalid), assets: assets))
        let proofs = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
        #expect(Set(proofs.keys) == Set(files.keys).union([
            "project.assets/" + invalid, "project.assets/" + durable
        ]))
        var legacy = proofs
        let transient = assets.appendingPathComponent(names[2])
        legacy["project.assets/" + names[2]] = try BatchCaptionQueueStore.proof(at: transient)
        for name in names { try FileManager.default.removeItem(at: assets.appendingPathComponent(name)) }
        #expect(try await store.validatesProject(legacy, jobID: jobID, itemID: itemID))
        var item = BatchCaptionQueueItem(id: itemID, source: .photos("owned"), displayName: "Interview.mov")
        item.projectProofs = legacy
        item.hasProjectSnapshot = true
        item.phase = .completed
        item.srtProof = try await store.writeSRT("original subtitle", jobID: jobID, itemID: itemID)
        let editable = try await store.editableProjectURL(jobID: jobID, item: item)
        #expect(try Data(contentsOf: editable.deletingLastPathComponent()
            .appendingPathComponent("project.assets/" + durable)) == Data(durable.utf8))
        #expect(!FileManager.default.fileExists(atPath: editable.deletingLastPathComponent()
            .appendingPathComponent("project.assets/" + names[2]).path))
    }

    private struct Fixture {
        let root: URL

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("batch-caption-store-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        func writeNativeProject(at projectURL: URL) throws -> [String: Data] {
            let files = [
                "project.fcpxml": Data("<fcpxml version=\"1.10\"><resources/></fcpxml>".utf8),
                "project.assets/manifest.json": Data("{\"schema\":1,\"assets\":[\"tracks/captions.srt\",\"analysis/vad.json\"]}".utf8),
                "project.assets/tracks/captions.srt": Data("1\n00:00:00,000 --> 00:00:01,000\nOwned caption\n".utf8),
                "project.assets/analysis/vad.json": Data("{\"speechFrames\":[12,27]}".utf8),
            ]
            let directory = projectURL.deletingLastPathComponent()
            for (relative, bytes) in files {
                let url = directory.appendingPathComponent(relative)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try bytes.write(to: url, options: .atomic)
            }
            return files
        }
    }
}
