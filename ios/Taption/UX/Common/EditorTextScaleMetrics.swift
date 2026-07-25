import CoreGraphics
import Foundation

enum EditorTextScaleMetrics {
    static let editorBaseFontSize: CGFloat = 16
    static let timelineBaseFontSize: CGFloat = 15
    static let voiceInputTranscriptBaseFontSize: CGFloat = 14
    static let voiceInputCompactTranscriptBaseFontSize: CGFloat = 12

    static func editorFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        editorBaseFontSize * settings.textScaleFactor
    }

    static func timelineFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        timelineBaseFontSize * settings.textScaleFactor
    }

    static func voiceInputTranscriptFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        voiceInputTranscriptBaseFontSize * settings.textScaleFactor
    }

    static func voiceInputCompactTranscriptFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        voiceInputCompactTranscriptBaseFontSize * settings.textScaleFactor
    }

    static func editorSingleLineRowHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(28, ceil(editorFontSize(for: settings) + 16))
    }

    static func editorMultiLineRowHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(44, ceil(editorFontSize(for: settings) * 2 + 22))
    }

    static func timelineSegmentBlockHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(58, ceil(timelineFontSize(for: settings) * 2 + 40))
    }

    static func editorTextInputMaxHeight(for settings: EditorInterfaceSettings, multiline: Bool) -> CGFloat {
        let rowHeight = multiline
            ? editorMultiLineRowHeight(for: settings)
            : editorSingleLineRowHeight(for: settings)
        return max(20, rowHeight - 12)
    }

    static func editorTextInputMaxHeight(for settings: EditorInterfaceSettings, lineCount: Int) -> CGFloat {
        guard lineCount > 1 else {
            return max(20, editorSingleLineRowHeight(for: settings) - 12)
        }
        let fontSize = editorFontSize(for: settings)
        let stackedLineHeight = SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: fontSize)
            * CGFloat(lineCount)
            + 10
        let rowHeight = max(
            editorMultiLineRowHeight(for: settings),
            ceil(stackedLineHeight)
        )
        return max(20, rowHeight - 12)
    }

    static func timelineTextInputMaxHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(24, timelineSegmentBlockHeight(for: settings) - 16)
    }
}
