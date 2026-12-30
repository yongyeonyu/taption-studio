import SwiftUI
import TaptionCoreEngine
import FinalierDecorKit

private struct NLEClipLinkModelKey: EnvironmentKey {
    static let defaultValue: ContentViewModel? = nil
}

extension EnvironmentValues {
    var clipLinkModel: ContentViewModel? {
        get { self[NLEClipLinkModelKey.self] }
        set { self[NLEClipLinkModelKey.self] = newValue }
    }
}

/// Mounted over the fixed viewport, outside the strip's pan and trim surfaces.
struct NLEClipLinkButton: View {
    let clipID: String
    @Environment(\.clipLinkModel) private var model
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var localization
    @State private var presented = false

    var body: some View {
        if let model, !model.isNLEClipReorderPreviewSessionActive {
            Button {
                presented = true
            } label: {
                Image(systemName: "link")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(settings.palette.menuSelectionAccent)
                    .padding(6)
                    .background(settings.palette.surfaceRecessed, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(localization.text(AppUIStrings.clipLinksTitle))
            .accessibilityIdentifier("button.nle_clip.links")
            .popover(isPresented: $presented) {
                NLEClipLinksPanel(model: model, clipID: clipID)
                    .presentationCompactAdaptation(.sheet)
            }
        }
    }
}

private struct NLEClipLinksPanel: View {
    @ObservedObject var model: ContentViewModel
    let clipID: String
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var localization
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var editing: NLEClipLinkRow?
    @State private var target = ""
    @State private var start = 0
    @State private var revision = 0

    private var palette: EditorChromePalette { settings.palette }
    private func text(_ value: String) -> String { localization.text(value) }

    var body: some View {
        let layout = model.clipLinkLayout
        let rows = model.clipLinkRows(for: clipID)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(text(AppUIStrings.clipLinksTitle)).font(.headline)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }
                .accessibilityLabel(text(AppUIStrings.clipLinksClose))
            }
            if let row = editing {
                editor(row, clips: layout.clips)
            } else {
                if let clip = layout.clips.first(where: { $0.id == clipID }) {
                    Text(clip.displayName).font(.subheadline).lineLimit(1).foregroundStyle(palette.mutedText)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { row in
                            entry(row)
                            Divider()
                        }
                    }
                }
                if rows.isEmpty {
                    Text(text(AppUIStrings.clipLinksEmpty)).foregroundStyle(palette.mutedText)
                } else {
                    let unlink = rows.contains { !$0.pinned }
                    Button(text(unlink ? AppUIStrings.clipLinksPinAll : AppUIStrings.clipLinksConnectAll)) {
                        change(Set(rows.map(\.id)), target: unlink ? nil : clipID)
                    }
                    .frame(minHeight: 44)
                }
            }
        }
        .id(revision)
        .buttonStyle(.plain)
        .foregroundStyle(palette.primaryText)
        .tint(palette.menuSelectionAccent)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(width: sizeClass == .compact ? nil : 388, height: sizeClass == .compact ? nil : 420)
        .background(palette.panelBackground)
        .accessibilityIdentifier("panel.nle_clip.links")
    }

    private func entry(_ row: NLEClipLinkRow) -> some View {
        HStack {
            Button {
                target = clipID
                start = max(0, row.offset)
                editing = row
            } label: {
                HStack {
                    Image(systemName: row.symbol).frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.text.isEmpty ? text(AppUIStrings.clipLinksArtwork) : row.text).lineLimit(2)
                        Text(verbatim: row.pinned ? "F\(row.playback.lowerBound)" :
                             "\(row.offset >= 0 ? "+" : "")\(row.offset)f  ·  F\(row.playback.lowerBound)")
                            .font(.caption.monospacedDigit()).foregroundStyle(palette.mutedText)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }
                .contentShape(Rectangle())
            }
            .accessibilityHint(text(AppUIStrings.clipLinksReference))
            Button {
                change([row.id], target: row.pinned ? clipID : nil)
            } label: {
                Image(systemName: row.pinned ? "clock" : "link")
                    .foregroundStyle(row.pinned ? palette.mutedText : palette.menuSelectionAccent)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(text(row.pinned ? AppUIStrings.clipLinksConnect : AppUIStrings.clipLinksPin))
        }
        .padding(.vertical, 8)
    }

    private func editor(_ row: NLEClipLinkRow, clips: [AISSProjectMappedClip]) -> some View {
        let clip = clips.first { $0.id == target }
        let limit = max(0, (clip?.timelineEndFrame ?? 1) - (clip?.timelineStartFrame ?? 0) - 1)
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(row.text.isEmpty ? text(AppUIStrings.clipLinksArtwork) : row.text).lineLimit(3)
                Picker(text(AppUIStrings.clipLinksReference), selection: $target) {
                    ForEach(Array(clips.enumerated()), id: \.element.id) { index, option in
                        Text(verbatim: "\(index + 1) · \(option.displayName)").tag(option.id)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: target) { _, _ in start = 0 }
                Stepper(value: $start, in: 0...limit) {
                    Text(verbatim: "\(text(AppUIStrings.clipLinksOffset))   +\(min(start, limit))f")
                        .monospacedDigit()
                }
                if limit > 0 {
                    Slider(value: Binding(get: { Double(min(start, limit)) }, set: { start = Int($0) }),
                           in: 0...Double(limit), step: 1)
                        .accessibilityLabel(text(AppUIStrings.clipLinksOffset))
                }
                HStack {
                    Button { editing = nil } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }.accessibilityLabel(text(AppUIStrings.clipLinksBack))
                    Spacer()
                    Button {
                        change([row.id], target: target, offset: min(start, limit))
                        editing = nil
                    } label: {
                        Image(systemName: "checkmark").frame(width: 44, height: 44)
                            .foregroundStyle(palette.menuSelectionAccent)
                    }.accessibilityLabel(text(AppUIStrings.clipLinksConnect))
                }
            }
        }
    }

    private func change(_ keys: Set<String>, target: String?, offset: Int? = nil) {
        model.changeClipLinks(keys, on: clipID, target: target, offset: offset)
        revision &+= 1
    }
}

