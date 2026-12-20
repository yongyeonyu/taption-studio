import Foundation

nonisolated enum EditorAgentTool: String, CaseIterable, Sendable {
    case searchSubtitle = "search_subtitle"
    case editSubtitle = "edit_subtitle"
    case seekFrame = "seek_frame"
    case addChapter = "add_chapter"
    case jumpChapter = "jump_chapter"
    case copyChapters = "copy_chapters"
    case startCaptions = "start_captions"
    case stopCaptions = "stop_captions"
    case detectSpeech = "detect_speech"
    case analyzeCuts = "analyze_cuts"
    case identifySpeakers = "identify_speakers"
    case startTranslation = "start_translation"
    case cancelTranslation = "cancel_translation"
    case translationTarget = "translation_target"
    case exportTranslation = "export_translation"
    case fontSize = "font_size"
    case toggleBold = "toggle_bold"
    case restoreStyle = "restore_style"
    case avatarImport = "avatar_import"
    case mediaCopy = "media_copy"
    case reviewImport = "review_import"
    case reviewCaptions = "review_captions"
    case helpTour = "help_tour"
    case exportVideo = "export_video"
    case exportMov = "export_mov"
    case exportCut = "export_cut"
    case exportSrt = "export_srt"
    case exportVtt = "export_vtt"
    case exportText = "export_text"
    case exportMarkdown = "export_markdown"
    case exportQcCsv = "export_qc_csv"
    case exportQcText = "export_qc_text"
    case saveProject = "save_project"
    case openFiles = "open_files"
    case openVideo = "open_video"
    case openProject = "open_project"
    case exportProject = "export_project"
    case fcpxmlIpad = "fcpxml_ipad"
    case fcpxmlMac = "fcpxml_mac"
    case fcpxmlNoVideo = "fcpxml_no_video"
    case exportLuma = "export_luma"
    case voiceInput = "voice_input"
    case pencilMode = "pencil_mode"
    case tabTiming = "tab_timing"
    case eraseTarget = "erase_target"
    case sliceTarget = "slice_target"
    case canvasRatio = "canvas_ratio"
    case canvasResolution = "canvas_resolution"
    case canvasAll = "canvas_all"
    case canvasRestore = "canvas_restore"
    case decorText = "decor_text"
    case decorBubble = "decor_bubble"
    case decorShape = "decor_shape"
    case decorMove = "decor_move"
    case decorScale = "decor_scale"
    case decorRotate = "decor_rotate"
    case decorDuplicate = "decor_duplicate"
    case decorDelete = "decor_delete"
    case decorCaption = "decor_caption"
    case handwriting = "handwriting"
    case handwritingSpeed = "handwriting_speed"
    case subtitleTyping = "subtitle_typing"
    case checkSubtitles = "check_subtitles"
}

extension EditorAgentTool {
    nonisolated static func dimensions(_ text: String, separator: Character) -> (Int, Int)? {
        let parts = text.split(separator: separator, omittingEmptySubsequences: false)
        let range = separator == ":" ? 1...100 : 16...8192
        guard parts.count == 2, let x = Int(parts[0]), let y = Int(parts[1]),
              range.contains(x), range.contains(y), "\(x)\(separator)\(y)" == text,
              separator == ":" || x * y <= 33_554_432 else { return nil }
        return (x, y)
    }

    nonisolated static func points(_ value: String) -> [(Double, Double)]? {
        var result: [(Double, Double)] = []
        for pair in value.split(separator: ";", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]),
                  (0...100).contains(x), (0...100).contains(y) else { return nil }
            result.append((x / 100, y / 100))
        }
        return result
    }

    nonisolated static func accepts(_ action: String, value: String?) -> Bool {
        guard let tool = Self(rawValue: action) else { return value == nil }
        let text = value ?? ""
        guard text.utf8.count <= 1024, !text.unicodeScalars.contains(where: {
            ($0.properties.generalCategory == .control && $0.value != 10) || $0.properties.isBidiControl
        }) else { return false }
        func integer(_ range: ClosedRange<Int>) -> Bool {
            guard let n = Int(text), String(n) == text else { return false }
            return range.contains(n)
        }
        switch tool {
        case .searchSubtitle, .editSubtitle, .decorText, .decorBubble:
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .seekFrame: return integer(0...2_147_483_647)
        case .jumpChapter: return integer(1...100000)
        case .fontSize: return integer(8...200)
        case .decorRotate: return integer(-360...360)
        case .decorScale: return integer(5...800)
        case .handwritingSpeed: return integer(25...400)
        case .translationTarget:
            return text.range(of: "^(remove:)?[a-z]{2,3}(-[A-Za-z]{2,4})?$", options: .regularExpression) != nil
        case .decorShape: return ["star","heart","triangle","arrow","line","sparkle"].contains(text)
        case .canvasRatio: return ["source","fit","fill","stretch","actual"].contains(text) || dimensions(text, separator: ":") != nil
        case .canvasResolution: return ["source","480","720","1080","1440","2160"].contains(text) || dimensions(text, separator: "x") != nil
        case .decorMove: return points(text)?.count == 1
        case .handwriting: return (2...128).contains(points(text)?.count ?? 0)
        default: return value == nil
        }
    }
}
