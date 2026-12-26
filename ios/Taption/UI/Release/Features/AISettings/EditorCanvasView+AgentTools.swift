import FinalierDecorKit
import SwiftUI
import TaptionBottomMenuKit

extension EditorCanvasView {
    /// Dispatch only after an explicit decision, using the same handlers as the editor.
    func performAgentTool(_ tool: EditorAgentTool, value: String?) -> Bool {
        guard EditorAgentTool.accepts(tool.rawValue, value: value),
              !isSubtitleVideoExportInProgress, !isBatchCaptionQueueRunning else { return false }
        let text = value ?? ""
        let number = Int(text) ?? 0
        func dock(_ id: PhoneToolID) -> Bool {
            let actions = phoneToolDockActions
            guard actions.isAvailable(id), actions.isEnabled(id) else { return false }
            isEditorSettingsPopupPresented = false
            actions.perform(id)
            return true
        }
        func export(_ destination: SubtitleStyleFooterExportDestination) -> Bool {
            guard !autoCaptionMenuRunState.isRunning else { return false }
            isEditorSettingsPopupPresented = false
            NotificationCenter.default.post(name: .taptionCommitPendingSubtitleTextEdits, object: nil)
            persistCurrentTimelineWorkspace()
            onSaveAndExportSubtitleStyle(destination, subtitleStyleSettings.normalized, editorInterfaceSettings.subtitleSaveFormat)
            return true
        }

        switch tool {
        case .searchSubtitle:
            guard let match = editorSubtitles.first(where: { $0.text.localizedCaseInsensitiveContains(text) }) else { return false }
            onSelectSubtitleWithPlayhead(match.id, nil)
        case .editSubtitle, .subtitleTyping:
            guard let id = selectedSubtitleID, editorSubtitles.contains(where: { $0.id == id }) else { return false }
            if tool == .editSubtitle { onEditSubtitleText(id, text) }
            else { onSetSubtitleTypingEffect(id, true) }
        case .seekFrame:
            guard number < timelineTotalFrames else { return false }
            onSeekToFrame(number)
        case .addChapter: onAddChapterAtPlayhead()
        case .jumpChapter:
            let entries = chapterNavigationEntries()
            guard entries.indices.contains(number - 1) else { return false }
            onSelectChapterNavigationEntry(entries[number - 1])
        case .copyChapters: onCopyChapterNavigationList()
        case .startCaptions, .detectSpeech, .analyzeCuts, .identifySpeakers:
            guard isVideoLoaded, !autoCaptionMenuRunState.isRunning, clipAnalysisProgress == nil,
                  speakerDiarizationProgress == nil else { return false }
            isEditorSettingsPopupPresented = false
            if tool == .startCaptions { onStartCombinedAutoCaptionRun(nil) }
            else if tool == .detectSpeech { onStartWaveformVADDetection() }
            else if tool == .analyzeCuts { onStartVideoClipAnalysis() }
            else { onStartSpeakerDiarization() }
        case .stopCaptions: onStopCombinedAutoCaptionRun()
        case .startTranslation:
            guard !editorSubtitles.isEmpty else { return false }
            isEditorSettingsPopupPresented = false
            return onStartSubtitleTranslation()
        case .cancelTranslation: onCancelSubtitleTranslation()
        case .translationTarget:
            if text.hasPrefix("remove:") { onRemoveSubtitleTranslationTarget(String(text.dropFirst(7))) }
            else { onAddSubtitleTranslationTarget(text) }
        case .exportTranslation:
            isEditorSettingsPopupPresented = false
            onExportSubtitleTranslationSRT()
        case .fontSize, .toggleBold:
            var style = subtitleStyleSettings
            if tool == .fontSize { style.fontSize = number } else { style.isBold.toggle() }
            guard style.normalized.fontSize == style.fontSize else { return false }
            onApplySubtitleStyle(style.normalized)
        case .restoreStyle: onApplySubtitleStyle(onLoadSubtitleStyleUserSettings())
        case .avatarImport, .mediaCopy, .reviewImport, .reviewCaptions, .helpTour:
            guard let agentToolBridge else { return false }
            isEditorSettingsPopupPresented = false
            return agentToolBridge.manage(tool)
        case .exportVideo: return export(.videoWithSubtitles)
        case .exportMov: return export(.transparentMOV)
        case .exportCut: return export(.smartCutVideo)
        case .exportSrt: return export(.srt)
        case .exportVtt: return export(.webVTT)
        case .exportText: return export(.transcriptText)
        case .exportMarkdown: return export(.transcriptMarkdown)
        case .exportQcCsv: return export(.qcReportCSV)
        case .exportQcText: return export(.qcReportText)
        case .saveProject:
            isEditorSettingsPopupPresented = false
            performPhoneTopBarAction(.save)
        case .openFiles: return dock(.openFiles)
        case .openVideo: return dock(.openVideo)
        case .openProject: return dock(.projectOpen)
        case .exportProject: return dock(.projectExport)
        case .fcpxmlIpad: return dock(.fcpxmlIPad)
        case .fcpxmlMac: return dock(.fcpxmlMacBook)
        case .fcpxmlNoVideo: return dock(.fcpxmlExcludeVideo)
        case .exportLuma: return dock(.luma)
        case .voiceInput: return dock(.voiceInput)
        case .pencilMode: return dock(.pencil)
        case .tabTiming: return dock(.tabTiming)
        case .eraseTarget: return dock(.erase)
        case .sliceTarget: return dock(.slice)
        case .canvasRatio, .canvasResolution, .canvasAll, .canvasRestore:
            guard isVideoLoaded else { return false }
            var settings = videoCanvasDisplaySettings
            if tool == .canvasAll { onApplyVideoCanvasDisplaySettingsToAllClips(settings); return true }
            if tool == .canvasRestore { settings = VideoCanvasDisplaySettings() }
            if tool == .canvasRatio {
                let ratios: [String: VideoCanvasAspectRatioPreset] = ["16:9": .ratio16x9, "9:16": .ratio9x16,
                    "1:1": .ratio1x1, "4:3": .ratio4x3, "21:9": .ratio21x9]
                if let fit = VideoCanvasFitMethod(rawValue: text) { settings.fitMethod = fit }
                else if let ratio = ratios[text] { settings.aspectRatioPreset = ratio }
                else if let (w, h) = EditorAgentTool.dimensions(text, separator: ":") {
                    settings.aspectRatioPreset = .custom
                    settings.customAspectWidth = w
                    settings.customAspectHeight = h
                } else { settings.aspectRatioPreset = .source }
            }
            if tool == .canvasResolution {
                let sizes: [String: VideoCanvasResolutionPreset] = ["480": .sd480, "720": .hd720,
                    "1080": .fullHD1080, "1440": .qhd1440, "2160": .uhd4K]
                if let (w, h) = EditorAgentTool.dimensions(text, separator: "x") {
                    settings.resolutionPreset = .custom
                    settings.customWidth = w
                    settings.customHeight = h
                } else { settings.resolutionPreset = sizes[text] ?? .source }
            }
            onUpdateVideoCanvasDisplaySettings(settings)
        case .checkSubtitles: onRefreshSubtitleLint()
        case .decorText, .decorBubble, .decorShape, .decorCaption, .handwriting,
             .decorMove, .decorScale, .decorRotate, .decorDuplicate, .decorDelete, .handwritingSpeed:
            guard isVideoLoaded, let tab = decorTab else { return false }
            return tab.performApprovedTool(tool, text: text)
        }
        return true
    }
}

