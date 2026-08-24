import SwiftUI

struct HelpOpenSourceNoticesView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let topic: HelpTopic
    let catalog: HelpNoticeCatalogResult

    @State private var selectedComponentID: String

    init(
        topic: HelpTopic,
        catalog: HelpNoticeCatalogResult = HelpNoticeCatalog.load()
    ) {
        self.topic = topic
        self.catalog = catalog
        _selectedComponentID = State(initialValue: catalog.components.first?.id ?? "")
    }

    private var palette: EditorChromePalette {
        editorInterfaceSettings.palette
    }

    private var selectedComponent: HelpNoticeComponent? {
        catalog.components.first { $0.id == selectedComponentID }
            ?? catalog.components.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(topic.summary)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.chromeInk(0.72))
                .lineSpacing(4)
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 8)

            if catalog.isComplete, let selectedComponent {
                noticeTabs
                    .padding(.horizontal, 18)

                Divider()
                    .background(palette.border)

                noticeDocuments(selectedComponentID: selectedComponent.id)
            } else {
                unavailableNotice
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.open_source_notices")
    }

    private var noticeTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(catalog.components) { component in
                    let isSelected = component.id == selectedComponentID
                    Button {
                        selectedComponentID = component.id
                    } label: {
                        Text(component.displayName)
                            .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                            .foregroundStyle(
                                isSelected
                                    ? palette.accentPrimary
                                    : palette.chromeInk(0.76)
                            )
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 34)
                            .background(
                                Rectangle()
                                    .fill(
                                        isSelected
                                            ? palette.accentPrimary.opacity(0.12)
                                            : palette.chromeWash(0.025)
                                    )
                            )
                            .overlay(
                                Rectangle()
                                    .stroke(
                                        isSelected
                                            ? palette.accentPrimary.opacity(0.78)
                                            : palette.chromeInk(0.10),
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tab.help.open_source.\(component.id)")
                    .accessibilityLabel(Text(component.displayName))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 8)
        }
        .accessibilityIdentifier("tabs.help.open_source")
    }

    private func noticeDocument(_ component: HelpNoticeComponent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(component.sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(section.fileName)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .textSelection(.enabled)

                        Text(section.text)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.chromeInk(0.92))
                            .lineSpacing(2)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(palette.chromeWash(0.025))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(palette.chromeInk(0.10), lineWidth: 1)
                    )
                    .accessibilityIdentifier(
                        "text.help.notice.\(component.id).\(section.fileName)"
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .accessibilityIdentifier("document.help.notice.\(component.id)")
    }

    private func noticeDocuments(selectedComponentID: String) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(catalog.components) { component in
                let isSelected = component.id == selectedComponentID
                noticeDocument(component)
                    .opacity(isSelected ? 1 : 0)
                    .allowsHitTesting(isSelected)
                    .accessibilityHidden(!isSelected)
                    .zIndex(isSelected ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var unavailableNotice: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let instruction = topic.slides.first?.description {
                    Text(instruction)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.chromeInk(0.90))
                        .lineSpacing(5)
                        .textSelection(.enabled)
                }

                if !catalog.missingFiles.isEmpty {
                    Text(catalog.missingFiles.joined(separator: "\n"))
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.secondaryText)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("document.help.notice.unavailable")
    }
}

struct HelpPrivacyPolicyView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let topic: HelpTopic

    private var palette: EditorChromePalette {
        editorInterfaceSettings.palette
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(topic.summary)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.chromeInk(0.72))
                    .lineSpacing(4)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 6)

                ForEach(topic.slides) { slide in
                    let parts = split(slide.description)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(parts.heading)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.accentPrimary)
                            .accessibilityAddTraits(.isHeader)

                        Text(parts.body)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.chromeInk(0.92))
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(palette.accentPrimary.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(palette.chromeInk(0.08), lineWidth: 1)
                    )
                    .padding(.horizontal, 24)
                    .accessibilityIdentifier("panel.help.privacy.\(slide.id)")
                }
            }
            .padding(.bottom, 24)
        }
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.privacy_policy")
    }

    private func split(_ value: String) -> (heading: String, body: String) {
        guard let newline = value.firstIndex(of: "\n") else {
            return (value, value)
        }
        return (
            String(value[..<newline]),
            String(value[value.index(after: newline)...])
        )
    }
}
