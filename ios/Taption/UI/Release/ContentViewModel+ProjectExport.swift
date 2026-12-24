import FinalierProjectFormatKit
import Foundation

// MARK: - "프로젝트" menu → 프로젝트 내보내기 popup (owner 2026-07-21)
//
// One popup exposes the native project and both third-party exports:
//   • FINALiER project (`.finalier` package)  [Export]
//   • 루마퓨전 프로젝트로 내보내기  [출력]
//   • 파이널컷 프로젝트로 내보내기  [출력]  + 영상 제외(기본 ON) + 맥북/아이패드(기본 아이패드)
//
// Final Cut maps the two controls onto the existing FCPXML video modes; Luma just
// reuses the existing "new project" export (moved into this menu, behavior
// unchanged).
extension ContentViewModel {
    /// 영상 제외 체크 → .excludeVideo. 아니면 맥북/아이패드 토글로 .macbook / .ipad.
    var resolvedFCPExportVideoMode: FinalCutProjectExportVideoMode {
        if fcpExportExcludeVideo {
            return .excludeVideo
        }
        return fcpExportTargetIsMacbook ? .macbook : .ipad
    }

    func presentProjectExportPopup() {
        FinalierAnalytics.screen(.export)
        isProjectExportPopupPresented = true
    }

    func dismissProjectExportPopup() {
        isProjectExportPopupPresented = false
    }

    /// Saves the latest editor state, snapshots the project package itself (one
    /// generation, independent identity), then lets Files copy that package.
    /// There is no separate transfer format. Export never exposes or moves the
    /// live managed package.
    func exportCurrentTaptionProject() {
        isProjectExportPopupPresented = false
        guard taptionProjectExportTask == nil else { return }
        clearPreparedTaptionProjectExport(removeFiles: true)
        statusMessage = AppUIStrings.taptionProjectExportPreparingMessage

        taptionProjectExportTask = Task { [weak self] in
            guard let self else { return }
            let lease = ContinuedAnalysisTaskCoordinator.shared.begin(
                components: [.videoExport],
                requiresGPU: false
            )
            var succeeded = false
            defer {
                ContinuedAnalysisTaskCoordinator.shared.finish(
                    .videoExport,
                    success: succeeded,
                    lease: lease
                )
            }
            guard await self.saveCurrentProjectAsFCPXMLForSaveAction(
                reason: "native_project_export"
            ), let projectURL = self.loadedAISSProjectURL else {
                // Without this the status line stayed on "Preparing Taption
                // project..." forever: neither the save helper nor this guard
                // reported anything, so a failed export looked like one that
                // was still running.
                self.taptionProjectExportTask = nil
                self.statusMessage = AppUIStrings.taptionProjectExportFailed(
                    AppUIStrings.localProjectSaveFailed("native_project_export")
                )
                self.logAutomation(
                    "taption_project_export_prepared",
                    fields: [
                        "status": .string("error"),
                        "reason": .string("project_save_failed")
                    ]
                )
                return
            }

            do {
                let prepared = try await Self.runCancelableTaptionProjectExportWorker {
                    try FinalierProjectStore.makeShareSnapshot(of: projectURL)
                }
                guard !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: prepared.temporaryDirectoryURL)
                    self.taptionProjectExportTask = nil
                    return
                }
                self.taptionProjectExportPreparedDirectoryURL = prepared.temporaryDirectoryURL
                self.taptionProjectExportPreparedURL = prepared.packageURL
                self.isTaptionProjectExportPickerPresented = true
                succeeded = true
                self.statusMessage = AppUIStrings.taptionProjectExportReadyMessage(
                    prepared.packageURL.lastPathComponent
                )
                self.logAutomation(
                    "taption_project_export_prepared",
                    fields: [
                        "status": .string("ok"),
                        "file": .string(
                            AutomationLogger.pathTail(prepared.packageURL)
                        )
                    ]
                )
            } catch is CancellationError {
                self.clearPreparedTaptionProjectExport(removeFiles: true)
                self.logAutomation(
                    "taption_project_export_prepared",
                    fields: ["status": .string("cancelled")]
                )
            } catch {
                self.clearPreparedTaptionProjectExport(removeFiles: true)
                self.statusMessage = AppUIStrings.taptionProjectExportFailed(
                    error.localizedDescription
                )
                self.logAutomation(
                    "taption_project_export_prepared",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
            self.taptionProjectExportTask = nil
        }
    }

    /// Couples the UI task lifetime to the detached archive worker. Cancelling
    /// the editor session therefore reaches `Task.checkCancellation()` inside
    /// the streaming archive writer, whose error path removes its temporary
    /// export directory before returning.
    nonisolated static func runCancelableTaptionProjectExportWorker<T: Sendable>(
        _ operation: @escaping @Sendable () throws -> T
    ) async throws -> T {
        let worker = Task.detached(priority: .userInitiated, operation: operation)
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    func handleTaptionProjectExportPickerCompletion(_ result: Result<URL, Error>) {
        isTaptionProjectExportPickerPresented = false
        switch result {
        case .success(let url):
            statusMessage = AppUIStrings.taptionProjectExportCompletedMessage(
                url.lastPathComponent
            )
            logAutomation(
                "taption_project_export_completed",
                fields: [
                    "status": .string("ok"),
                    "file": .string(AutomationLogger.pathTail(url))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain,
               nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.taptionProjectExportCancelledMessage
                logAutomation(
                    "taption_project_export_completed",
                    fields: ["status": .string("cancelled")]
                )
            } else {
                statusMessage = AppUIStrings.taptionProjectExportFailed(
                    error.localizedDescription
                )
                logAutomation(
                    "taption_project_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
        clearPreparedTaptionProjectExport(removeFiles: true)
    }

    func clearPreparedTaptionProjectExport(removeFiles: Bool) {
        if removeFiles, let taptionProjectExportPreparedDirectoryURL {
            try? FileManager.default.removeItem(at: taptionProjectExportPreparedDirectoryURL)
        }
        taptionProjectExportPreparedDirectoryURL = nil
        taptionProjectExportPreparedURL = nil
        isTaptionProjectExportPickerPresented = false
    }

    /// 파이널컷 프로젝트로 내보내기 "출력".
    func exportProjectAsFinalCut() {
        let mode = resolvedFCPExportVideoMode
        isProjectExportPopupPresented = false
        // Defer to the next runloop so the popup overlay finishes dismissing before
        // the export flow presents its picker — SwiftUI drops a presentation that
        // starts in the same cycle as the overlay teardown (owner: "출력 눌러도
        // 반응 없음").
        DispatchQueue.main.async { [weak self] in
            if mode == .macbook {
                self?.requestFinalCutBundleExport()
            } else {
                self?.requestFCPXMLExport(videoMode: mode)
            }
        }
    }

    /// 루마퓨전 프로젝트로 내보내기 "출력".
    func exportProjectAsLuma() {
        isProjectExportPopupPresented = false
        DispatchQueue.main.async { [weak self] in
            self?.requestLumaExport(action: .newProject)
        }
    }
}
