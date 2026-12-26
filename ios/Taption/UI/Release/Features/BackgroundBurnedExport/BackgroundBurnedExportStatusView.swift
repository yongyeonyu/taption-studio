import SwiftUI
import TaptionVideoOutputKit

struct BackgroundBurnedExportStatusView: View {
    @ObservedObject var coordinator: BackgroundBurnedExportCoordinator
    let isCurrentProjectLocked: Bool
    let onSwitchProjects: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var isDeleteResultConfirmationPresented = false

    private var showsCenteredCard: Bool {
        isCurrentProjectLocked && !coordinator.isMinimizedToBackgroundChip
    }

    var body: some View {
        Group {
            if coordinator.isPreparingSnapshot {
                if showsCenteredCard {
                    centeredStatusCard(
                        title: text(coordinator.isStopping
                            ? AppUIStrings.backgroundBurnedExportStoppingMessage
                            : AppUIStrings.backgroundBurnedExportStatePreparing),
                        progress: nil
                    )
                } else {
                    Button {
                        coordinator.isDetailPresented = true
                    } label: {
                        compactChip(
                            title: text(coordinator.isStopping
                                ? AppUIStrings.backgroundBurnedExportStoppingMessage
                                : AppUIStrings.backgroundBurnedExportStatePreparing),
                            progress: nil
                        )
                    }
                    .buttonStyle(.plain)
                }
            } else if let job = coordinator.job, coordinator.showsStatusChip {
                let chipProgress = Double(job.displayPercent) / 100
                let accessibilitySummary = text(AppUIStrings.backgroundBurnedExportProgressAccessibilityLabelTemplate)
                    .replacingOccurrences(of: "{value1}", with: job.snapshot.projectDisplayName)
                    .replacingOccurrences(of: "{value2}", with: String(job.displayPercent))
                if showsCenteredCard {
                    centeredStatusCard(
                        title: phaseTitle(job.phase),
                        progress: chipProgress
                    )
                    .accessibilityLabel(accessibilitySummary)
                } else {
                    Button {
                        coordinator.isDetailPresented = true
                    } label: {
                        compactChip(
                            title: phaseTitle(job.phase),
                            progress: chipProgress
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilitySummary)
                }
            }
        }
        .onChange(of: logMessage, initial: true) { _, message in
            if let message { EditorStatusEventCenter.post(message) }
        }
        .alert(text(AppUIStrings.backgroundBurnedExportStateCompleted),
               isPresented: receiptPresented(inDetail: false)) {
            receiptButton
        } message: { Text(text(coordinator.savedVideoMessage ?? "")) }
        .sheet(isPresented: $coordinator.isDetailPresented) {
            detailSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .alert(text(AppUIStrings.backgroundBurnedExportStateCompleted),
                       isPresented: receiptPresented(inDetail: true)) {
                    receiptButton
                } message: { Text(text(coordinator.savedVideoMessage ?? "")) }
        }
        .alert(
            text(AppUIStrings.backgroundBurnedExportUnsavedResultTitle),
            isPresented: $coordinator.isUnsavedResultPromptPresented
        ) {
            if coordinator.unsavedResultCanSaveToPhotos {
                Button(text(AppUIStrings.backgroundBurnedExportSaveToPhotosTitle)) {
                    resolveUnsavedResult(.saveToPhotos)
                }
                .accessibilityIdentifier("button.background_export.unsaved_result.save_to_photos")
            }
            Button(text(AppUIStrings.backgroundBurnedExportDeleteResultTitle), role: .destructive) {
                resolveUnsavedResult(.delete)
            }
            .accessibilityIdentifier("button.background_export.unsaved_result.delete")
            Button(text(AppUIStrings.commonCancelTitle), role: .cancel) {
                resolveUnsavedResult(.cancel)
            }
            .accessibilityIdentifier("button.background_export.unsaved_result.cancel")
        } message: {
            Text(text(coordinator.unsavedResultCanSaveToPhotos
                ? AppUIStrings.backgroundBurnedExportUnsavedResultMessage
                : AppUIStrings.backgroundBurnedExportUnsavedResultFilesOnlyMessage))
        }
    }

    private func receiptPresented(inDetail: Bool) -> Binding<Bool> {
        Binding(get: {
            coordinator.savedVideoMessage != nil && coordinator.isDetailPresented == inDetail
                && !coordinator.isUnsavedResultPromptPresented
        }, set: { _ in }) // Only explicit confirmation clears the receipt.
    }

    private var receiptButton: some View {
        Button(text(AppUIStrings.commonOKTitle)) { coordinator.acknowledgeSavedVideo() }
    }

    private var logMessage: String? {
        if let receipt = coordinator.savedVideoMessage { return receipt }
        guard isCurrentProjectLocked else { return nil }
        if coordinator.isStopping { return text(AppUIStrings.backgroundBurnedExportStoppingMessage) }
        if coordinator.isPreparingSnapshot { return text(AppUIStrings.backgroundBurnedExportStatePreparing) }
        guard let job = coordinator.job else { return nil }
        let title = phaseTitle(job.phase)
        if let error = job.lastError, !error.isEmpty,
           job.phase == .failed || job.phase == .needsUserAction || job.phase == .recoveryRequired {
            return title + " · " + text(error)
        }
        return title + " " + String(job.displayPercent) + "%"
    }

    private func resolveUnsavedResult(_ choice: BackgroundBurnedExportUnsavedResultChoice) {
        let coordinator = coordinator
        Task { await coordinator.resolveUnsavedResult(choice) }
    }

    private var detailSheet: some View {
        let palette = editorInterfaceSettings.palette
        return NavigationStack {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                if coordinator.isPreparingSnapshot {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        ProgressView()
                            .tint(palette.accentPrimaryStroke)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(text(coordinator.isStopping
                                ? AppUIStrings.backgroundBurnedExportStoppingMessage
                                : AppUIStrings.backgroundBurnedExportStatePreparing))
                                .foregroundStyle(palette.primaryText)
                                .font(Self.titleFont)
                            Text(coordinator.preparingProjectDisplayName ?? "")
                                .foregroundStyle(palette.mutedText)
                                .font(Self.bodyFont)
                        }
                    }
                    SettingsPopupFooterActionButton(
                        title: text(AppUIStrings.backgroundBurnedExportCancelTitle),
                        accessibilityID: "button.background_export.cancel_preparing",
                        isProminent: false
                    ) {
                        coordinator.cancelSnapshotPreparation()
                    }
                }

                if let job = coordinator.job {
                    Text(job.snapshot.projectDisplayName)
                        .font(Self.titleFont)
                        .foregroundStyle(palette.primaryText)

                    HStack {
                        Text(coordinator.isStopping
                            ? text(AppUIStrings.backgroundBurnedExportStoppingMessage)
                            : phaseTitle(job.phase))
                        Spacer()
                        Text("\(job.displayPercent)%")
                            .monospacedDigit()
                    }
                    .font(Self.bodyFont)
                    .foregroundStyle(palette.secondaryText)

                    ProgressView(value: job.progress, total: 1)
                        .tint(palette.accentPrimaryStroke)

                    if let lastError = job.lastError, !lastError.isEmpty {
                        // Recorded as catalog source copy; localized here.
                        Text(text(lastError))
                            .font(Self.metadataFont)
                            .foregroundStyle(palette.secondaryText)
                    }

                    if let loudnessOutcome = loudnessOutcomeMessage(for: job) {
                        Text(text(loudnessOutcome))
                            .font(Self.metadataFont)
                            .foregroundStyle(palette.secondaryText)
                    }

                    if isCurrentProjectLocked {
                        Text(text(AppUIStrings.backgroundBurnedExportProjectLockedMessage))
                            .font(Self.metadataFont)
                            .foregroundStyle(palette.mutedText)
                        SettingsPopupFooterActionButton(
                            title: text(AppUIStrings.backgroundBurnedExportHomeTitle),
                            accessibilityID: "button.background_export.home",
                            isProminent: false,
                            action: onSwitchProjects
                        )
                    }

                    controls(for: job)
                    if let resultURL = coordinator.resultURL {
                        // The system share control stays; only its label wears the
                        // shared footer button family.
                        ShareLink(item: resultURL) {
                            Label(
                                text(AppUIStrings.backgroundBurnedExportShareResultTitle),
                                systemImage: "square.and.arrow.up"
                            )
                            .font(TaptionButtonFamily.listRowAction.metrics.font())
                            .foregroundStyle(palette.chromeInk(0.8))
                            .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
                            .padding(
                                .horizontal,
                                TaptionButtonFamily.listRowAction.metrics.horizontalPadding
                            )
                            .background(palette.subtleControlFill)
                            .taptionSoftControlChrome(border: palette.chromeOutline(0.14))
                        }
                        .buttonStyle(.plain)
                        .taptionButtonFamilyHitTarget(.touchWidgetAction)
                        .accessibilityIdentifier("button.background_export.share")
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(TaptionDesignMetrics.standardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.popupBackground)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(text(AppUIStrings.chapterExportCloseTitle)) {
                        coordinator.isDetailPresented = false
                    }
                    .font(Self.buttonFont)
                    .foregroundStyle(palette.primaryText)
                }
            }
        }
    }

    @ViewBuilder
    private func controls(for job: BackgroundBurnedExportJob) -> some View {
        switch job.phase {
        case .paused, .recoveryRequired, .failed:
            actionRow {
                footerButton(
                    AppUIStrings.backgroundBurnedExportResumeTitle,
                    id: "resume", isProminent: true
                ) { Task { await coordinator.resume(jobID: job.snapshot.jobID) } }
                footerButton(
                    AppUIStrings.backgroundBurnedExportCancelTitle,
                    id: "cancel", isProminent: false
                ) { Task { await coordinator.cancel(jobID: job.snapshot.jobID) } }
            }
        case .needsUserAction:
            actionRow {
                if job.snapshot.outputFormat == .mp4 || job.snapshot.outputFormat == .mov {
                    footerButton(
                        AppUIStrings.backgroundBurnedExportSaveToPhotosTitle,
                        id: "save_to_photos", isProminent: true
                    ) {
                        Task {
                            await coordinator.confirmDelivery(
                                jobID: job.snapshot.jobID,
                                saveToPhotos: true
                            )
                        }
                    }
                }
                footerButton(
                    AppUIStrings.backgroundBurnedExportKeepInAppTitle,
                    id: "keep_in_app", isProminent: false
                ) {
                    Task {
                        await coordinator.confirmDelivery(
                            jobID: job.snapshot.jobID,
                            saveToPhotos: false
                        )
                    }
                }
            }
        case .preparing, .renderingVideo, .processingAudio, .assembling:
            actionRow {
                if !coordinator.isMinimizedToBackgroundChip {
                    footerButton(
                        AppUIStrings.backgroundBurnedExportContinueInBackgroundTitle,
                        id: "minimize_background_detail", isProminent: false
                    ) { coordinator.minimizeToBackgroundChip() }
                }
                footerButton(
                    AppUIStrings.backgroundBurnedExportPauseTitle,
                    id: "pause", isProminent: false
                ) { Task { await coordinator.pause(jobID: job.snapshot.jobID) } }
                footerButton(
                    AppUIStrings.backgroundBurnedExportCancelTitle,
                    id: "cancel", isProminent: false
                ) { Task { await coordinator.cancel(jobID: job.snapshot.jobID) } }
            }
        case .delivering:
            actionRow {
                footerButton(
                    AppUIStrings.backgroundBurnedExportCancelTitle,
                    id: "cancel_delivering", isProminent: false
                ) { Task { await coordinator.cancel(jobID: job.snapshot.jobID) } }
            }
        case .completed:
            actionRow {
                footerButton(
                    AppUIStrings.backgroundBurnedExportDeleteResultTitle,
                    id: "delete_result", isProminent: false
                ) { isDeleteResultConfirmationPresented = true }
            }
            .confirmationDialog(
                text(AppUIStrings.backgroundBurnedExportDeleteResultTitle),
                isPresented: $isDeleteResultConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button(text(AppUIStrings.backgroundBurnedExportDeleteResultTitle), role: .destructive) {
                    Task { await coordinator.deleteCompletedResult(jobID: job.snapshot.jobID) }
                }
                .accessibilityIdentifier("button.background_export.delete_result.confirm")
                Button(text(AppUIStrings.commonCancelTitle), role: .cancel) {}
            }
        case .cancelled:
            EmptyView()
        }
    }

    /// Footer buttons sit side by side when they fit and stack otherwise, so a
    /// long localized title never clips the sheet.
    private func actionRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let buttons = content()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: TaptionDesignMetrics.compactSpacing) { buttons }
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) { buttons }
        }
    }

    private func footerButton(
        _ source: String,
        id: String,
        isProminent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: text(source),
            accessibilityID: "button.background_export.\(id)",
            isProminent: isProminent,
            action: action
        )
    }

    private static let titleFont = Font.system(
        size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold
    )
    private static let bodyFont = Font.system(size: TaptionTypographyMetrics.bodyFontSize)
    private static let metadataFont = Font.system(size: TaptionTypographyMetrics.metadataFontSize)
    private static let buttonFont = Font.system(
        size: TaptionTypographyMetrics.buttonFontSize, weight: .semibold
    )

    private func centeredStatusCard(title: String, progress: Double?) -> some View {
        let palette = editorInterfaceSettings.palette
        return VStack(spacing: TaptionDesignMetrics.standardSpacing) {
            Button {
                coordinator.isDetailPresented = true
            } label: {
                VStack(spacing: TaptionDesignMetrics.standardSpacing) {
                    Text(title).font(Self.titleFont).multilineTextAlignment(.center)
                    if let progress {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.largeTitle.bold().monospacedDigit())
                        ProgressView(value: progress)
                    } else {
                        ProgressView().controlSize(.large)
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            actionRow {
                footerButton(
                    AppUIStrings.backgroundBurnedExportContinueInBackgroundTitle,
                    id: "minimize_background",
                    isProminent: false
                ) {
                    coordinator.minimizeToBackgroundChip()
                }
                footerButton(
                    AppUIStrings.backgroundBurnedExportCancelTitle,
                    id: "inline_cancel",
                    isProminent: false
                ) {
                    Task { await coordinator.cancelActiveExport() }
                }
            }
        }
        .foregroundStyle(palette.primaryText)
        .tint(palette.accentPrimaryStroke)
        .padding(TaptionDesignMetrics.standardPadding)
        .frame(maxWidth: 360)
        .background(VideoSurfaceControlExclusion())
        .background(palette.popupBackground, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: palette.overlayScrim.opacity(0.22), radius: 14, y: 6)
    }

    private func compactChip(title: String, progress: Double?) -> some View {
        let palette = editorInterfaceSettings.palette
        return HStack(spacing: TaptionDesignMetrics.compactSpacing) {
            if let progress {
                ProgressView(value: progress, total: 1)
                    .progressViewStyle(.circular)
                    .tint(palette.accentPrimaryStroke)
                    .controlSize(.small)
            } else {
                ProgressView()
                    .tint(palette.accentPrimaryStroke)
                    .controlSize(.small)
            }
            Text(title)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(palette.controlIslandPrimaryText)
                .lineLimit(1)
            if let progress {
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(palette.accentPrimaryStroke)
            }
        }
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .padding(.vertical, TaptionDesignMetrics.microSpacing)
        .background(palette.controlIslandBackground)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(palette.controlIslandSubtleStroke, lineWidth: 1))
        .shadow(color: palette.overlayScrim.opacity(0.18), radius: 6, y: 2)
        .contentShape(Capsule())
    }

    private func phaseTitle(_ phase: BackgroundBurnedExportPhase) -> String {
        let key: String
        switch phase {
        case .preparing: key = AppUIStrings.backgroundBurnedExportStatePreparing
        case .renderingVideo: key = AppUIStrings.backgroundBurnedExportStateRenderingVideo
        case .processingAudio: key = AppUIStrings.backgroundBurnedExportStateProcessingAudio
        case .assembling: key = AppUIStrings.backgroundBurnedExportStateAssembling
        case .delivering: key = AppUIStrings.backgroundBurnedExportStateDelivering
        case .paused: key = AppUIStrings.backgroundBurnedExportStatePaused
        case .recoveryRequired: key = AppUIStrings.backgroundBurnedExportStateRecoveryRequired
        case .needsUserAction: key = AppUIStrings.backgroundBurnedExportStateNeedsUserAction
        case .failed: key = AppUIStrings.backgroundBurnedExportStateFailed
        case .cancelled: key = AppUIStrings.backgroundBurnedExportStateCancelled
        case .completed: key = AppUIStrings.backgroundBurnedExportStateCompleted
        }
        return text(key)
    }

    private func loudnessOutcomeMessage(for job: BackgroundBurnedExportJob) -> String? {
        guard job.snapshot.loudnessNormalization?.enabled == true,
              job.audioStageComplete else { return nil }
        guard let measurement = job.loudnessMeasurement else {
            return AppUIStrings.settingsVideoExportLoudnessSkippedMessage
        }
        guard let settings = job.snapshot.loudnessNormalization,
              let gain = job.loudnessGainDB,
              job.encodedLoudnessMeasurement != nil else { return nil }
        let estimatedLUFS = measurement.integratedLUFS + gain + (job.correctiveGainDB ?? 0)
        return estimatedLUFS < settings.targetLUFS - 0.05
            ? AppUIStrings.settingsVideoExportLoudnessPeakLimitedMessage
            : nil
    }

    private func text(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

extension BackgroundBurnedExportJob {
    var displayPercent: Int {
        phase == .completed ? 100 : min(99, Int((progress * 100).rounded()))
    }
}