private extension DecorTabBinding {
    func performApprovedTool(_ tool: EditorAgentTool, text: String) -> Bool {
        switch tool {
        case .decorCaption: return addFromSubtitle()
        case .decorText, .decorBubble:
            let key = tool == .decorBubble ? "builtin.text.23" : "builtin.text.01"
            guard var template = DecorBuiltInPresets.textTemplates.first(where: { $0.id == key }),
                  case .text(var sticker) = template.content else { return false }
            sticker.text = text
            template.content = .text(sticker)
            add(template)
        case .decorShape:
            guard let template = DecorBuiltInPresets.shapeTemplates.first(where: { $0.id == "builtin.shape." + text }) else { return false }
            add(template)
        case .handwriting:
            guard let points = EditorAgentTool.points(text) else { return false }
            typealias Stroke = DecorHandwritingCapture.RawStroke
            let samples = points.enumerated().map { i, p in
                Stroke.Sample(x: p.0 * 1000, y: p.1 * 1000, time: Double(i) / 30, force: 1)
            }
            let stroke = Stroke(tool: .pen, colorHex: "#FFFFFF", width: 5, samples: samples)
            guard let drawing = DecorHandwritingCapture.drawing(from: [stroke], frameWidth: 1000, playback: .asWritten) else { return false }
            addDrawing(drawing)
        default:
            guard let item = decor.selectedItem else { return false }
            switch tool {
            case .decorDuplicate: duplicate(item.id)
            case .decorDelete: remove(item.id)
            case .decorMove:
                guard let p = EditorAgentTool.points(text)?.first else { return false }
                update(item.id) { $0.transform.centerX = p.0; $0.transform.centerY = p.1 }
            case .decorRotate: update(item.id) { $0.transform.rotationDegrees = Double(text) ?? 0 }
            case .decorScale: update(item.id) { $0.transform.scale = (Double(text) ?? 100) / 100 }
            case .handwritingSpeed:
                guard case .drawing = item.content else { return false }
                setDrawingEffect(item.id, .asWritten, (Double(text) ?? 100) / 100)
            default: return false
            }
        }
        return true
    }
}
