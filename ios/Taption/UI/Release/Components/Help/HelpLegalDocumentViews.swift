import SwiftUI

struct HelpOpenSourceNoticesView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                .foregroundStyle(palette.chromeInk(0.72))
                .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
                .padding(.top, TaptionDesignMetrics.standardPadding)
                .padding(.bottom, TaptionDesignMetrics.compactSpacing)

            if catalog.isComplete, let selectedComponent {
                noticeTabs
                    .padding(.horizontal, TaptionDesignMetrics.roomySpacing)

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
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                ForEach(catalog.components) { component in
                    let isSelected = component.id == selectedComponentID
                    Button {
                        selectedComponentID = component.id
                    } label: {
                        Text(component.displayName)
                            .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                            .foregroundStyle(
                                isSelected
                                    ? palette.accentPrimary
                                    : palette.chromeInk(0.76)
                            )
                            .lineLimit(1)
                            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                            .frame(minHeight: TaptionButtonFamily.listRowAction.metrics.minimumHitHeight)
                            .background(
                                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                                    .fill(
                                        isSelected
                                            ? palette.accentPrimary.opacity(0.12)
                                            : palette.chromeWash(0.025)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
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
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.vertical, TaptionDesignMetrics.compactSpacing)
        }
        .accessibilityIdentifier("tabs.help.open_source")
    }

    private func noticeDocument(_ component: HelpNoticeComponent) -> some View {
        ScrollView {
            Text(noticeText(component))
                .font(TaptionTypographyMetrics.timecodeFont(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .regular
                ))
                .foregroundStyle(palette.chromeInk(0.92))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(TaptionDesignMetrics.standardSpacing)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(palette.chromeWash(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(palette.chromeInk(0.10), lineWidth: 1)
                )
                .accessibilityIdentifier("text.help.notice.\(component.id)")
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.vertical, TaptionDesignMetrics.standardPadding)
        }
        .accessibilityIdentifier("document.help.notice.\(component.id)")
    }

    private func noticeText(_ component: HelpNoticeComponent) -> String {
        component.sections.map { section in
            "\(section.fileName)\n\n\(section.text)"
        }.joined(separator: "\n\n────────────────────────\n\n")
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
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                if let instruction = topic.slides.first?.description {
                    Text(instruction)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                        .foregroundStyle(palette.chromeInk(0.90))
                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                        .textSelection(.enabled)
                }

                if !catalog.missingFiles.isEmpty {
                    Text(catalog.missingFiles.joined(separator: "\n"))
                        .font(TaptionTypographyMetrics.timecodeFont(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(palette.secondaryText)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                }
            }
            .padding(HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("document.help.notice.unavailable")
    }
}

struct HelpPrivacyPolicyView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let topic: HelpTopic

    private var palette: EditorChromePalette {
        editorInterfaceSettings.palette
    }

    var body: some View {
        ScrollView {
            Text(policyText)
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                .foregroundStyle(palette.chromeInk(0.92))
                .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(TaptionDesignMetrics.standardPadding)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(palette.accentPrimary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(palette.chromeInk(0.08), lineWidth: 1)
                )
                .padding(HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
                .accessibilityIdentifier("text.help.privacy_policy")
        }
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.privacy_policy")
    }

    private var policyText: String {
        ([topic.summary] + topic.slides.map(\.description))
            .joined(separator: "\n\n")
    }
}
