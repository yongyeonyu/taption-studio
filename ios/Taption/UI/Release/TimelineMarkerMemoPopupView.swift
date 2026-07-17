import SwiftUI

struct TimelineMarkerMemoPopupView: View {
    let marker: TimelineMarker
    let onCancel: () -> Void
    let onSave: (_ memo: String, _ kind: TimelineMarkerKind) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var memo: String
    @State private var kind: TimelineMarkerKind
    @FocusState private var isMemoFocused: Bool

    init(
        marker: TimelineMarker,
        onCancel: @escaping () -> Void,
        onSave: @escaping (_ memo: String, _ kind: TimelineMarkerKind) -> Void
    ) {
        self.marker = marker
        self.onCancel = onCancel
        self.onSave = onSave
        _memo = State(initialValue: marker.label)
        _kind = State(initialValue: marker.kind)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    markerIcon
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appUILocalization.text(AppUIStrings.markerMemoTitle))
                            .font(.system(size: TaptionControlMetrics.popupTitleFontSize, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text("Frame \(marker.frame)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                }

                // Owner (07-17): a marker memo is either a private note or a
                // YouTube chapter title; chapter markers alone feed the future
                // auto-generated chapter list.
                Picker(
                    appUILocalization.text(AppUIStrings.markerKindPickerTitle),
                    selection: $kind
                ) {
                    Text(appUILocalization.text(AppUIStrings.markerKindMemoTitle))
                        .tag(TimelineMarkerKind.memo)
                    Text(appUILocalization.text(AppUIStrings.markerKindYouTubeChapterTitle))
                        .tag(TimelineMarkerKind.youtubeChapter)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.timeline_marker.kind")

                ZStack(alignment: .topLeading) {
                    if memo.isEmpty {
                        Text(appUILocalization.text(AppUIStrings.markerMemoPlaceholder))
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.36))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $memo)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Color.white)
                        .scrollContentBackground(.hidden)
                        .background(Color.clear)
                        .focused($isMemoFocused)
                        .onChange(of: memo) { _, value in
                            guard value.count > 2_000 else { return }
                            memo = String(value.prefix(2_000))
                        }
                        .accessibilityLabel(appUILocalization.text(AppUIStrings.markerMemoTitle))
                        .accessibilityIdentifier("field.timeline_marker.memo")
                }
                .frame(minHeight: 112, maxHeight: 170)
                .padding(4)
                .background(Color.white.opacity(0.055))
                .overlay(Rectangle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), action: onCancel)
                        .buttonStyle(.plain)
                        .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.86))
                        .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                        .overlay(Rectangle().stroke(Color.white.opacity(0.20), lineWidth: 1))
                        .accessibilityIdentifier("button.timeline_marker.memo.cancel")

                    Button {
                        onSave(memo, kind)
                    } label: {
                        Text(appUILocalization.text(AppUIStrings.markerMemoSaveTitle))
                            .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(minWidth: 82, minHeight: TaptionControlMetrics.textButtonVisibleHeight)
                            .background(editorInterfaceSettings.palette.accentWarning)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.timeline_marker.memo.save")
                }
            }
            .padding(16)
            .frame(maxWidth: 420)
            .background(EditorChromePalette.darkPopupSurface)
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentWarning.opacity(0.72), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 26, x: 0, y: 16)
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.timeline_marker.memo")
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                isMemoFocused = true
            }
        }
    }

    private var markerIcon: some View {
        // Owner P6: same checkered-flag glyph as the ruler pin / editor-row
        // flag; P1 keeps the tint red.
        Image(systemName: TimelineMarker.iconSystemName)
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
            .frame(width: 30, height: 30)
    }
}