/// Shared between the two lanes. Playback and zoom change only the drawing
/// transform, never the list of children at this selection and document revision.
@MainActor
final class NLEClipLinkGuideCache {
    private struct Key: Equatable {
        let selection: String
        let timeline: Int
        let subtitles: Int
        let decor: Int
        let preview: Bool
    }
    private var overrides: [UUID: SubtitleBoundaryFrameRange] = [:]
    private var key: Key?
    private var frames: [(frame: Int, decor: Bool)] = []

    func resolve(_ model: ContentViewModel) -> [(frame: Int, decor: Bool)] {
        let id = model.selectedNLEClipID ?? ""
        let preview = model.isNLEClipReorderPreviewSessionActive && !model.nleClipReorderDependentsAreSettled
        let next = Key(selection: id, timeline: model.nleTimelineClipsRevision,
                       subtitles: model.subtitleSourceRevision, decor: model.decor.linkRevision, preview: preview)
        guard next != key else { return frames }
        key = next
        overrides = [:]
        guard preview, let snapshot = model.nleClipReorderPreviewDocumentSnapshot else {
            frames = id.isEmpty ? [] : model.clipLinkRows(for: id).compactMap {
                $0.pinned ? nil : ($0.playback.lowerBound, $0.decorID != nil)
            }
            return frames
        }

        // Reuse one projection for both lanes and every pointer sample within
        // this permutation. The history and subtitle document remain untouched.
        let entry = snapshot.timeline
        let old = model.nleClipReorderPreviewLayoutPlan?.linkLayout
            ?? NLEClipLinkLayout(entry.nleTimelineClips, fps: entry.nleTimelinePrimaryFPS,
                                 owners: entry.clipLinks.trims)
        let current = model.clipLinkLayout
        frames.removeAll(keepingCapacity: true)
        for row in snapshot.subtitles where !row.isGap && row.start >= 0 {
            guard entry.clipLinks.pins[NLEClipLinks.caption(row.id)] == nil else { continue }
            let source = old.range(of: row)
            let moved = old.moving(source, to: current)
            let drawn = current.drawn(moved)
            guard !drawn.isEmpty else { continue }
            if drawn != old.drawn(source) {
                overrides[row.id] = SubtitleBoundaryFrameRange(
                    startFrame: drawn.lowerBound, endFrame: drawn.upperBound)
            }
            if current.owner(at: moved.lowerBound) == id { frames.append((drawn.lowerBound, false)) }
        }
        for item in model.decor.presentedDocument.items where item.attachment == nil {
            guard entry.clipLinks.pins[NLEClipLinks.sticker(item.id)] == nil else { continue }
            let start = current.stored(item.startFrame..<item.endFrameExclusive).lowerBound
            if current.owner(at: start) == id { frames.append((item.startFrame, true)) }
        }
        return frames
    }

    func previewRanges(_ model: ContentViewModel) -> [UUID: SubtitleBoundaryFrameRange] {
        guard !model.nleClipReorderDependentsAreSettled else { return [:] }
        _ = resolve(model)
        return overrides
    }

    func invalidate() {
        key = nil
        overrides = [:]
    }
}

struct NLEClipLinkLane: View {
    let layout: TimelineViewportLayout
    let frames: Int
    let isDecor: Bool
    @Environment(\.clipLinkModel) private var model
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let palette = settings.palette
        let clock = layout.trimClock
        let scale = layout.contentWidth / CGFloat(max(1, frames + clock.omittedCount))
        let anchors = model.map { $0.clipLinkGuides.resolve($0) } ?? []
        ZStack(alignment: .topLeading) {
            ForEach(clock.spans, id: \.id) { span in
                Rectangle()
                    .fill(palette.panelBackground)
                    .overlay {
                        NLETrimHatching().stroke(palette.mutedText.opacity(0.32), lineWidth: 0.7)
                    }
                    .frame(width: CGFloat(span.visual.count) * scale)
                    .offset(x: CGFloat(span.visual.lowerBound) * scale)
            }
            ForEach(anchors.indices, id: \.self) { i in
                let anchor = anchors[i]
                if anchor.decor || !isDecor {
                    let endsHere = isDecor == anchor.decor
                    Rectangle()
                        .fill(palette.menuSelectionAccent.opacity(endsHere ? 0.95 : 0.55))
                        .frame(width: 1, height: endsHere ? 8 : nil)
                        .overlay(alignment: .bottom) {
                            if endsHere {
                                Circle().fill(palette.menuSelectionAccent).frame(width: 5, height: 5)
                            }
                        }
                        .offset(x: layout.contentX(frame: anchor.frame, totalFrames: frames))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct NLETrimHatching: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        // Bound detail even for a long trim at maximum zoom.
        let strideWidth = max(9, rect.width / 500)
        for x in stride(from: -rect.height, to: rect.width, by: strideWidth) {
            path.move(to: CGPoint(x: max(0, x), y: rect.height + min(0, x)))
            path.addLine(to: CGPoint(x: min(rect.width, x + rect.height), y: max(0, x + rect.height - rect.width)))
        }
        return path
    }
}
