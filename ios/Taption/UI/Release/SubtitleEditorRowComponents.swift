import SwiftUI
import UIKit
import TaptionSubtitlePolicy

/// The subtitle-row delete control keeps its established 28-point touch target
/// while presenting a visually quieter control than the global editor close
/// button. Selection owns the outline; an inactive row keeps only its dim fill
/// and symbol so a retained scrub transcript cannot look fully selected.
nonisolated enum SubtitleEditorDeleteControlVisualContract {
    static let hitTargetSize = EditorCloseIndicatorVisualContract.hitTargetSize
    static let visualScale: CGFloat = 0.8
    static let visualDiameter =
        EditorCloseIndicatorVisualContract.hitTargetSize * visualScale
    static let symbolSize =
        EditorCloseIndicatorVisualContract.symbolSize * visualScale

    static func drawsBorder(isSelected: Bool) -> Bool {
        isSelected
    }

    static func visualFrame(in hitTargetFrame: CGRect) -> CGRect {
        CGRect(
            x: hitTargetFrame.midX - visualDiameter / 2,
            y: hitTargetFrame.midY - visualDiameter / 2,
            width: visualDiameter,
            height: visualDiameter
        )
    }
}

/// Owner 2026-08-04 #6 — "'+'와 'x' 사이 공백이 넓음. '+'를 경고 아이콘과 같은
/// 위치로 이동": the silence row's red "+" occupies the WARNING TRIANGLE's
/// column — the trailing slot of the fixed marker/warning cluster that sits
/// directly before the delete control — instead of hugging "x".
///
/// IMPORTANT!! This column is also what makes the "+" WORK (owner defect #5,
/// "무음세그먼트 '+' 눌러도 자막세그먼트 생기지 않음"). The promoted retained
/// transcript (`SubtitleEditorScrubTranscriptSurface`) paints every row opaquely
/// on top of the shipping SwiftUI list with `isUserInteractionEnabled = false`,
/// so the "+" the eye sees is a picture and the "+" the finger can activate is
/// the SwiftUI button underneath. While the two surfaces drew the glyph at
/// different X the visible control was dead by construction: the retained "+"
/// sat ~52pt left of the live button, which is the same gap the owner reported
/// as "'+'와 'x' 사이 공백이 넓음". Both surfaces now derive their geometry from
/// this one enum, so the picture and the button are the same rectangle.
///
/// Owner 2026-08-05 (build 35 field report, "+ 가 아예 안 됨"): shared geometry
/// was NOT enough. The live button also has to be reachable, and the shipping
/// row hands its whole hit area to the row-select rectangle whenever the panel
/// is not editable (`SubtitleEditorPanelView.rowView` →
/// `allowsHitTesting(allowsEditing || allowsSpeakerBadgeInteraction)`, and a
/// gap row can never satisfy the speaker term). So the surface that PAINTS the
/// glyph now also OWNS the touch: `SubtitleEditorScrubTranscriptHostView`
/// hit-tests this exact rectangle out of its own painted row geometry and
/// passes every other point through untouched. `hitTargetFrame` and
/// `deleteControlFrame` are the shared anchors that keep the picture, the
/// touch target and the shipping button one geometry.
nonisolated enum SubtitleEditorSilenceAddControlSlot {
    /// Layout column — byte-identical to the warning triangle's reserved column.
    static let columnWidth = SubtitleEditorRowWarningPresentation.reservedWidth
    /// Gap between the column and the delete control: the shared trailing-lane
    /// spacing both surfaces already use for the marker/warning cluster.
    static let spacingToDeleteControl =
        SubtitleEditorRowTrailingLanePolicy.elementSpacing
    /// Touch target. The layout slot stays 14pt wide so the column matches the
    /// warning icon exactly; the finger target keeps the delete control's 28pt
    /// square, centered on that column. It overflows the column by 7pt per side
    /// and still clears the 8pt lane gap on both sides.
    static let hitTargetSize = SubtitleEditorDeleteControlVisualContract.hitTargetSize
    /// The circular chrome is wider than the 14pt column, so it centers on the
    /// column instead of being inscribed in it.
    static let visualDiameter = SubtitleEditorDeleteControlVisualContract.visualDiameter

    /// Warning-column frame for a row whose delete control occupies
    /// `deleteControlFrame`. The retained transcript draws here; the shipping
    /// SwiftUI row reaches the identical rectangle through `columnWidth` plus
    /// the shared lane spacing inside its trailing `HStack`.
    static func columnFrame(deleteControlFrame: CGRect) -> CGRect {
        CGRect(
            x: deleteControlFrame.minX - spacingToDeleteControl - columnWidth,
            y: deleteControlFrame.midY - columnWidth / 2,
            width: columnWidth,
            height: columnWidth
        )
    }

    static func visualFrame(inColumn column: CGRect) -> CGRect {
        CGRect(
            x: column.midX - visualDiameter / 2,
            y: column.midY - visualDiameter / 2,
            width: visualDiameter,
            height: visualDiameter
        )
    }

    /// The finger target: the delete control's 28pt square centered on the
    /// 14pt column. The shipping button reaches it through its own
    /// `.frame(hitTargetSize)`; the retained transcript hit-tests this exact
    /// rectangle, so a tap on the painted glyph and a tap on the button are
    /// the same tap.
    static func hitTargetFrame(inColumn column: CGRect) -> CGRect {
        CGRect(
            x: column.midX - hitTargetSize / 2,
            y: column.midY - hitTargetSize / 2,
            width: hitTargetSize,
            height: hitTargetSize
        )
    }

    /// Distance from a row's trailing edge to the delete control's right edge:
    /// the row's own trailing padding plus the trailing lane's 2pt inset. Kept
    /// as a nonisolated constant so the retained surface can resolve the lane
    /// inside a hit test without a main-actor hop;
    /// `SubtitleEditorSilenceAddHitTargetTests` pins it to the layout metrics
    /// it mirrors.
    static let deleteControlTrailingInset: CGFloat = 3

    /// The delete control's frame inside `rowRect` — the anchor the whole
    /// trailing lane is measured back from on both surfaces.
    static func deleteControlFrame(inRow rowRect: CGRect) -> CGRect {
        let size = SubtitleEditorDeleteControlVisualContract.hitTargetSize
        return CGRect(
            x: rowRect.maxX - deleteControlTrailingInset - size,
            y: rowRect.minY + (rowRect.height - size) / 2,
            width: size,
            height: size
        )
    }

    /// Painted glyph + finger target for a silence row occupying `rowRect`.
    /// One call, one geometry — this is what makes "what you see is what you
    /// tap" true regardless of which surface drew the row.
    static func paintedGlyphAndHitTarget(
        inRow rowRect: CGRect
    ) -> (glyph: CGRect, hitTarget: CGRect) {
        let column = columnFrame(
            deleteControlFrame: deleteControlFrame(inRow: rowRect)
        )
        return (visualFrame(inColumn: column), hitTargetFrame(inColumn: column))
    }
}

/// Owner 2026-08-04 #11 — "팝업 창이 선택되는 범위가 타이트한데 마진 추가".
///
/// Touch comfort for the row speaker badge and the picker it opens. The badge's
/// visual box is font-derived and can be barely 20pt across, so the finger
/// target is grown OUTSIDE the drawn chrome (negative padding + `contentShape`)
/// and nothing about the rendered badge changes. The picker rows keep their
/// glyph sizes and gain their margin as row height, which is the only direction
/// a vertical stack can grow a hit target without two neighbours fighting over
/// the same point.
nonisolated enum SubtitleEditorSpeakerPickerHitTargetMetrics {
    /// Touch margin added around the row badge, outside its visual box.
    static let badgeHitInset: CGFloat = 6

    /// Vertical margin is bounded by the badge stack. A row with several
    /// explicit lines carries one badge per line, and two neighbours must never
    /// claim the same point — an overlap would silently retarget the lower
    /// badge over the bottom of the upper one's own glyph. Such a row can
    /// therefore only take back half of the line spacing; a single-badge row
    /// has the whole row height to itself and takes the full inset.
    static func badgeVerticalHitInset(
        lineCount: Int,
        lineSpacing: CGFloat
    ) -> CGFloat {
        guard lineCount > 1 else { return badgeHitInset }
        return min(badgeHitInset, max(0, lineSpacing) / 2)
    }
    /// Vertical padding inside a picker option row. Was 6; the extra 4 per edge
    /// lifts a 32pt row to a 40pt finger target.
    static let optionRowVerticalPadding: CGFloat = 10
    static let optionRowHorizontalPadding: CGFloat = 12
    /// Option rows abut so no dead 2pt band sits between two targets.
    static let optionRowSpacing: CGFloat = 0
    /// Symmetric chrome once the "화자" title is gone (owner #10), so removing
    /// the title cannot leave an empty band at the top of the card.
    static let cardVerticalPadding: CGFloat = 8
}

/// A11YT019: layout-neutral finger expansion for the 14–28pt subtitle-editor
/// controls. The region comes from `SubtitleEditorTouchTargetPolicy`, which
/// already keeps neighbours from overlapping; this modifier only materialises
/// it as a transparent, hit-testable overlay. An overlay takes no layout, so
/// the drawn chrome, every `.frame` and the lane spacing stay byte-identical,
/// and the overlay belongs to the control it decorates (a `Button` label or a
/// gestured view), so the row's own tap / double-tap gestures keep priority
/// everywhere outside the expanded rectangle.
struct SubtitleEditorExpandedHitTargetModifier: ViewModifier {
    let region: SubtitleEditorTouchTargetPolicy.HitRegion

    func body(content: Content) -> some View {
        content.overlay {
            if !region.isEmpty {
                Color.clear
                    .frame(
                        width: region.size.width > 0 ? region.size.width : nil,
                        height: region.size.height > 0 ? region.size.height : nil
                    )
                    .contentShape(Rectangle())
                    .offset(x: region.centerOffset.width, y: region.centerOffset.height)
            }
        }
    }
}

extension View {
    func subtitleEditorExpandedHitTarget(
        _ region: SubtitleEditorTouchTargetPolicy.HitRegion
    ) -> some View {
        modifier(SubtitleEditorExpandedHitTargetModifier(region: region))
    }
}

