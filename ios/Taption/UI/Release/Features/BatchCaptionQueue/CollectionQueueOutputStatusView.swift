import SwiftUI

/// One observed owner drives both the queue bar and the centered output log.
struct CollectionQueueOutputStatusView: View {
    @ObservedObject var output: CollectionQueueOutputCoordinator
    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        if let activity = output.activity, output.isRunning || activity.stage == .failed {
            VStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(localization.text(BatchCaptionQueueStrings.output))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                Text(localization.text(BatchCaptionQueueStrings.activityHeader, replacements: [
                    "{current}": String(activity.position), "{total}": String(activity.total),
                    "{filename}": activity.filename
                ]))
                .lineLimit(2)
                .truncationMode(.middle)
                .accessibilityIdentifier("label.queue_output.file")
                HStack {
                    if output.isRunning { ProgressView().controlSize(.small) }
                    Text(localization.text(activity.stage.message))
                        .accessibilityIdentifier("label.queue_output.stage")
                }
                ProgressView(value: output.progress)
                    .tint(settings.palette.controlAccentA)
                    .accessibilityIdentifier("progress.queue_output.center")
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(localization.text(BatchCaptionQueueStrings.outputElapsed, replacements: [
                        "{percent}": String(Int(output.progress * 100)),
                        "{seconds}": String(max(0, Int(context.date.timeIntervalSince(activity.stageStartedAt))))
                    ]))
                    .monospacedDigit()
                    .foregroundStyle(settings.palette.secondaryText)
                }
                if activity.totalFrames > 0 {
                    Text(localization.text(BatchCaptionQueueStrings.outputFrames, replacements: [
                        "{current}": String(activity.completedFrames), "{total}": String(activity.totalFrames)
                    ]))
                    .monospacedDigit()
                    .foregroundStyle(settings.palette.secondaryText)
                    .accessibilityIdentifier("label.queue_output.frames")
                }
                if let detail = activity.detail {
                    Text(detail).foregroundStyle(settings.palette.accentWarning).lineLimit(4)
                }
                SettingsPopupFooterActionButton(
                    title: localization.text(
                        output.isRunning ? AppUIStrings.commonCancelTitle : BatchCaptionQueueStrings.back
                    ),
                    accessibilityID: "button.queue_output.cancel_or_close",
                    isProminent: false
                ) {
                    if output.isRunning { output.cancel() } else { output.dismissActivity() }
                }
            }
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(settings.palette.primaryText)
            .multilineTextAlignment(.center)
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(maxWidth: 420)
            .background(settings.palette.controlIslandBackground)
            .clipShape(RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius)
                    .stroke(settings.palette.controlIslandDivider, lineWidth: TaptionDesignMetrics.standardBorderWidth)
            }
            .padding(TaptionPopupMetrics.actionSpacing)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.queue_output.center_log")
        }
    }
}
