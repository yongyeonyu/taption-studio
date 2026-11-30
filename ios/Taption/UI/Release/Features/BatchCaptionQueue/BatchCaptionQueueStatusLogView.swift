import SwiftUI
import TaptionCoreEngine

/// Observes only queue presentation. Ordinary editor events cannot displace
/// the current file/range while this queue owns an active or paused execution.
struct BatchCaptionQueueStatusLogView<Fallback: View>: View {
    @ObservedObject var queue: BatchCaptionQueueCoordinator
    let isPortraitMode: Bool
    let layout: BottomMenuStatusPresentation.Layout
    @ViewBuilder let fallback: () -> Fallback
    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        if let activity = queue.activity, queue.isPanelPresentedInEditor,
           queue.isRunning || queue.isStopping || queue.job.phase == .paused {
            GeometryReader { proxy in
                VStack(spacing: layout.lineSpacing) {
                    if isPortraitMode {
                        message(BatchCaptionQueueStrings.activityCompact, activity: activity)
                            .accessibilityIdentifier("label.status_log.queue.current")
                    } else {
                        message(BatchCaptionQueueStrings.activityHeader, activity: activity)
                            .accessibilityIdentifier("label.status_log.queue.file")
                        message(BatchCaptionQueueStrings.activityDetail, activity: activity)
                            .accessibilityIdentifier("label.status_log.queue.stage")
                        if let percent = activity.concurrentCutPercent {
                            Text(localization.text(BatchCaptionQueueStrings.activityConcurrentCut,
                                replacements: ["{percent}": String(percent)]))
                                .font(.system(size: layout.fontSize, weight: .medium).monospacedDigit())
                                .foregroundStyle(settings.palette.secondaryText)
                                .accessibilityIdentifier("label.status_log.queue.concurrent_cut")
                        }
                    }
                }
                .frame(maxWidth: 420)
                .position(x: proxy.size.width / 2,
                    y: BottomMenuStatusPresentation.statusLogGroupCenterY(inFooterBandHeight: proxy.size.height))
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("label.status_log")
        } else { fallback() }
    }

    private func message(_ source: String, activity: BatchCaptionQueueActivity) -> some View {
        Text(Self.text(source, activity: activity, localization: localization))
        .font(.system(size: layout.fontSize, weight: .medium).monospacedDigit())
        .foregroundStyle(activity.operation == .failed ? settings.palette.accentWarning : settings.palette.secondaryText)
        .lineLimit(BottomMenuStatusPresentation.messageLineLimit(isPortraitMode: isPortraitMode))
        .truncationMode(.middle)
        .fixedSize(horizontal: false, vertical: isPortraitMode)
        .frame(minHeight: layout.lineHeight)
    }

    static func text(_ source: String, activity: BatchCaptionQueueActivity,
                     localization: AppUILocalization) -> String {
        localization.text(source, replacements: [
            "{current}": String(activity.position), "{total}": String(activity.total),
            "{filename}": activity.filename, "{stage}": localization.text(activity.operation.message),
            "{range}": activity.rangeLabel, "{progress}": activity.percentLabel
        ])
    }
}