struct SubtitleEditorTextTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: () -> Void
    var onDoubleTap: (CGPoint, UIView) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSingleTap: onSingleTap,
            onDoubleTap: onDoubleTap
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.delegate = context.coordinator
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator
        singleTap.require(toFail: doubleTap)

        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSingleTap: () -> Void
        var onDoubleTap: (CGPoint, UIView) -> Void

        init(
            onSingleTap: @escaping () -> Void,
            onDoubleTap: @escaping (CGPoint, UIView) -> Void
        ) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        // A palm resting on a row arrives as `.direct`, byte-identical to a
        // deliberate finger tap, so touch type is the only thing that separates
        // them — double tap opens text editing, which a palm must never do.
        // Asked per touch rather than pinned via `allowedTouchTypes`, because the
        // policy can arm mid-session and a static array would not hear about it.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            {
                // Owner (07-18): navigation surface — never palm-gated;
                // noting keeps the editing-canvas window fresh.
                PencilInputPolicy.noteTouches([touch])
                return true
            }()
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            onSingleTap()
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            onDoubleTap(recognizer.location(in: view), view)
        }
    }
}

struct SubtitleProofreadingMarkedWordsOverlay: View {
    @Environment(\.appUILocalization) private var appUILocalization

    let segmentID: UUID
    let sourceText: String
    let sourceRevision: Int
    let displayLines: [String]
    let findings: [SubtitleProofreadingFinding]
    let font: UIFont
    let textAlignment: NSTextAlignment
    let lineSpacing: CGFloat
    let lineHeight: CGFloat
    let underlineColor: Color
    var lineProposalColor: Color = .accentColor
    let onRequestProofreading: (SubtitleProofreadingRequest) -> Void

    var body: some View {
        GeometryReader { proxy in
            let layouts = SubtitleProofreadingTextHitLayout.markedWordLayouts(
                sourceText: sourceText,
                displayLines: displayLines,
                findings: findings,
                font: font,
                textAlignment: textAlignment,
                lineSpacing: lineSpacing,
                lineHeight: lineHeight,
                size: proxy.size
            )
            let globalFrame = proxy.frame(in: .global)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for layout in layouts {
                        if layout.finding.lineProposal != nil {
                            context.stroke(
                                Path(
                                    SubtitleProofreadingUnderlineGeometry.lineProposalPath(
                                        under: layout.rect
                                    )
                                ),
                                with: .color(lineProposalColor),
                                style: StrokeStyle(
                                    lineWidth: SubtitleProofreadingUnderlineGeometry.lineWidth,
                                    lineCap: .round,
                                    dash: SubtitleProofreadingUnderlineGeometry.lineProposalDash
                                )
                            )
                            continue
                        }
                        context.stroke(
                            Path(
                                SubtitleProofreadingUnderlineGeometry.path(
                                    under: layout.rect
                                )
                            ),
                            with: .color(underlineColor),
                            lineWidth: SubtitleProofreadingUnderlineGeometry.lineWidth
                        )
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                ForEach(layouts) { layout in
                    Button {
                        onRequestProofreading(
                            SubtitleProofreadingRequest(
                                segmentID: segmentID,
                                sourceText: sourceText,
                                sourceRevision: sourceRevision,
                                wordRange: layout.finding.wordRange,
                                anchorScreenRect: layout.rect
                                    .offsetBy(
                                        dx: globalFrame.minX,
                                        dy: globalFrame.minY
                                    )
                                    .insetBy(dx: -2, dy: -1),
                                protectedTextScreenRect: globalFrame,
                                seedWordSuggestions: layout.finding.suggestions,
                                lineProposal: layout.finding.lineProposal
                            )
                        )
                    } label: {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(
                        width: max(1, layout.rect.width + 4),
                        height: max(1, layout.rect.height + 4)
                    )
                    .position(x: layout.rect.midX, y: layout.rect.midY)
                    .accessibilityLabel(
                        layout.finding.lineProposal == nil
                            ? layout.finding.originalWord
                            : appUILocalization.text(
                                AppUIStrings.subtitleProofreadingLineSuggestionTitle
                            )
                    )
                    .accessibilityHint(
                        appUILocalization.text(
                            AppUIStrings.subtitleProofreadingShowSuggestionsTitle
                        )
                    )
                    .accessibilityIdentifier(
                        "button.subtitle_proofreading.marked_word.\(segmentID.uuidString).\(layout.finding.wordRange.location).\(layout.fragmentIndex)"
                    )
                }
            }
        }
    }
}

extension SubtitleEditorRowView {
    var subtitleRow: some View {
        // The lane spacing is the same constant the text-wrap budget is
        // derived from, so the wrapped display lines and the lane that renders
        // them cannot drift apart.
        HStack(
            alignment: .center,
            spacing: SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
        ) {
            if showsTimeTags {
                subtitleTimeTagButton
                    .frame(width: timeTagColumnWidth, alignment: .leading)
            }

            HStack(alignment: .center, spacing: 12) {
                if showsSpeakerIcon {
                    speakerIconLane
                        .frame(width: speakerIconLaneWidth, alignment: .center)
                }

                Group {
                    if isEditingText {
                        SubtitleMultilineTextInputView(
                            text: $draftText,
                            isFocused: $isTextFocused,
                            font: .systemFont(
                                ofSize: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
                                weight: .regular
                            ),
                            textColor: subtitleTextColor,
                            textAlignment: SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(
                                isEditing: isEditingText
                            ),
                            accessibilityIdentifier: "field.subtitle_segment_text.\(displayIndex)",
                            keyboardNavigationController: keyboardNavigationController,
                            keyboardNavigationMode: .subtitleEditor,
                            keyboardNavigationSegmentID: segment.id,
                            textInputSurface: .subtitleEditor,
                            editEntryCorrelationID: PencilEditEntryDiagnostics
                                .correlationID(for: segment.id),
                            onTextChanged: { newValue in
                                onProofreadingSourceTextChanged(
                                    segment.id,
                                    newValue
                                )
                                scheduleTextCommit(for: newValue)
                            },
                            onReturnWithoutShift: {
                                // Flush before the hardware Enter terminal exit
                                // can unmount this row.
                                flushPendingTextCommit()
                                onKeyboardReturnCommit()
                            },
                            onMoveUp: {
                                keyboardNavigationController.onMoveUp?()
                            },
                            onMoveDown: {
                                keyboardNavigationController.onMoveDown?()
                            },
                            onEscapePressed: onKeyboardEscapePressed,
                            onTabPressed: onTabPressed,
                            onFocusRequested: {
                                onBeginTextEditing(segment.id)
                            },
                            onDoubleTapSelection: {
                                range,
                                anchorScreenRect,
                                protectedTextScreenRect in
                                guard SubtitleProofreadingPolicy.wordRange(
                                    validating: range,
                                    in: draftText
                                ) != nil else {
                                    return
                                }
                                onRequestProofreading(
                                    SubtitleProofreadingRequest(
                                        segmentID: segment.id,
                                        sourceText: draftText,
                                        sourceRevision: subtitlesRevision,
                                        wordRange: range,
                                        anchorScreenRect: anchorScreenRect,
                                        protectedTextScreenRect: protectedTextScreenRect
                                    )
                                )
                            },
                            onScribbleDidFinishWord: {
                                range,
                                anchorScreenRect,
                                protectedTextScreenRect in
                                guard SubtitleProofreadingPolicy.wordRange(
                                    validating: range,
                                    in: draftText
                                ) != nil else {
                                    return
                                }
                                let seed = currentProofreadingFindings
                                    .filter {
                                        $0.lineProposal == nil
                                            && NSIntersectionRange($0.wordRange, range).length > 0
                                    }
                                    .flatMap(\.suggestions)
                                onRequestScribbleCandidateChips(
                                    ScribbleCandidateChipsRequest(
                                        segmentID: segment.id,
                                        sourceText: draftText,
                                        sourceRevision: subtitlesRevision,
                                        wordRange: range,
                                        anchorScreenRect: anchorScreenRect,
                                        protectedTextScreenRect: protectedTextScreenRect,
                                        seedProofreadingCandidates: seed
                                    )
                                )
                            },
                            // The editing field draws spelling marks only;
                            // a line proposal is offered on the resting row.
                            proofreadingFindings: currentProofreadingFindings
                                .filter { $0.lineProposal == nil },
                            proofreadingUnderlineColor:
                                editorInterfaceSettings.palette.destructiveAccent,
                            onMarkedWordTap: onRequestProofreading,
                            allowsFocusAcquisition: isEditingText && !shouldSuppressTextFocus,
                            keepsKeyboardLocked: false,
                            emphasisMenu: subtitleEmphasisEditMenu
                        )
                            .onAppear {
                                PencilEditEntryDiagnostics.recordEditingRowMounted(
                                    segmentID: segment.id,
                                    surface: "subtitle_editor",
                                    accessibilityID:
                                        "field.subtitle_segment_text.\(displayIndex)"
                                )
                            }
                            .frame(
                                maxWidth: .infinity,
                                minHeight: 20,
                                maxHeight: EditorTextScaleMetrics.editorTextInputMaxHeight(
                                    for: editorInterfaceSettings,
                                    lineCount: displayedLineCount
                                ),
                                alignment: SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(
                                    isEditing: isEditingText
                                )
                            )
                            // CMP015C-D A11Y-14: the text view names its subtitle.
                            // Proofreading suggestions stay the UIKit custom
                            // actions set by `SubtitleMultilineTextInputView`.
                            .accessibilityLabel(
                                appUILocalization.subtitleEditorA11yText(
                                    .textFieldLabel,
                                    ["number": "\(displayIndex)"]
                                )
                            )
                            .accessibilityHint(
                                appUILocalization.subtitleEditorA11yText(.textFieldHint)
                            )
                            .accessibilityIdentifier("field.subtitle_segment_text.\(displayIndex)")
                    } else {
                        ZStack(alignment: .leading) {
                            // CMP015C-D A11Y-01/02: the lines are one element that
                            // names the whole row, carries the selected state and
                            // offers the double-tap menu's commands as actions.
                            subtitleRowAccessibilityElement(subtitleEditorDisplayText)
                            .accessibilityIdentifier("label.subtitle_segment_text.\(displayIndex)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .overlay {
                                SubtitleEditorTextTapRecognizerOverlay(
                                    onSingleTap: {
                                        handleSubtitleTextTap(count: 1)
                                    },
                                    onDoubleTap: { location, view in
                                        guard let request = SubtitleProofreadingTextHitLayout.request(
                                            segmentID: segment.id,
                                            sourceText: draftText,
                                            sourceRevision: subtitlesRevision,
                                            displayLines: subtitleEditorTextLayout.displayLines,
                                            font: UIFont.systemFont(
                                                ofSize: EditorTextScaleMetrics.editorFontSize(
                                                    for: editorInterfaceSettings
                                                ),
                                                weight: subtitleTextUIFontWeight
                                            ),
                                            textAlignment: .natural,
                                            lineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing,
                                            location: location,
                                            in: view
                                        ) else {
                                            return
                                        }
                                        onRequestProofreading(request)
                                    }
                                )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(allowsContentEditing)
                            }
                            if !currentProofreadingFindings.isEmpty {
                                SubtitleProofreadingMarkedWordsOverlay(
                                    segmentID: segment.id,
                                    sourceText: draftText,
                                    sourceRevision: subtitlesRevision,
                                    displayLines:
                                        subtitleEditorTextLayout.displayLines,
                                    findings: currentProofreadingFindings,
                                    font: UIFont.systemFont(
                                        ofSize: EditorTextScaleMetrics.editorFontSize(
                                            for: editorInterfaceSettings
                                        ),
                                        weight: subtitleTextUIFontWeight
                                    ),
                                    textAlignment: .natural,
                                    lineSpacing:
                                        SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing,
                                    lineHeight: subtitleDisplayLineHeight,
                                    underlineColor:
                                        editorInterfaceSettings.palette.destructiveAccent,
                                    lineProposalColor:
                                        editorInterfaceSettings.palette.accentPrimary,
                                    onRequestProofreading: onRequestProofreading
                                )
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(allowsContentEditing)
                                .accessibilityHidden(!allowsContentEditing)
                            }
                        }
                    }
                }
                    .frame(
                        maxWidth: .infinity,
                        alignment: SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(
                            isEditing: isEditingText
                        )
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 8)

            // The marker/warning pair is a fixed two-slot cluster.  A lone
            // glyph occupies the right-most slot; both surfaces read the same
            // pure policy so release from a drag cannot shift it sideways.
            //
            // Owner (07-29) 3 — "자막로그가 팝업으로 빠졌으니 자막을 더 길게
            // 표시해": the edit-log column is no longer drawn per row. It stays
            // reachable in the highlight popup (`subtitleHighlightFullTextOverlay`
            // renders it in the same trailing column), and its 68pt + 16pt gap
            // go back to the subtitle text via `subtitleTextFixedLaneBudget`.
            // The scrub transcript surface drops it in the same commit —
            // dropping it on one surface only would re-open mismatch #9b, where
            // releasing a drag made the label appear out of nowhere.
            HStack(spacing: SubtitleEditorRowTrailingLanePolicy.elementSpacing) {
                ForEach(
                    Array(
                        SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                            hasMarker: !markerFramesInSegment.isEmpty,
                            hasWarning: !segment.isGap && !warningDetails.isEmpty
                        ).enumerated()),
                    id: \.offset
                ) { _, slot in
                    markerWarningTrailingSlot(slot)
                }

                SubtitleEditorCircularDeleteButton(
                    // Read-only zoom ignores the tap (`allowsHitTesting` below),
                    // so it must also look disabled (RVD928V250 #9).
                    isEnabled: allowsContentEditing
                        && (selectionChromeRole == .selected || selectionChromeRole == .overlapSelected),
                    hitRegion: trailingClusterHitRegions[.deleteControl] ?? .unexpanded,
                    accessibilityID: "button.subtitle_segment_delete.\(displayIndex)",
                    accessibilityLabelText: SubtitleEditorRowAccessibility.deleteLabel(
                        appUILocalization,
                        displayIndex: displayIndex,
                        isSilence: false
                    ),
                    action: {
                        onDeleteRow(segment.id)
                    }
                )
            }
            .allowsHitTesting(allowsContentEditing)
            .padding(.trailing, TaptionDesignMetrics.hairlineSpacing)
        }
    }

