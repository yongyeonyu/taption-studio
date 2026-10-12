import SwiftUI

struct BackgroundBurnedExportStatusView: View {
    @ObservedObject var coordinator: BackgroundBurnedExportCoordinator
    let isCurrentProjectLocked: Bool
    let onSwitchProjects: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Group {
            if coordinator.isPreparingSnapshot {
                Button {
                    coordinator.isDetailPresented = true
                } label: {
                    statusChip(
                        title: text(coordinator.isStopping
                            ? AppUIStrings.backgroundBurnedExportStoppingMessage
                            : AppUIStrings.backgroundBurnedExportStatePreparing),
                        progress: nil
                    )
                }
                .buttonStyle(.plain)
            } else if let job = coordinator.job,
                      !job.phase.isTerminal || coordinator.resultURL != nil || coordinator.isStopping {
                Button {
                    coordinator.isDetailPresented = true
                } label: {
                    statusChip(
                        title: phaseTitle(job.phase),
                        progress: job.progress
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    text(AppUIStrings.backgroundBurnedExportProgressAccessibilityLabelTemplate)
                        .replacingOccurrences(of: "{value1}", with: job.snapshot.projectDisplayName)
                        .replacingOccurrences(
                            of: "{value2}",
                            with: String(Int((job.progress * 100).rounded()))
                        )
                )
            }
        }
        .sheet(isPresented: $coordinator.isDetailPresented) {
            detailSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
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
                                .font(.headline)
                            Text(coordinator.preparingProjectDisplayName ?? "")
                                .foregroundStyle(palette.mutedText)
                                .font(.subheadline)
                        }
                    }
                    Button(
                        text(AppUIStrings.backgroundBurnedExportCancelTitle),
                        role: .destructive
                    ) {
                        coordinator.cancelSnapshotPreparation()
                    }
                    .buttonStyle(.bordered)
                }

                if let job = coordinator.job {
                    Text(job.snapshot.projectDisplayName)
                        .font(.headline)
                        .foregroundStyle(palette.primaryText)

                    HStack {
                        Text(coordinator.isStopping
                            ? text(AppUIStrings.backgroundBurnedExportStoppingMessage)
                            : phaseTitle(job.phase))
                        Spacer()
                        Text("\(Int((job.progress * 100).rounded()))%")
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryText)

                    ProgressView(value: job.progress, total: 1)
                        .tint(palette.accentPrimaryStroke)

                    if let lastError = job.lastError, !lastError.isEmpty {
                        Text(lastError)
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryText)
                    }

                    if let loudnessOutcome = loudnessOutcomeMessage(for: job) {
                        Text(text(loudnessOutcome))
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryText)
                    }

                    if isCurrentProjectLocked {
                        Text(text(AppUIStrings.backgroundBurnedExportProjectLockedMessage))
                            .font(.footnote)
                            .foregroundStyle(palette.mutedText)
                        Button(text(AppUIStrings.backgroundBurnedExportHomeTitle), action: onSwitchProjects)
                            .buttonStyle(.bordered)
                    }

                    controls(for: job)
                    if let resultURL = coordinator.resultURL {
                        ShareLink(item: resultURL) {
                            Label(
                                text(AppUIStrings.backgroundBurnedExportShareResultTitle),
                                systemImage: "square.and.arrow.up"
                            )
                        }
                        .buttonStyle(.bordered)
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
                    .foregroundStyle(palette.primaryText)
                }
            }
        }
    }

    @ViewBuilder
    private func controls(for job: BackgroundBurnedExportJob) -> some View {
        switch job.phase {
        case .paused, .recoveryRequired, .failed:
            Button(text(AppUIStrings.backgroundBurnedExportResumeTitle)) {
                Task { await coordinator.resume(jobID: job.snapshot.jobID) }
            }
            .buttonStyle(.borderedProminent)
            Button(text(AppUIStrings.backgroundBurnedExportCancelTitle), role: .destructive) {
                Task { await coordinator.cancel(jobID: job.snapshot.jobID) }
            }
            .buttonStyle(.bordered)
        case .needsUserAction:
            if job.snapshot.outputFormat == .mp4 || job.snapshot.outputFormat == .mov {
                Button(text(AppUIStrings.backgroundBurnedExportSaveToPhotosTitle)) {
                    Task {
                        await coordinator.confirmDelivery(
                            jobID: job.snapshot.jobID,
                            saveToPhotos: true
                        )
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Button(text(AppUIStrings.backgroundBurnedExportKeepInAppTitle)) {
                Task {
                    await coordinator.confirmDelivery(
                        jobID: job.snapshot.jobID,
                        saveToPhotos: false
                    )
                }
            }
            .buttonStyle(.bordered)
        case .preparing, .renderingVideo, .processingAudio, .assembling:
            Button(text(AppUIStrings.backgroundBurnedExportPauseTitle)) {
                Task { await coordinator.pause(jobID: job.snapshot.jobID) }
            }
            .buttonStyle(.bordered)
            Button(text(AppUIStrings.backgroundBurnedExportCancelTitle), role: .destructive) {
                Task { await coordinator.cancel(jobID: job.snapshot.jobID) }
            }
            .buttonStyle(.bordered)
        case .delivering, .cancelled, .completed:
            EmptyView()
        }
    }

    private func statusChip(title: String, progress: Double?) -> some View {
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