    @ViewBuilder
    private func markerWarningTrailingSlot(
        _ slot: SubtitleEditorMarkerWarningTrailingClusterPolicy.Slot
    ) -> some View {
        switch slot {
        case .markerFlag:
            markerFlagBadge
        case .warningIcon:
            subtitleWarningTriangleButton
        case .empty:
            Color.clear
                .frame(width: SubtitleEditorRowWarningPresentation.reservedWidth, height: 1)
                .accessibilityHidden(true)
        }
    }

    /// Owner P2/P4 + 07-17: a checkered-flag badge shown on the trailing edge
    /// of a subtitle row that contains one or more markers. A tap opens the
    /// earliest marker's memo (owner 07-17 — replaced the P3 playhead jump);
    /// a long-press opens the delete confirmation (P4). Multiple markers
    /// collapse onto one flag with a count badge (P2).
    @ViewBuilder
    var markerFlagBadge: some View {
        if !markerFramesInSegment.isEmpty {
            let badgeCount = SubtitleRowMarkerPresentationPolicy.badgeCount(
                forMarkerFrames: markerFramesInSegment
            )
            HStack(spacing: 2) {
                Image(systemName: TimelineMarker.iconSystemName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(markerFlagColor)
                    // WCAG 1.4.1 (UXD015H cue 5): kind badge, same policy as
                    // the timeline markers; an overlay, so layout is unchanged.
                    .overlay(alignment: .bottomTrailing) {
                        TimelineMarkerKindCueBadge(
                            kind: markerForSegment?.contentKind ?? .unannotated,
                            color: markerFlagColor
                        )
                        .offset(x: 3, y: 2)
                    }
                if let badgeCount {
                    Text("\(badgeCount)")
                        .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(EditorChromePalette.opaqueFillInk(on: markerFlagColor))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(markerFlagColor))
                }
            }
            // The flag owns the same fixed trailing column as the overlap/lint
            // warning, so either icon lands on one vertical center line.
            .fixedSize(horizontal: true, vertical: false)
            .frame(width: SubtitleEditorRowWarningPresentation.reservedWidth)
            .frame(minHeight: 30)
            .contentShape(Rectangle())
            // A11YT019: finger region grows without moving the 14pt column;
            // the policy stops it at the midpoint to the warning triangle.
            .subtitleEditorExpandedHitTarget(
                trailingClusterHitRegions[.markerFlag] ?? .unexpanded
            )
            // The row background also owns a selection tap. Give the marker
            // flag an exclusive high-priority gesture so a flag on a second
            // row opens its memo directly instead of being consumed as another
            // subtitle-row selection.
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.45)
                    .exclusively(before: TapGesture())
                    .onEnded { result in
                        switch result {
                        case .first:
                            isMarkerDeleteDialogPresented = true
                        case .second:
                            activateMarkerFlag()
                        }
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleRowMarkerFlagTitle))
            // CMP015C-D A11Y-09: the flag is a button for assistive technology
            // too. Activation opens the memo (the tap); the long press that
            // opens the delete confirmation is the named action.
            .accessibilityValue(
                SubtitleEditorRowAccessibility.markerValue(
                    appUILocalization,
                    count: markerFramesInSegment.count
                )
            )
            .accessibilityHint(
                appUILocalization.subtitleEditorA11yText(.markerHint)
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                activateMarkerFlag()
            }
            .accessibilityAction(
                named: Text(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle))
            ) {
                isMarkerDeleteDialogPresented = true
            }
            .accessibilityIdentifier("button.subtitle_segment_marker_flag.\(displayIndex)")
        }
    }

    var markerFlagColor: Color {
        editorInterfaceSettings.palette.markerFlagAccent(
            for: markerForSegment?.contentKind ?? .unannotated
        )
    }

    /// A11YT019: one policy call per row decides how far each trailing control
    /// may grow its finger region. Vertical growth is bounded by this row's
    /// own height so a row never claims a point inside its neighbour row.
    var trailingClusterHitRegions:
        [SubtitleEditorTouchTargetPolicy.TrailingControl: SubtitleEditorTouchTargetPolicy.HitRegion] {
        SubtitleEditorTouchTargetPolicy.trailingClusterHitRegions(
            rowHeight: rowHeight,
            hasMarker: !markerFramesInSegment.isEmpty,
            hasWarning: !segment.isGap && !warningDetails.isEmpty,
            isSilence: showsIdleSilenceRow
        )
    }

    /// Owner (07-29) 1-C: the warning triangle now sits directly ahead of the
    /// source label instead of between the marker flag and Del. Its slot stays
    /// reserved even when the row has no warning so the label column cannot
    /// shift between a warned and an unwarned row.
    @ViewBuilder
    var subtitleWarningTriangleButton: some View {
        if !segment.isGap && !warningDetails.isEmpty {
            Button {
                isWarningPopoverPresented = true
                DispatchQueue.main.async {
                    onShowWarnings(
                        segment.id,
                        displayIndex,
                        warningDetails.map(\.englishText)
                    )
                }
            } label: {
                subtitleWarningTriangleIcon
                    // A11YT019: the 14pt triangle keeps its column; only the
                    // finger region grows, bounded by its cluster neighbours.
                    .subtitleEditorExpandedHitTarget(
                        trailingClusterHitRegions[.warningIcon] ?? .unexpanded
                    )
            }
            .buttonStyle(.plain)
            // Owner (07-29) 2: the popup itself is no longer attached here.
            // `SubtitleEditorRowWarningPopoverPlacement.anchor` moved it onto
            // the whole row so it opens directly above the highlighted
            // caption instead of beside a 14pt triangle.
            .accessibilityLabel(
                appUILocalization.text(AppUIStrings.showSubtitleWarningsAccessibilityTitle)
            )
            .accessibilityHint(
                appUILocalization.subtitleEditorA11yText(.warningHint)
            )
            .accessibilityValue(
                warningDetails
                    .map {
                        "\($0.localizedTitle(using: appUILocalization)). "
                            + $0.localizedDetail(using: appUILocalization)
                    }
                    .joined(separator: "\n")
            )
            .accessibilityIdentifier("warning.subtitle_segment.\(displayIndex)")
        } else {
            Color.clear
                .frame(
                    width: SubtitleEditorRowWarningPresentation.reservedWidth,
                    height: 1
                )
                .accessibilityHidden(true)
        }
    }

    var subtitleWarningTriangleIcon: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(
                size: SubtitleEditorRowWarningPresentation.iconPointSize,
                weight: .bold
            ))
            .foregroundStyle(subtitleWarningTriangleColor)
            .frame(width: SubtitleEditorRowWarningPresentation.reservedWidth)
    }

    var subtitleWarningTriangleColor: Color {
        SubtitleEditorRowWarningPresentation.severity(
            isTimingOverlapping: isTimingOverlapping,
            details: warningDetails
        ) == .critical
            ? overlapAccent
            : editorInterfaceSettings.palette.clipEmphasisAccent
    }

    var subtitleSourceLabelText: String? {
        SubtitleEditLogDisplayPolicy.displayText(
            forSource: segment.detail,
            hasUnsavedTimingChange: hasUnsavedTimingChange,
            hasUnsavedTextChange: hasUnsavedTextChange
        )
    }

    var subtitleSourceContextText: String? {
        guard subtitleSourceLabelText != nil else {
            return nil
        }
        return SubtitleEditLogDisplayPolicy.contextText(for: segment, fps: fps)
    }

    var subtitleSourceLabelColor: Color {
        isTimingOverlapping
            ? overlapAccent.opacity(0.86)
            : editorInterfaceSettings.palette.chromeInk(0.62)
    }

    /// Owner (07-29) 1-C: fixed-width trailing column, right-aligned.
    ///
    /// Owner (07-29) 3: this is now the POPUP's column, not the row's. The
    /// shipping row stopped drawing it so the subtitle text could have the
    /// width back; `subtitleHighlightFullTextOverlay` is its only caller, which
    /// is also where the `label.subtitle_segment_edit_log` accessibility
    /// element now lives.
    var subtitleSourceLabelView: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(subtitleSourceLabelText.map { appUILocalization.text($0) } ?? "")
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
            if let subtitleSourceContextText {
                Text(subtitleSourceContextText)
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
            }
        }
            .foregroundStyle(subtitleSourceLabelColor)
            .lineLimit(1)
            .minimumScaleFactor(0.62)
            .truncationMode(.tail)
            .frame(
                width: SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth,
                alignment: .trailing
            )
            .accessibilityIdentifier("label.subtitle_segment_edit_log.\(displayIndex)")
    }

    var rendersHighlightFullTextOverlay: Bool {
        SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            isHighlightedSubtitle: showsHighlightFullTextOverlay,
            isEditingThisRowText: isEditingText,
            isGap: segment.isGap,
            hasText: !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
    }

    /// Owner (07-29) 1-B: the in-place full-text overlay for the playhead row
    /// in edit mode.
    ///
    /// Chosen shape: the overlay reuses the row's own geometry — same leading
    /// edge as the text lane, same font, same line spacing, same background —
    /// and simply drops the per-line `lineLimit(1)/truncationMode(.tail)` the
    /// row applies. Short rows therefore render pixel-identical to the row
    /// underneath (zero visual movement, "이질감 없음"); only text that genuinely
    /// does not fit grows downward over the neighbouring rows. A separate
    /// floating card was rejected because it would move the reading position,
    /// and pure horizontal overflow was rejected because the panel's scroll
    /// view clips it, so the tail would still be unreadable.
    var subtitleHighlightFullTextOverlay: some View {
        HStack(alignment: .center, spacing: SubtitleEditorPanelLayoutMetrics.rowLaneSpacing) {
            if showsTimeTags {
                Color.clear.frame(width: timeTagColumnWidth, height: 1)
            }
            SubtitleEditorSynchronizedTextView(
                segmentID: segment.id,
                text: draftText,
                store: keyboardNavigationController.textSynchronizationStore,
                font: .systemFont(
                    ofSize: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
                    weight: SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(editModeRowEmphasis)
                        ? .semibold : .regular
                ),
                textColor: UIColor(subtitleTextColor),
                lineHeight: subtitleDisplayLineHeight,
                lineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            // Owner (07-29) 1-C(5): the overlay repeats the row's trailing
            // group in the same order and the same columns, so the popup and
            // the row cannot read as two different layouts.
            subtitleWarningTriangleIcon
                .opacity(warningDetails.isEmpty || segment.isGap ? 0 : 1)
            // Owner (07-29) 3: the edit log lives here now — one definition,
            // shared with the (removed) row column, so the popup keeps the
            // exact typography and the accessibility element the row used to
            // carry.
            if editorInterfaceSettings.showsSubtitleEditLog {
                subtitleSourceLabelView
            }
            Color.clear
                .frame(
                    width: SubtitleEditorDeleteControlVisualContract.hitTargetSize + 2,
                    height: 1
                )
        }
        .padding(.vertical, TaptionDesignMetrics.hairlineSpacing)
        .background(subtitleHighlightFullTextOverlayBackground)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .accessibilityIdentifier("overlay.subtitle_highlight_full_text.\(displayIndex)")
    }

    var subtitleHighlightFullTextOverlayBackground: some View {
        ZStack {
            editorInterfaceSettings.palette.panelBackground
            rowBackground
            if selectionChromeRole == .selected {
                editorInterfaceSettings.palette.subtitleEditorSelectionFill
            }
        }
    }

    var silenceRow: some View {
        let display = timeLabelDisplay
        return HStack(alignment: .center, spacing: 8) {
            if showsTimeTags {
                HStack(alignment: .center, spacing: timeTagCellSpacing) {
                    if let startText = display.startText {
                        Button {
                            handleTimeTagTap()
                        } label: {
                            timeTagTextCell(startText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            appUILocalization.subtitleEditorA11yText(.silenceStartLabel)
                        )
                        .accessibilityValue(startText)
                        .accessibilityIdentifier("button.subtitle_gap_start_select.\(displayIndex)")
                    }

                    if let endText = display.endText {
                        Button {
                            handleTimeTagTap()
                        } label: {
                            HStack(alignment: .center, spacing: timeTagCellSpacing) {
                                if display.showsDivider {
                                    timeTagDivider
                                }

                                timeTagTextCell(endText)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            appUILocalization.subtitleEditorA11yText(.silenceEndLabel)
                        )
                        .accessibilityValue(endText)
                        .accessibilityIdentifier("button.subtitle_gap_end_select.\(displayIndex)")
                    }
                }
                .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset)
                .frame(width: timeTagColumnWidth, alignment: .center)
                .overlay {
                    if display.showsAnyLabel {
                        timeTagPairFrameBorder
                    }
                }
            }

            Spacer(minLength: 8)

            // Owner batch 2026-08-04 #1: the "Row" / "Cap" labeled buttons are
            // gone; one red "+" before "x" converts this silence segment into
            // a subtitle through the existing "New subtitle" placeholder path,
            // identically to the segments-lane "+".
            // Owner 2026-08-04 2nd pass: "+" converts on tap regardless of row
            // selection (a disabled-until-selected "+" read as a dead button).
            //
            // Owner 2026-08-04 #6: the "+" now takes the warning triangle's
            // column instead of hugging "x", so a silence row and a subtitle row
            // put their trailing glyph on the same vertical line — and, per
            // `SubtitleEditorSilenceAddControlSlot`, so the retained transcript's
            // painted "+" lands exactly on this button (owner defect #5).
            HStack(spacing: SubtitleEditorRowTrailingLanePolicy.elementSpacing) {
                // Marker slot of the fixed two-slot cluster. A gap row carries
                // no marker flag, but the slot stays reserved so the "+" cannot
                // slide sideways relative to a subtitle row's warning icon.
                Color.clear
                    .frame(
                        width: SubtitleEditorSilenceAddControlSlot.columnWidth,
                        height: 1
                    )
                    .accessibilityHidden(true)

                // Owner 2026-08-05: explicit enablement instead of a hard-coded
                // `true`. The promoted retained transcript paints and owns this
                // glyph (owner defect #5), which is why a read-only panel does
                // NOT disable it there; in the legacy topology the live row is
                // the visible surface and a read-only panel really does refuse
                // the tap, so the control says so.
                SubtitleEditorCircularAddButton(
                    state: SubtitleEditorSilenceAddEnablementPolicy.state(
                        isGap: segment.isGap,
                        allowsContentEditing: allowsContentEditing,
                        paintedGlyphIsOwnedByRetainedSurface:
                            SubtitleEditorScrubSurfacePromotionPolicy.isPromotedInProcess
                    ),
                    isVisuallyActive: SoleSilenceRowAddPolicy.drawsActiveAdd(
                        isSelectedOrFocused: selectionChromeRole == .selected
                            || selectionChromeRole == .overlapSelected,
                        isSoleSilenceRow: isSoleSilenceRow
                    ),
                    hitRegion: trailingClusterHitRegions[.silenceAdd] ?? .unexpanded,
                    accessibilityID: "button.silence_segment_add_row.\(displayIndex)",
                    action: { onAddSubtitleFromSilenceSegment(segment) }
                )

                SubtitleEditorCircularDeleteButton(
                    isEnabled: selectionChromeRole == .selected || selectionChromeRole == .overlapSelected,
                    hitRegion: trailingClusterHitRegions[.deleteControl] ?? .unexpanded,
                    accessibilityID: "button.silence_segment_delete.\(displayIndex)",
                    accessibilityLabelText: SubtitleEditorRowAccessibility.deleteLabel(
                        appUILocalization,
                        displayIndex: displayIndex,
                        isSilence: true
                    ),
                    action: { onDeleteSilenceSegment(segment) }
                )
            }
            .padding(.trailing, TaptionDesignMetrics.hairlineSpacing)
        }
    }

    var subtitleTimeTagButton: some View {
        Button {
            handleTimeTagTap()
        } label: {
            timeTagPairView
                .frame(width: timeTagColumnWidth, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Owner (build 38): a read-only overview zoom must not take this
        // control away — `SubtitleEditorTimeTagInteractionPolicy`. Without the
        // second term the tap fell through to the row background, which
        // selects the row and explains the owner's nine dead taps exactly.
        .allowsHitTesting(allowsContentEditing || allowsTimeTagInteraction)
        // CMP015C-D A11Y-04: the button edits the timing; it never merely
        // "selects the row". The value carries both times even when the tag
        // shows only the start.
        .accessibilityLabel(
            appUILocalization.subtitleEditorA11yText(.timeEditLabel)
        )
        .accessibilityValue(
            SubtitleEditorRowAccessibility.timeRangeValue(
                appUILocalization,
                startText: accessibilityStartText,
                endText: accessibilityEndText
            )
        )
        .accessibilityHint(
            appUILocalization.subtitleEditorA11yText(.timeEditHint)
        )
        .accessibilityIdentifier("button.subtitle_segment_select.\(displayIndex)")
    }

    var speakerIconLane: some View {
        VStack(alignment: .center, spacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing) {
            let assignments = currentSpeakerAssignments
            ForEach(visibleSpeakerLineIndexes, id: \.self) { index in
                speakerBadge(lineIndex: index, speakerID: assignments[index])
            }
        }
        .frame(width: speakerIconLaneWidth, alignment: .center)
    }

    /// Owner (07-26): tapping the row's "S1" speaker badge opens a direct
    /// speaker-selection popover instead of blind-cycling to the next slot.
    /// Selecting an entry reassigns only this row's speaker attribution —
    /// subtitle timing, text and row count never change.
    @ViewBuilder
    func speakerBadge(lineIndex: Int, speakerID: String?) -> some View {
        SubtitleRowSpeakerBadgeButton(
            displayIndex: displayIndex,
            lineIndex: lineIndex,
            speaker: speakerID,
            isActive: isActive,
            iconWidth: speakerIconWidth,
            lineHeight: subtitleDisplayLineHeight,
            lineCount: visibleSpeakerLineIndexes.count,
            subtitleStyleSettings: subtitleStyleSettings,
            isPremiumActive: isPremiumActive,
            action: {
                // IMPORTANT!! Do not retarget selection/edit mode before
                // presenting this picker. On iPad that can remove the popover
                // anchor during presentation and abort the app.
                //
                // Owner 2026-08-04 #12 — "팝업 반응이 느려 240hz 예산 안에서
                // 뜨게 수정". The state write was already synchronous on the
                // tap's own main-actor turn; what the owner saw was UIKit's
                // popover PRESENTATION animation (~0.3s spring) between that
                // write and the first visible pixel. `disablesAnimations`
                // makes SwiftUI present the popover unanimated, so the card is
                // on screen at the next display refresh instead of easing in
                // over ~18 frames. No async hop is introduced here: adding one
                // would move the write off the input frame and break the
                // callback-visibility contract.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    speakerPickerLineIndex = lineIndex
                }
            }
        )
        .taptionPopupMenu(
            title: appUILocalization.text(AppUIStrings.speakerMenuTitle),
            systemImage: "person.crop.circle",
            isPresented: Binding(
                get: { speakerPickerLineIndex == lineIndex },
                set: { presented in
                    if presented {
                        speakerPickerLineIndex = lineIndex
                    } else if speakerPickerLineIndex == lineIndex {
                        speakerPickerLineIndex = nil
                    }
                }
            ),
            identifier: "subtitle_row.speaker_menu"
        ) {
            SubtitleRowSpeakerPickerView(
                currentSpeaker: speakerID,
                subtitleStyleSettings: subtitleStyleSettings,
                isPremiumActive: isPremiumActive,
                onSelect: { selectedSpeakerID in
                    speakerPickerLineIndex = nil
                    // Dismiss the iPad popover before the model update
                    // selects/rebuilds the target row.
                    DispatchQueue.main.async {
                        postSpeakerAssignment(
                            selectedSpeakerID,
                            lineIndex: lineIndex
                        )
                    }
                },
                typingEffectActions: SubtitleEditorRowAccessibility.speakerPopupTypingEffectActions(
                    isGap: segment.isGap
                ),
                onTypingEffectAction: { action in
                    // Close the speaker popup first; the settings popup
                    // opens after it, through the popup's dismissal hand-off.
                    speakerPickerLineIndex = nil
                    performRowContextAction(action)
                }
            )
        }
    }

    /// The picked assignment travels over the typed notification because the
    /// row cannot reach the view model through the concurrently owned panel
    /// signature. Observed by `ContentView`, applied by
    /// `ContentViewModel.assignSpeaker` (single-row speaker change + undo).
    func postSpeakerAssignment(_ speakerID: String?, lineIndex: Int) {
        NotificationCenter.default.post(
            name: SubtitleRowSpeakerAssignmentNotification.name,
            object: nil,
            userInfo: SubtitleRowSpeakerAssignmentNotification.userInfo(
                segmentID: segment.id,
                speakerID: speakerID,
                lineIndex: lineIndex,
                lineCount: currentSpeakerAssignments.count
            )
        )
    }

    var currentSpeakerAssignments: [String?] {
        segment.resolvedSpeakerLineAssignments(
            lineCount: SubtitleMultilineTextPolicy.explicitLineCount(
                for: draftText
            )
        )
    }

    /// Raw explicit-line indexes that the displayed text keeps (blank lines at
    /// either end are trimmed there), clamped to the resolved assignments.
    var visibleSpeakerLineIndexes: Range<Int> {
        SubtitleEditorSpeakerLaneLayout.visibleAssignmentIndexes(
            for: draftText,
            assignmentCount: currentSpeakerAssignments.count
        )
    }

    var displayedLineCount: Int {
        subtitleEditorTextLayout.displayLines.count
    }

    var currentProofreadingFindings: [SubtitleProofreadingFinding] {
        proofreadingFindings.filter {
            $0.segmentID == segment.id
                && $0.sourceRevision == subtitlesRevision
                && $0.sourceText == draftText
                && SubtitleProofreadingPolicy.wordRange(
                    validating: $0.wordRange,
                    in: draftText
                ) != nil
        }
    }

    var subtitleEditorDisplayMaxLineCount: Int {
        SubtitleEditorSpeakerLaneLayout.displayMaxLineCount(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        )
    }

    var subtitleEditorDisplayText: some View {
        let displayLines = subtitleEditorTextLayout.displayLines
        let showsLowConfidence = showsLowConfidenceHighlight
        return VStack(alignment: .leading, spacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing) {
            ForEach(Array(displayLines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .underline(showsLowConfidence, pattern: .dot)
                    .foregroundStyle(showsLowConfidence ? lowConfidenceTextColor : subtitleTextColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, minHeight: subtitleDisplayLineHeight, alignment: .leading)
            }
        }
        .font(
            .system(
                size: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
                // Owner (07-30): edit-mode selected row renders bold.
                weight: subtitleTextFontWeight,
                design: .default
            )
        )
    }

    var rowHeight: CGFloat {
        subtitleEditorTextLayout.rowHeight
    }

    var subtitleEditorTextLayout: SubtitleEditorRowTextLayout {
        textLayoutCache.resolve(
            text: draftText,
            width: textLayoutWidth,
            fontSize: EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings),
            displayScale: textLayoutDisplayScale,
            maxLines: subtitleEditorDisplayMaxLineCount,
            isGap: segment.isGap,
            settings: editorInterfaceSettings
        )
    }

    var rowBackground: Color {
        if segment.isGap {
            return editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.72)
        }
        if isTimingOverlapping {
            return overlapAccent.opacity(0.10)
        }
        return displayIndex.isMultiple(of: 2) ? Color.clear : editorInterfaceSettings.palette.rowAlternateFill
    }

    // Owner (07-30, build 668 sweep): edit-mode row emphasis. Selected row =
    // bold subtitle text + bold time tags; non-selected rows = muted gray base
    // ink. Pure style — selection, focus and caret behaviour are untouched, and
    // normal mode resolves `.standard` (today's weights and inks exactly).
    var editModeRowEmphasis: SubtitleEditorEditModeRowEmphasisPolicy.RowEmphasis {
        SubtitleEditorEditModeRowEmphasisPolicy.emphasis(
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            selectionChromeRole: selectionChromeRole
        )
    }

    var subtitleTextFontWeight: Font.Weight {
        SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(editModeRowEmphasis)
            ? .semibold
            : .regular
    }

    var subtitleTextUIFontWeight: UIFont.Weight {
        SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(editModeRowEmphasis)
            ? .semibold
            : .regular
    }

    var timeTagFontWeight: Font.Weight {
        SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldTimeTags(editModeRowEmphasis)
            ? .bold
            : .semibold
    }

    var timeTagColor: Color {
        let role = SubtitleEditorRowColorPolicy.timeTagRole(
            isTimingOverlapping: isTimingOverlapping,
            hasUnsavedTimingChange: hasUnsavedTimingChange,
            isGap: segment.isGap
        )
        if SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(editModeRowEmphasis, role: role) {
            return editorInterfaceSettings.palette.mutedText
        }
        if role == .base {
            let palette = editorInterfaceSettings.palette
            return selectionChromeRole == .selected ? palette.selectedTimeText : palette.secondaryText
        }
        return color(for: role)
    }

    var subtitleTextColor: Color {
        let role = SubtitleEditorRowColorPolicy.subtitleTextRole(
            isTimingOverlapping: isTimingOverlapping,
            hasUnsavedTextChange: hasUnsavedTextChange,
            hasRecognizedVoiceInputText: VoiceInputPlaceholderPolicy.isRecognizedTranscript(segment),
            hasTypingEffect: subtitleTypingEffect.contains(segment.id)
        )
        if SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(editModeRowEmphasis, role: role) {
            return editorInterfaceSettings.palette.mutedText
        }
        return color(for: role)
    }

    /// R5 — the grey/dotted low-confidence review treatment applies only to an
    /// untouched, non-overlapping recognized row, so it never masks the overlap
    /// or unsaved-edit colors, which carry more urgent meaning.
    var showsLowConfidenceHighlight: Bool {
        isLowConfidence
            && !segment.isGap
            && !isTimingOverlapping
            && !hasUnsavedTextChange
    }

    var lowConfidenceTextColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color(red: 0.42, green: 0.45, blue: 0.50)
            : Color.white.opacity(0.45)
    }

    var overlapAccent: Color {
        editorInterfaceSettings.palette.destructiveAccent
    }

    var unsavedTimingAccent: Color {
        editorInterfaceSettings.palette.accentWarning
    }

    var unsavedTextAccent: Color {
        editorInterfaceSettings.palette.accentWarning
    }

    var selectionChromeRole: SubtitleEditorRowSelectionChromeRole {
        SubtitleEditorRowColorPolicy.selectionChromeRole(
            isActive: isActive,
            isSelected: isSelected,
            isTimingOverlapping: isTimingOverlapping
        )
    }

    func color(for role: SubtitleEditorRowTextRole) -> Color {
        switch role {
        case .base:
            return segment.isGap ? editorInterfaceSettings.palette.mutedText : editorInterfaceSettings.palette.rowBaseText
        case .silenceTimeTag:
            return editorInterfaceSettings.palette.secondaryText
        case .overlap:
            return overlapAccent.opacity(0.96)
        case .unsavedTiming:
            return unsavedTimingAccent
        case .unsavedText:
            return unsavedTextAccent
        case .recognizedVoiceInputText:
            return editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
        case .typingEffect:
            return editorInterfaceSettings.palette.typingEffectTextAccent
        }
    }

    var timeTagPairFrameBorder: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .stroke(editorInterfaceSettings.palette.border.opacity(0.5), lineWidth: 0.8)
    }

    var timeTagCellSpacing: CGFloat {
        SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing
    }

    var timeTagDividerWidth: CGFloat {
        0.8
    }

    var timeTagCellWidth: CGFloat {
        SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: timeTagColumnWidth,
            visibleCellCount: visibleTimeTagCellCount,
            spacing: timeTagCellSpacing,
            dividerWidth: timeTagDividerWidth
        )
    }

    func timeTagTextCell(_ text: String) -> some View {
        Text(text)
            // Render the timestamp 2pt smaller than the editor row text so the
            // start/end times fit their reserved column instead of truncating
            // to "…" (owner 349). The -2 is applied only to the glyph; the cell
            // width still derives from the full timeTagFontSize, so the smaller
            // digits gain headroom.
            // Owner (07-30): edit-mode selected row bolds the time tags too
            // ("타임태그까지 볼드"); every other case keeps semibold.
            // Owner batch 2026-08-04 #9c: the mono face routes through the
            // shared timecode metric instead of a per-view design literal.
            .font(TaptionTypographyMetrics.timecodeFont(
                size: UIDevice.current.userInterfaceIdiom == .phone
                    ? SubtitleEditorPanelLayoutMetrics.timeTagFontSize(timeTagFontSize, isPhone: true) - 1
                    : timeTagFontSize - 2,
                weight: timeTagFontWeight
            ))
            .monospacedDigit()
            .foregroundStyle(timeTagColor)
            .frame(width: timeTagCellWidth, alignment: .center)
            .lineLimit(1)
    }

    var timeTagPairView: some View {
        let display = timeLabelDisplay
        return HStack(alignment: .center, spacing: timeTagCellSpacing) {
            if let startText = display.startText {
                timeTagTextCell(startText)
            }
            if display.showsDivider {
                timeTagDivider
            }
            if let endText = display.endText {
                timeTagTextCell(endText)
            }
        }
        .padding(.horizontal, SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset)
        .frame(width: timeTagColumnWidth, alignment: .center)
        .overlay {
            if display.showsAnyLabel {
                timeTagPairFrameBorder
            }
        }
    }

    var timeTagFontSize: CGFloat {
        EditorTextScaleMetrics.editorFontSize(for: editorInterfaceSettings)
    }

    var visibleTimeTagCellCount: Int {
        let display = timeLabelDisplay
        return [display.startText, display.endText].compactMap { $0 }.count
    }

    var timeTagColumnWidth: CGFloat {
        // Owner B2: when the user hides both start and end, the time column
        // collapses so the text/edit lane reclaims the space. Follow-up: with
        // only one cell shown the column narrows to a single cell instead of
        // leaving the hidden cell's width as a dead gap.
        // Owner (07-29) 3: shared with the text-wrap budget through
        // `renderedTimeTagColumnWidth`, so the lane the row draws and the width
        // the wrap assumed can never disagree.
        SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth(
            fontSize: timeTagFontSize,
            hidesCentiseconds: shouldHideTimeTagCentiseconds,
            visibleCellCount: visibleTimeTagCellCount,
            isPhone: UIDevice.current.userInterfaceIdiom == .phone
        )
    }

    var speakerIconLaneWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(fontSize: timeTagFontSize)
    }

    var speakerIconWidth: CGFloat {
        SubtitleEditorSpeakerLaneLayout.speakerIconWidth(fontSize: timeTagFontSize)
    }

    var subtitleDisplayLineHeight: CGFloat {
        SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: timeTagFontSize)
    }

    var shouldHideTimeTagCentiseconds: Bool {
        editorInterfaceSettings.textSizeStep >= 3
    }

    // Owner B2: resolves which start/end cells to show and whether each reads
    // as a clock or a frame number, driven by the interface settings.
    // Owner (07-29) 1-A: edit mode overrides the settings with start-only.
    var timeLabelDisplay: SubtitleRowTimeLabelPolicy.Display {
        SubtitleRowTimeLabelPolicy.display(
            startSeconds: segment.start,
            endSeconds: segment.end,
            fps: fps,
            rendersTimeTags: showsTimeTags,
            usesEditModeRowPresentation: usesEditModeRowPresentation,
            settingsShowsStart: editorInterfaceSettings.showsSubtitleStartTime,
            settingsShowsEnd: editorInterfaceSettings.showsSubtitleEndTime,
            format: editorInterfaceSettings.subtitleTimeDisplayFormat,
            includesCentiseconds: !shouldHideTimeTagCentiseconds
        )
    }

    var timeTagDivider: some View {
        Rectangle()
            .fill(editorInterfaceSettings.palette.mutedText.opacity(0.50))
            .frame(width: timeTagDividerWidth, height: max(22, timeTagFontSize * 1.82))
            .accessibilityHidden(true)
    }
}

/// Owner (07-29) 2: the subtitle warning popup.
///
/// Three owner changes over the previous version:
/// 1. it is anchored to the highlighted subtitle row and opens directly above
///    it (see `SubtitleEditorRowWarningPopoverPlacement`),
/// 2. every line is right-aligned,
/// 3. each reason explains *why* the caption was flagged and shows the
///    measured value beside the limit it broke.
///
/// The copy never lives here: each reason arrives as a catalog source template
/// plus its substitutions and is resolved through
/// `AppUILocalization.text(_:replacements:)`. Colors come from the palette
/// only, so the popup follows the dark/white theme without a literal.
struct SubtitleEditorRowWarningPopover: View {
    let warningDetails: [SubtitleWarningDetail]
    let isTimingOverlapping: Bool
    let severity: SubtitleEditorRowWarningPresentation.Severity

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .caption) private var dynamicTypeScale: CGFloat = 1

    private var accent: Color {
        severity == .critical
            ? editorInterfaceSettings.palette.destructiveAccent
            : editorInterfaceSettings.palette.clipEmphasisAccent
    }

    private var stackAlignment: HorizontalAlignment {
        SubtitleEditorRowWarningPopoverPlacement.alignment == .trailing
            ? .trailing
            : .leading
    }

    private var frameAlignment: Alignment {
        SubtitleEditorRowWarningPopoverPlacement.alignment == .trailing
            ? .trailing
            : .leading
    }

    private var textAlignment: TextAlignment {
        SubtitleEditorRowWarningPopoverPlacement.alignment == .trailing
            ? .trailing
            : .leading
    }

    var body: some View {
        let messageFontSize = SubtitleEditorRowWarningPresentation.messageFontSize(
            for: editorInterfaceSettings
        ) * dynamicTypeScale
        let localizedDiagnostics = warningDetails.map {
            (
                title: $0.localizedTitle(using: appUILocalization),
                detail: $0.localizedDetail(using: appUILocalization)
            )
        }
        ViewThatFits(in: .horizontal) {
            warningContent(
                messageFontSize: messageFontSize,
                localizedDiagnostics: localizedDiagnostics,
                hugsTextWidth: true
            )
            warningContent(
                messageFontSize: messageFontSize,
                localizedDiagnostics: localizedDiagnostics,
                hugsTextWidth: false
            )
        }
        .frame(
            maxWidth: SubtitleEditorRowWarningPresentation.maximumPopoverWidth,
            alignment: frameAlignment
        )
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .presentationBackground(Color.clear)
        // CMP015C-D A11Y-10: `.combine` already reads every title and detail;
        // a second `accessibilityValue` with the same text made VoiceOver say
        // each reason twice.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("popover.subtitle_warning")
    }

    /// Short warning cards must only occupy their text width. `ViewThatFits`
    /// selects this candidate while it fits the ceiling; a long localized
    /// reason selects the second candidate and wraps within that same ceiling.
    private func warningContent(
        messageFontSize: CGFloat,
        localizedDiagnostics: [(title: String, detail: String)],
        hugsTextWidth: Bool
    ) -> some View {
        VStack(alignment: stackAlignment, spacing: 8) {
            // Right-aligned rows put the icon after the title so the group
            // still terminates on the trailing edge.
            HStack(spacing: 6) {
                Text(appUILocalization.text(
                    isTimingOverlapping
                        ? AppUIStrings.subtitleErrorTitle
                        : AppUIStrings.subtitleWarningTitle
                ))
                    .font(.system(size: messageFontSize, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(accent)
            }
            .fixedSize(horizontal: hugsTextWidth, vertical: true)

            let advice = SubtitleEditorRowWarningPresentation.advice(
                isTimingOverlapping: isTimingOverlapping,
                hasDuplicate: warningDetails.contains(where: \.isAdjacentDuplicate)
            )
            if advice != .none {
                Text(appUILocalization.text(
                    advice == .timing ? AppUIStrings.subtitleErrorReviewDetail : AppUIStrings.subtitleWarningReviewDetail
                ))
                .font(.system(size: messageFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .multilineTextAlignment(textAlignment)
                .fixedSize(horizontal: hugsTextWidth, vertical: true)
            }

            // The reason list is the part that can grow. The owner allows a
            // tall popup but it must stay on one screen, so the list is
            // height-bounded and scrolls inside that bound.
            ScrollView(.vertical) {
                VStack(alignment: stackAlignment, spacing: 6) {
                    ForEach(Array(localizedDiagnostics.enumerated()), id: \.offset) { _, diagnostic in
                        VStack(alignment: stackAlignment, spacing: 2) {
                            Text(diagnostic.title)
                                .font(.system(size: messageFontSize, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            Text(diagnostic.detail)
                                .font(.system(size: messageFontSize, weight: .regular))
                                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        }
                        .multilineTextAlignment(textAlignment)
                        .fixedSize(horizontal: hugsTextWidth, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
                .fixedSize(horizontal: hugsTextWidth, vertical: true)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(
                maxHeight: SubtitleEditorRowWarningPopoverPlacement.maximumReasonListHeight
            )
            .background(
                editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
            )
        }
        .padding(12)
        .fixedSize(horizontal: hugsTextWidth, vertical: true)
    }
}

/// Owner batch 2026-08-04 #1: the red "+" on a silence row. Shares the delete
/// control's circular contract so the pair reads as one control family; the
/// glyph and stroke use the theme's destructive red per the owner spec.
///
/// Owner 2026-08-04 #6: its LAYOUT slot is the warning triangle's reserved
/// column (`SubtitleEditorSilenceAddControlSlot.columnWidth`), while the finger
/// target stays the delete control's 28pt square centered on that column.
///
/// The selected/current silence row keeps the strong ring and bold glyph.
/// Other silence rows stay tappable but use the theme's inactive color,
/// lighter stroke and shared subdued opacity. Every frame is shared by all
/// presentations, so selection changes never move the row. A genuinely
/// refused tap is recorded instead of silently doing nothing.
private struct SubtitleEditorCircularAddButton: View {
    let state: SubtitleEditorSilenceAddState
    let isVisuallyActive: Bool
    /// A11YT019 finger region from `SubtitleEditorTouchTargetPolicy`; the
    /// 28pt layout square and the 14pt column are unchanged.
    var hitRegion: SubtitleEditorTouchTargetPolicy.HitRegion = .unexpanded
    let accessibilityID: String
    let action: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var isEnabled: Bool { state.isEnabled }
    private var presentation: SubtitleEditorSilenceAddPresentation {
        .resolve(actionState: state, isVisuallyActive: isVisuallyActive)
    }

    var body: some View {
        Button(action: performAction) {
            ZStack {
                Circle()
                    .fill(editorInterfaceSettings.palette.popupBackground.opacity(0.92))
                if SubtitleEditorSilenceAddIconStyle.drawsRing(
                    presentation: presentation
                ) {
                    Circle()
                        .stroke(
                            presentation.usesActivePalette
                                ? editorInterfaceSettings.palette.subtitleEditorSilenceAddActive
                                : editorInterfaceSettings.palette.subtitleEditorSilenceAddInactive,
                            lineWidth: 1
                        )
                }
                Image(systemName: SubtitleEditorSilenceAddIconStyle.symbolName)
                    .font(.system(
                        size: SubtitleEditorDeleteControlVisualContract.symbolSize,
                        weight: SubtitleEditorSilenceAddIconStyle.symbolWeight(
                            presentation: presentation
                        )
                    ))
                    .foregroundStyle(
                        presentation.usesActivePalette
                            ? editorInterfaceSettings.palette.subtitleEditorSilenceAddActive
                            : editorInterfaceSettings.palette.subtitleEditorSilenceAddInactive
                    )
            }
            .frame(
                width: SubtitleEditorSilenceAddControlSlot.visualDiameter,
                height: SubtitleEditorSilenceAddControlSlot.visualDiameter
            )
            .frame(
                width: SubtitleEditorSilenceAddControlSlot.hitTargetSize,
                height: SubtitleEditorSilenceAddControlSlot.hitTargetSize
            )
            .contentShape(Rectangle())
            .subtitleEditorExpandedHitTarget(hitRegion)
            .opacity(
                SubtitleEditorSilenceAddIconStyle.visualOpacity(
                    presentation: presentation
                )
            )
        }
        .buttonStyle(.plain)
        // The warning triangle's column, so both editor surfaces agree on where
        // this control lives. The 28pt target above overflows it symmetrically.
        .frame(width: SubtitleEditorSilenceAddControlSlot.columnWidth)
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.addSilenceSubtitleTitle)
        )
        // The state is exposed rather than hidden behind `.disabled`: a refused
        // tap has to be able to reach `performAction` so it can be logged with
        // its reason instead of silently doing nothing.
        .accessibilityValue(
            SubtitleEditorRowAccessibility.addButtonValue(
                appUILocalization,
                state: state
            ) ?? ""
        )
        .accessibilityHint(
            appUILocalization.subtitleEditorA11yText(.addHint)
        )
        .accessibilityIdentifier(accessibilityID)
    }

    private func performAction() {
        guard state.isEnabled else {
            SubtitleEditorSilenceAddRefusalDiagnostics.shared.recordRefusedTap(
                reason: state.refusalReason ?? SubtitleEditorSilenceAddState.notSilenceRow.rawValue,
                surface: "subtitle_editor_row"
            )
            return
        }
        action()
    }
}

private struct SubtitleEditorCircularDeleteButton: View {
    let isEnabled: Bool
    /// A11YT019 finger region from `SubtitleEditorTouchTargetPolicy`; the
    /// established 28pt square stays the layout and visual contract.
    var hitRegion: SubtitleEditorTouchTargetPolicy.HitRegion = .unexpanded
    let accessibilityID: String
    let accessibilityLabelText: String
    let action: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(editorInterfaceSettings.palette.popupBackground.opacity(0.92))
                if SubtitleEditorDeleteControlVisualContract.drawsBorder(
                    isSelected: isEnabled
                ) {
                    Circle()
                        .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                }
                Image(systemName: "xmark")
                    .font(.system(
                        size: SubtitleEditorDeleteControlVisualContract.symbolSize,
                        weight: .bold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.subtitleEditorCloseAccent)
            }
            .frame(
                width: SubtitleEditorDeleteControlVisualContract.visualDiameter,
                height: SubtitleEditorDeleteControlVisualContract.visualDiameter
            )
            .frame(
                width: SubtitleEditorDeleteControlVisualContract.hitTargetSize,
                height: SubtitleEditorDeleteControlVisualContract.hitTargetSize
            )
            .contentShape(Circle())
            .subtitleEditorExpandedHitTarget(hitRegion)
            .taptionDisabledAppearance(!isEnabled)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        // CMP015C-D A11Y-07: "Del" named neither the row nor the thing it
        // deletes. A dimmed button now says why it is dimmed.
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityHint(
            isEnabled
                ? ""
                : appUILocalization.subtitleEditorA11yText(.deleteSelectFirstHint)
        )
        .accessibilityIdentifier(accessibilityID)
    }
}

/// Owner (07-26): the subtitle editor row's speaker badge — S-label, slot
/// color, dashed outline when unassigned — with a deterministic accessibility
/// identifier for the badge-tap-opens-picker contract. This is the only speaker
/// badge that ships; an unused near-duplicate view was deleted with the `Beta`
/// folder on 2026-07-29.
struct SubtitleRowSpeakerBadgeButton: View {
    let displayIndex: Int
    let lineIndex: Int
    let speaker: String?
    let isActive: Bool
    let iconWidth: CGFloat
    let lineHeight: CGFloat
    /// Number of badges stacked in this row's speaker lane. Owner #11 bounds
    /// the badge's vertical touch margin by it so two neighbours cannot claim
    /// the same point.
    var lineCount: Int = 1
    /// Owner request (이름·이모지 기억): when the speaker style tab has a
    /// custom avatar/emoji for this slot, the badge shows it instead of the
    /// plain "S1" letter code. `nil` settings (rows built without style
    /// context) keep the original letter-only badge.
    var subtitleStyleSettings: SubtitleStyleSettings?
    var isPremiumActive: Bool = false
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let slot = SpeakerPresentation.slotIfKnown(for: speaker)
        // Owner 07-29: on a light panel the stored slot colors sat at
        // 1.78-2.46:1 and the unassigned white wash was invisible. Chrome now
        // resolves through the palette's white-mode speaker variants.
        let palette = editorInterfaceSettings.palette
        let accentColor = slot.map { SpeakerPalette.color(hex: palette.speakerSlotChromeHex(for: $0.colorHex)) }
            ?? palette.speakerSlotUnassignedChrome
        let iconLabel = slot?.shortLabel ?? "--"
        let avatarToken = isPremiumActive
            ? subtitleStyleSettings?.speakerAvatarToken(forSpeakerID: speaker)
            : nil
        let avatarBackgroundColor = isPremiumActive
            ? subtitleStyleSettings?.speakerAvatarBackgroundColorHex(forSpeakerID: speaker).map { SpeakerPalette.color(hex: $0) }
            : nil
        let avatarSlotIndex = SubtitleStyleSettings.slotIndex(forSpeakerID: speaker) ?? 0
        let avatarCropMode = subtitleStyleSettings?.speakerAvatarCropMode(
            for: avatarSlotIndex
        ) ?? .circle
        let avatarBorderStyle = subtitleStyleSettings?.speakerAvatarBorderStyle(
            for: avatarSlotIndex
        ) ?? .none
        let avatarBorderColor = subtitleStyleSettings.map {
            SpeakerPalette.color(
                hex: $0.speakerAvatarBorderColorHex(for: avatarSlotIndex)
            )
        }
        let displayName = isPremiumActive
            ? subtitleStyleSettings?.speakerDisplayName(forSpeakerID: speaker)
            : nil

        Button(action: action) {
            Group {
                if let avatarToken {
                    SpeakerAvatarBadgeView(
                        token: avatarToken,
                        accentColor: accentColor,
                        size: min(iconWidth, lineHeight) - 2,
                        cropMode: avatarCropMode,
                        showsBorder: avatarCropMode != .none && avatarBorderStyle.isVisible,
                        backgroundColor: avatarBackgroundColor,
                        borderColor: avatarBorderColor,
                        borderStyle: avatarBorderStyle,
                        squareCornerRadius: min(
                            min(iconWidth, lineHeight) / 2,
                            CGFloat(subtitleStyleSettings?.backgroundCornerRadius ?? 0)
                                * min(iconWidth, lineHeight) / 44
                        )
                    )
                } else {
                    Text(iconLabel)
                        .font(.system(size: max(8, min(11, iconWidth * 0.36)), weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .foregroundStyle(slot == nil ? (isActive ? palette.selectedTimeText : palette.secondaryText) : accentColor)
                }
            }
            .frame(width: iconWidth, height: max(16, lineHeight - 3), alignment: .center)
                // Rounded fill with a circular corner curve. A square-cornered
                // background with rounded, continuous-curve stroke did not
                // match the scrub transcript surface, which fills and strokes
                // one `UIBezierPath(roundedRect:cornerRadius: 3)`.
                .background(
                    RoundedRectangle(cornerRadius: 3, style: .circular)
                        .fill((slot == nil ? palette.speakerSlotUnassignedChrome : accentColor).opacity(isActive ? 0.18 : 0.10))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .circular)
                        .stroke(
                            accentColor.opacity(isActive ? 0.92 : 0.54),
                            style: StrokeStyle(lineWidth: isActive ? 1.25 : 1, dash: slot == nil ? [3, 2] : [])
                        )
                }
                .frame(width: iconWidth, height: lineHeight, alignment: .center)
                // Owner 2026-08-04 #11: the badge's drawn box is font-derived —
                // 30pt wide and as little as 18pt tall — which is well under a
                // finger. Grow the target OUTSIDE the chrome and give the
                // layout back: the negative inset restores the badge's own
                // footprint, so the lane width, the line stack and every pixel
                // of the badge are unchanged and only the live area grows.
                .padding(badgeHitInsets)
                .contentShape(Rectangle())
                .padding(badgeHitInsets.negated)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(AppUIStrings.speakerMenuTitle)
        )
        .accessibilityValue(
            displayName
                ?? slot.map { appUILocalization.text($0.name) }
                ?? appUILocalization.text(SpeakerPresentation.noneLabel)
        )
        .accessibilityHint(
            appUILocalization.subtitleEditorA11yText(.speakerHint)
        )
        .accessibilityIdentifier("button.subtitle_row.speaker_badge.\(displayIndex).\(lineIndex)")
    }

    private var badgeHitInsets: EdgeInsets {
        let vertical = SubtitleEditorSpeakerPickerHitTargetMetrics
            .badgeVerticalHitInset(
                lineCount: lineCount,
                lineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
            )
        return EdgeInsets(
            top: vertical,
            leading: SubtitleEditorSpeakerPickerHitTargetMetrics.badgeHitInset,
            bottom: vertical,
            trailing: SubtitleEditorSpeakerPickerHitTargetMetrics.badgeHitInset
        )
    }
}

private extension EdgeInsets {
    var negated: EdgeInsets {
        EdgeInsets(
            top: -top,
            leading: -leading,
            bottom: -bottom,
            trailing: -trailing
        )
    }
}

/// Owner (07-26): direct speaker picker presented from the row's speaker
/// badge. Lists None plus the standard speaker slots (and the current raw
/// speaker when it does not map onto a slot, so an imported custom speaker
/// stays selectable). Selection changes only the row's speaker attribution.
struct SubtitleRowSpeakerPickerView: View {
    let currentSpeaker: String?
    /// Owner request (이름·이모지 기억): reads the same style-panel-owned
    /// name/avatar the S-tab lets a user set, so picking a speaker shows the
    /// name they typed instead of only the generic slot label.
    var subtitleStyleSettings: SubtitleStyleSettings?
    var isPremiumActive: Bool = false
    let onSelect: (String?) -> Void
    /// JAM1125A01: the line's typing-effect commands, listed under the
    /// speakers (`SubtitleEditorRowAccessibility.speakerPopupTypingEffectActions`).
    var typingEffectActions: [SubtitleEditorRowContextAction] = []
    var onTypingEffectAction: (SubtitleEditorRowContextAction) -> Void = { _ in }
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var currentSlotID: String? {
        SpeakerPresentation.normalizedID(currentSpeaker)
    }

    private var currentRawNonSlotSpeaker: String? {
        guard let stored = SpeakerPresentation.normalizedStoredSpeaker(currentSpeaker),
              SpeakerPresentation.slotIfKnown(for: stored) == nil else {
            return nil
        }
        return stored
    }

    /// Owner 2026-08-04 #10: the "화자" title row is gone. The card opens
    /// straight on the options, and the height it used to occupy is not left
    /// behind as an empty band — the card keeps one symmetric
    /// `cardVerticalPadding` top and bottom.
    ///
    /// Owner 2026-08-04 #11: option rows abut (spacing 0) so no dead band sits
    /// between two adjacent finger targets.
    var body: some View {
        let normalizedSettings = subtitleStyleSettings?.normalized
        VStack(
            alignment: .leading,
            spacing: SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowSpacing
        ) {
            optionRow(
                label: appUILocalization.text(SpeakerPresentation.noneLabel),
                shortLabel: "--",
                avatarToken: nil,
                accentColor: editorInterfaceSettings.palette.speakerSlotUnassignedChrome,
                isCurrent: currentSlotID == nil && currentRawNonSlotSpeaker == nil,
                accessibilitySuffix: "none"
            ) {
                onSelect(nil)
            }

            ForEach(SpeakerPresentation.slots) { slot in
                let slotIndex = SubtitleStyleSettings.slotIndex(forSpeakerID: slot.id) ?? 0
                let displayName = isPremiumActive
                    ? normalizedSettings?.speakerDisplayName(forSpeakerID: slot.id)
                    : nil
                let avatarToken = isPremiumActive
                    ? normalizedSettings?.speakerAvatarToken(forSpeakerID: slot.id)
                    : nil
                let avatarBorderStyle = normalizedSettings?.speakerAvatarBorderStyle(
                    for: slotIndex
                ) ?? .default
                optionRow(
                    label: displayName ?? appUILocalization.text(slot.name),
                    shortLabel: slot.shortLabel,
                    avatarToken: avatarToken,
                    avatarBackgroundColor: isPremiumActive
                        ? normalizedSettings?.speakerAvatarBackgroundColorHex(forSpeakerID: slot.id).map { SpeakerPalette.color(hex: $0) }
                        : nil,
                    avatarCropMode: normalizedSettings?.speakerAvatarCropMode(for: slotIndex) ?? .circle,
                    avatarBorderColor: normalizedSettings.map {
                        SpeakerPalette.color(hex: $0.speakerAvatarBorderColorHex(for: slotIndex))
                    },
                    avatarBorderStyle: avatarBorderStyle,
                    avatarSquareCornerRadius: min(
                        10,
                        CGFloat(normalizedSettings?.backgroundCornerRadius ?? 10) * 20 / 44
                    ),
                    accentColor: SpeakerPalette.color(
                        hex: editorInterfaceSettings.palette.speakerSlotChromeHex(for: slot.colorHex)
                    ),
                    isCurrent: currentSlotID == slot.id,
                    accessibilitySuffix: slot.id
                ) {
                    onSelect(slot.id)
                }
            }

            if let rawSpeaker = currentRawNonSlotSpeaker {
                optionRow(
                    label: rawSpeaker,
                    shortLabel: "SP",
                    avatarToken: nil,
                    accentColor: editorInterfaceSettings.palette.speakerSlotUnmappedChrome,
                    isCurrent: true,
                    accessibilitySuffix: "current_raw"
                ) {
                    onSelect(rawSpeaker)
                }
            }

            if !typingEffectActions.isEmpty {
                Divider()
                    .overlay(editorInterfaceSettings.palette.decorativeDivider)
                    .padding(.vertical, SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowVerticalPadding)
                ForEach(typingEffectActions, id: \.typingEffectSettingsIdentifier) { action in
                    typingEffectRow(action)
                }
            }
        }
        .padding(.vertical, SubtitleEditorSpeakerPickerHitTargetMetrics.cardVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popover.subtitle_row.speaker_picker")
    }

    @ViewBuilder
    private func optionRow(
        label: String,
        shortLabel: String,
        avatarToken: String?,
        avatarBackgroundColor: Color? = nil,
        avatarCropMode: SpeakerAvatarCropMode = .circle,
        avatarBorderColor: Color? = nil,
        avatarBorderStyle: SpeakerAvatarBorderStyle = .default,
        avatarSquareCornerRadius: CGFloat = 10,
        accentColor: Color,
        isCurrent: Bool,
        accessibilitySuffix: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let avatarToken {
                    SpeakerAvatarBadgeView(
                        token: avatarToken,
                        accentColor: accentColor,
                        size: 20,
                        cropMode: avatarCropMode,
                        showsBorder: avatarCropMode != .none && avatarBorderStyle.isVisible,
                        backgroundColor: avatarBackgroundColor,
                        borderColor: avatarBorderColor,
                        borderStyle: avatarBorderStyle,
                        squareCornerRadius: avatarSquareCornerRadius
                    )
                    .frame(width: 26, height: 20)
                } else {
                    Text(shortLabel)
                        .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                        .foregroundStyle(accentColor)
                        .frame(width: 26, height: 20)
                        .overlay {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .stroke(accentColor.opacity(0.62), lineWidth: 1)
                        }
                }

                Text(label)
                    // UXD015H T15: selection is shown by the row fill and the
                    // checkmark, never by a weight change that reflows the text.
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                }
            }
            // Owner 2026-08-04 #11: the row's glyphs are untouched; the margin
            // is added as row height, which is the only direction a vertical
            // stack can grow a target without two neighbours claiming the same
            // point. `contentShape` then makes the whole 210pt-wide row live,
            // so a tap slightly off the label still selects.
            .padding(
                .horizontal,
                SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowHorizontalPadding
            )
            .padding(
                .vertical,
                SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowVerticalPadding
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isCurrent
                    ? editorInterfaceSettings.palette.accentPrimary.opacity(0.16)
                    : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("button.subtitle_row.speaker_option.\(accessibilitySuffix)")
    }

    private func typingEffectRow(_ action: SubtitleEditorRowContextAction) -> some View {
        let label = SubtitleEditorRowAccessibility.contextActionName(action, appUILocalization)
        return Button {
            onTypingEffectAction(action)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    .frame(width: 26, height: 20)
                    .accessibilityHidden(true)
                Text(label)
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowHorizontalPadding)
            .padding(.vertical, SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("button.subtitle_row.speaker_popup.typing_effect_\(action.typingEffectSettingsIdentifier)")
    }
}

/// Owner-approved commercial-NLE UX candidate: segment context menu.
/// Long-press on a subtitle editor row surfaces split / add-marker / delete
/// in one place. Attached only to real subtitle rows (gaps keep their own
/// silence controls). No-op during text editing so it never contends with
/// the keyboard/selection.
struct SubtitleEditorRowContextMenuModifier: ViewModifier {
    @Environment(\.appUILocalization) private var appUILocalization
    let segment: SubtitleSegment
    let isEditingText: Bool
    let isEnabled: Bool
    // Owner P4: when a marker sits inside this segment the context menu also
    // offers a "Delete marker" entry alongside the flag's long-press dialog.
    let hasMarker: Bool
    let onContextAction: (SubtitleSegment, SubtitleEditorRowContextAction) -> Void

    func body(content: Content) -> some View {
        if segment.isGap || isEditingText || !isEnabled {
            content
        } else {
            content.taptionContextMenu(
                title: appUILocalization.text(AppUIStrings.segmentContextMenuSplitTitle),
                systemImage: "captions.bubble"
            ) {
                Button {
                    onContextAction(segment, .splitAtPlayhead)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuSplitTitle), systemImage: "scissors")
                }
                Button {
                    onContextAction(segment, .addMarker)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuAddMarkerTitle), systemImage: TimelineMarker.iconSystemName)
                }
                if hasMarker {
                    Button(role: .destructive) {
                        onContextAction(segment, .deleteMarker)
                    } label: {
                        Label(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteMarkerTitle), systemImage: TimelineMarker.iconSystemName)
                    }
                }
                Divider()
                Button(role: .destructive) {
                    onContextAction(segment, .delete)
                } label: {
                    Label(appUILocalization.text(AppUIStrings.segmentContextMenuDeleteTitle), systemImage: "trash")
                }
            }
        }
    }
}
