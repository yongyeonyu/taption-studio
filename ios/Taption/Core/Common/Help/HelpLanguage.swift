import Foundation

enum HelpLanguage: String, CaseIterable, Identifiable, Equatable {
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt"
    case hindi = "hi"
    case chineseSimplified = "zh-Hans"

    var id: String { rawValue }

    var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    var needsTranslation: Bool {
        self != .korean
    }

    var shortLabel: String {
        switch self {
        case .english: "EN"
        case .korean: "KO"
        case .japanese: "JA"
        case .spanish: "ES"
        case .french: "FR"
        case .german: "DE"
        case .portuguese: "PT"
        case .hindi: "HI"
        case .chineseSimplified: "ZH"
        }
    }

    var menuTitle: String {
        switch self {
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        case .portuguese: "Português"
        case .hindi: "हिन्दी"
        case .chineseSimplified: "中文"
        }
    }

    var helpScreenTitle: String {
        switch self {
        case .english: "Help"
        case .korean: "도움말"
        case .japanese: "ヘルプ"
        case .spanish: "Ayuda"
        case .french: "Aide"
        case .german: "Hilfe"
        case .portuguese: "Ajuda"
        case .hindi: "सहायता"
        case .chineseSimplified: "帮助"
        }
    }

    var helpScreenSubtitle: String {
        switch self {
        case .english: "Feature guide for the mobile subtitle editor."
        case .korean: "모바일 자막 편집기 기능 안내."
        case .japanese: "モバイル字幕エディタの機能ガイド。"
        case .spanish: "Guía de funciones del editor móvil de subtítulos."
        case .french: "Guide des fonctions de l'éditeur mobile de sous-titres."
        case .german: "Funktionsleitfaden für den mobilen Untertitel-Editor."
        case .portuguese: "Guia de recursos do editor móvel de legendas."
        case .hindi: "मोबाइल सबटाइटल एडिटर की सुविधा गाइड."
        case .chineseSimplified: "移动字幕编辑器功能指南。"
        }
    }

    var topicsTitle: String {
        switch self {
        case .english: "Topics"
        case .korean: "주제"
        case .japanese: "トピック"
        case .spanish: "Temas"
        case .french: "Sujets"
        case .german: "Themen"
        case .portuguese: "Tópicos"
        case .hindi: "विषय"
        case .chineseSimplified: "主题"
        }
    }

    var versionTitle: String {
        switch self {
        case .english: "Version"
        case .korean: "버전"
        case .japanese: "バージョン"
        case .spanish: "Versión"
        case .french: "Version"
        case .german: "Version"
        case .portuguese: "Versão"
        case .hindi: "संस्करण"
        case .chineseSimplified: "版本"
        }
    }

    var closeTitle: String {
        switch self {
        case .english: "Done"
        case .korean: "완료"
        case .japanese: "完了"
        case .spanish: "Listo"
        case .french: "Terminé"
        case .german: "Fertig"
        case .portuguese: "Concluído"
        case .hindi: "हो गया"
        case .chineseSimplified: "完成"
        }
    }

    var translatingTitle: String {
        switch self {
        case .english: "Ready"
        case .korean: "번역 중"
        case .japanese: "翻訳中"
        case .spanish: "Traduciendo"
        case .french: "Traduction"
        case .german: "Übersetzen"
        case .portuguese: "Traduzindo"
        case .hindi: "अनुवाद हो रहा है"
        case .chineseSimplified: "正在翻译"
        }
    }

    var translationFallbackTitle: String {
        switch self {
        case .english: "English"
        case .korean: "영어로 표시 중"
        case .japanese: "英語で表示中"
        case .spanish: "Mostrando inglés"
        case .french: "Affichage en anglais"
        case .german: "Anzeige auf Englisch"
        case .portuguese: "Mostrando em inglês"
        case .hindi: "अंग्रेजी में दिखाया जा रहा है"
        case .chineseSimplified: "正在显示英文"
        }
    }

    static func resolved(
        forVoiceInputLocaleIdentifier localeIdentifier: String?,
        deviceLocaleIdentifier: String = Locale.preferredLanguages.first ?? Locale.current.identifier
    ) -> HelpLanguage {
        if let localeIdentifier,
           let explicitLanguage = matchingLocaleIdentifier(localeIdentifier) {
            return explicitLanguage
        }
        return matchingLocaleIdentifier(deviceLocaleIdentifier) ?? .english
    }

    private static func matchingLocaleIdentifier(_ localeIdentifier: String) -> HelpLanguage? {
        let normalized = localeIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !normalized.isEmpty else { return nil }

        if normalized.hasPrefix("zh") || normalized.hasPrefix("cmn") {
            return .chineseSimplified
        }

        let primaryLanguage = normalized.split(separator: "-").first.map(String.init) ?? normalized
        return allCases.first { $0.rawValue.lowercased() == primaryLanguage }
    }

    func immediateLocalizedTopics(from topics: [HelpTopic]) -> [HelpTopic] {
        guard needsTranslation else { return topics }

        return topics.map { topic in
            let localizedTitle = localizedTopicTitle(for: topic.id, fallback: topic.title)
            let localizedSlides = topic.slides.map { slide in
                HelpSlide(
                    id: slide.id,
                    imageName: slide.imageName,
                    description: localizedSlideDescription(for: slide.id, fallback: slide.description)
                )
            }

            return HelpTopic(
                id: topic.id,
                title: localizedTitle,
                summary: immediateSummary(for: topic.id, localizedTitle: localizedTitle),
                slides: localizedSlides
            )
        }
    }

    private func localizedTopicTitle(for topicID: String, fallback: String) -> String {
        Self.localizedTopicTitles[self]?[topicID] ?? fallback
    }

    private func immediateSummary(for topicID: String, localizedTitle: String) -> String {
        switch self {
        case .english:
            switch topicID {
            case "help-file-open": return "Open video and subtitle files, then let matching names pair them automatically."
            case "help-subtitle-editor": return "Select subtitle rows and edit text, timing, and state cues."
            case "help-segment-adjustment": return "Drag waveform handles to adjust segment length, position, and boundaries."
            case "help-playhead": return "Move the playhead and use direct split or delete gestures at the current frame."
            case "help-video-player": return "Play, pause, resize the frame, and inspect detailed media information."
            case "help-touch-widget": return "Use pinch, long-press, and two-finger swipes for fast timeline control."
            case "help-zoom-widget": return "Zoom the timeline or fit the current content to useful viewing widths."
            case "help-special-button": return "Jump to the previous or next subtitle and repeat the selected segment."
            case "help-global-canvas": return "Scan the whole timeline structure and jump straight to the part you need."
            case "help-shortcuts": return "Use undo, redo, and external keyboard shortcuts to speed up editing."
            case "help-styling": return "Change fonts, alignment, size, and background styling for subtitles."
            case "help-export": return "Export subtitle files or burn-in video results when editing is finished."
            case "help-privacy-policy": return "Review how Taption handles files, purchases, permissions, and local app data."
            case "help-open-source-licenses": return "View the open source software licenses bundled with Taption."
            default: return localizedTitle
            }
        case .korean:
            switch topicID {
            case "help-file-open":
                return "영상과 자막을 열고 자동 연결로 바로 편집을 시작합니다."
            case "help-subtitle-editor":
                return "자막을 선택하고 텍스트, 시간, 상태를 직접 수정합니다."
            case "help-segment-adjustment":
                return "파형 위에서 길이, 위치, 경계를 정밀하게 조절합니다."
            case "help-playhead":
                return "플레이헤드 위치를 옮기고 분할·삭제 동작을 직접 수행합니다."
            case "help-video-player":
                return "영상을 재생·정지하고 화면 크기와 상세 정보를 확인합니다."
            case "help-touch-widget":
                return "핀치, 길게 누르기, 두 손가락 스와이프로 타임라인을 빠르게 조작합니다."
            case "help-zoom-widget":
                return "타임라인을 확대·축소하거나 화면 너비에 맞게 정렬합니다."
            case "help-special-button":
                return "이전·다음 자막 이동과 선택 구간 반복 재생을 손쉽게 수행합니다."
            case "help-global-canvas":
                return "전체 구간을 색상으로 파악하고 원하는 위치로 빠르게 이동합니다."
            case "help-shortcuts":
                return "실행 취소와 외부 키보드 단축 조작으로 편집 속도를 높입니다."
            case "help-styling":
                return "자막의 글꼴, 크기, 정렬, 배경 스타일을 바꿉니다."
            case "help-export":
                return "편집이 끝난 자막 파일이나 버인 비디오를 결과물로 내보냅니다."
            case "help-privacy-policy":
                return "Taption의 개인정보 처리방침 및 데이터 수집 안내입니다."
            case "help-open-source-licenses":
                return "Taption 앱 개발에 사용된 오픈소스 소프트웨어 라이선스 목록입니다."
            default:
                return "\(localizedTitle)에 대한 빠른 안내입니다."
            }
        case .japanese:
            return "\(localizedTitle)の要点です。詳細項目は翻訳中、英語の原文で表示されます。"
        case .spanish:
            return "Guía rápida de \(localizedTitle). Los detalles se muestran en inglés mientras se completa la traducción."
        case .french:
            return "Guide rapide de \(localizedTitle). Les détails restent en anglais pendant la traduction."
        case .german:
            return "Kurzanleitung zu \(localizedTitle). Details bleiben auf Englisch, während die Übersetzung lädt."
        case .portuguese:
            return "Guia rápido de \(localizedTitle). Os detalhes ficam in inglês enquanto a tradução carrega."
        case .hindi:
            return "\(localizedTitle) के लिए त्वरित मार्गदर्शिका. अनुवाद पूरा होने तक विवरण अंग्रेजी में दिखेंगे."
        case .chineseSimplified:
            return "\(localizedTitle)的快速指南。完整翻译载入前，详细内容会先以英文显示。"
        }
    }

    private static let localizedTopicTitles: [HelpLanguage: [String: String]] = [
        .english: [
            "help-file-open": "1. Open and Pair Files",
            "help-video-player": "2. Play and Inspect Video",
            "help-global-canvas": "3. Scan the Whole Timeline",
            "help-zoom-widget": "4. Zoom and Fit the Timeline",
            "help-playhead": "5. Move and Slice with the Playhead",
            "help-touch-widget": "6. Use Multi-Touch Controls",
            "help-special-button": "7. Jump Between Segments and Loop",
            "help-subtitle-editor": "8. Select and Edit Subtitle Rows",
            "help-segment-adjustment": "9. Adjust Length and Boundaries",
            "help-shortcuts": "10. Undo, Redo, and Shortcuts",
            "help-styling": "11. Change Subtitle Style",
            "help-export": "12. Export Results",
            "help-ruler-cut-pins": "13. Edit Cut Boundaries with Ruler Pins",
            "help-clip-editing": "14. Split, Move, and Merge Clips",
            "help-auto-caption": "15. Create Auto Captions",
            "help-video-analysis": "16. Find Speech and Cuts with Video Analysis",
            "help-privacy-policy": "Privacy Policy",
            "help-open-source-licenses": "Open Source Licenses"
        ],
        .korean: [
            "help-file-open": "1. 파일 열고 자동 연결하기",
            "help-video-player": "2. 재생하고 화면 확인하기",
            "help-global-canvas": "3. 전체 구간 훑고 바로 이동하기",
            "help-zoom-widget": "4. 확대 축소와 화면 맞추기",
            "help-playhead": "5. 플레이헤드로 이동하고 자르기",
            "help-touch-widget": "6. 멀티터치로 빠르게 조작하기",
            "help-special-button": "7. 이전/다음 자막과 반복 재생",
            "help-subtitle-editor": "8. 자막 선택하고 텍스트 고치기",
            "help-segment-adjustment": "9. 길이와 경계 조절하기",
            "help-shortcuts": "10. 실행 취소와 단축 조작",
            "help-styling": "11. 자막 스타일 바꾸기",
            "help-export": "12. 결과물 내보내기",
            "help-ruler-cut-pins": "13. 룰러 컷 핀으로 컷 경계 편집",
            "help-clip-editing": "14. 클립 나누고 옮기고 합치기",
            "help-auto-caption": "15. 자동 자막 만들기",
            "help-video-analysis": "16. 영상 분석으로 말·컷 찾기",
            "help-privacy-policy": "개인정보 처리방침",
            "help-open-source-licenses": "오픈소스 라이선스"
        ],
        .japanese: [
            "help-file-open": "1. ファイルを開く",
            "help-video-player": "2. ビデオプレーヤー",
            "help-global-canvas": "3. グローバルキャンバス",
            "help-zoom-widget": "4. ズームウィジェット",
            "help-playhead": "5. プレイヘッド機能",
            "help-touch-widget": "6. タッチウィジェット",
            "help-special-button": "7. スペシャルボタン",
            "help-subtitle-editor": "8. 字幕エディタ",
            "help-segment-adjustment": "9. 字幕セグメントの調整",
            "help-shortcuts": "10. ショートカット",
            "help-privacy-policy": "プライバシーポリシー",
            "help-open-source-licenses": "オープンソースライセンス"
        ],
        .spanish: [
            "help-file-open": "1. Abrir archivos",
            "help-video-player": "2. Reproductor de video",
            "help-global-canvas": "3. Lienzo global",
            "help-zoom-widget": "4. Widget de zoom",
            "help-playhead": "5. Funciones de reproducción",
            "help-touch-widget": "6. Widget táctil",
            "help-special-button": "7. Botones especiales",
            "help-subtitle-editor": "8. Editor de subtítulos",
            "help-segment-adjustment": "9. Ajustar segmentos",
            "help-shortcuts": "10. Atajos",
            "help-privacy-policy": "Política de privacidad",
            "help-open-source-licenses": "Licencias de código abierto"
        ],
        .french: [
            "help-file-open": "1. Ouvrir des fichiers",
            "help-video-player": "2. Lecteur vidéo",
            "help-global-canvas": "3. Canvas global",
            "help-zoom-widget": "4. Widget de zoom",
            "help-playhead": "5. Fonctions de lecture",
            "help-touch-widget": "6. Widget tactile",
            "help-special-button": "7. Boutons spéciaux",
            "help-subtitle-editor": "8. Éditeur de sous-titres",
            "help-segment-adjustment": "9. Ajuster les segments",
            "help-shortcuts": "10. Raccourcis",
            "help-privacy-policy": "Politique de confidentialité",
            "help-open-source-licenses": "Licences open source"
        ],
        .german: [
            "help-file-open": "1. Dateien öffnen",
            "help-video-player": "2. Videoplayer",
            "help-global-canvas": "3. Globales Canvas",
            "help-zoom-widget": "4. Zoom-Widget",
            "help-playhead": "5. Playhead-Funktionen",
            "help-touch-widget": "6. Touch-Widget",
            "help-special-button": "7. Spezialtasten",
            "help-subtitle-editor": "8. Untertitel-Editor",
            "help-segment-adjustment": "9. Segmente anpassen",
            "help-shortcuts": "10. Tastenkombinationen",
            "help-privacy-policy": "Datenschutzrichtlinie",
            "help-open-source-licenses": "Open-Source-Lizenzen"
        ],
        .portuguese: [
            "help-file-open": "1. Abrir arquivos",
            "help-video-player": "2. Reprodutor de vídeo",
            "help-global-canvas": "3. Tela global",
            "help-zoom-widget": "4. Widget de zoom",
            "help-playhead": "5. Recursos do cursor",
            "help-touch-widget": "6. Widget de toque",
            "help-special-button": "7. Botões especiais",
            "help-subtitle-editor": "8. Editor de legendas",
            "help-segment-adjustment": "9. Ajustar segmentos",
            "help-shortcuts": "10. Atalhos",
            "help-privacy-policy": "Política de privacidad",
            "help-open-source-licenses": "Licencias de código abierto"
        ],
        .hindi: [
            "help-file-open": "1. फ़ाइलें खोलें",
            "help-video-player": "2. वीडियो प्लेयर",
            "help-global-canvas": "3. 글로벌 कैनवास",
            "help-zoom-widget": "4. ज़ूम विजेट",
            "help-playhead": "5. प्लेहे드 विशेषताएं",
            "help-touch-widget": "6. स्पर्श विजेट",
            "help-special-button": "7. विशेष बटन",
            "help-subtitle-editor": "8. सबटाइ틀 एडिटर",
            "help-segment-adjustment": "9. सेगमेंट समायोजित करें",
            "help-shortcuts": "10. शॉर्टकट",
            "help-privacy-policy": "गोपनीयता नीति",
            "help-open-source-licenses": "ओपन सोर्स लाइसेंस"
        ],
        .chineseSimplified: [
            "help-file-open": "1. 打开文件",
            "help-video-player": "2. 视频播放器",
            "help-global-canvas": "3. 全局画布",
            "help-zoom-widget": "4. 缩放小部件",
            "help-playhead": "5. 播放头功能",
            "help-touch-widget": "6. 触控小部件",
            "help-special-button": "7. 特殊按钮",
            "help-subtitle-editor": "8. 字幕编辑器",
            "help-segment-adjustment": "9. 调整字幕片段",
            "help-shortcuts": "10. 快捷键",
            "help-privacy-policy": "隐私政策",
            "help-open-source-licenses": "开源许可"
        ]
    ]

    private func localizedSlideDescription(for slideID: String, fallback: String) -> String {
        switch slideID {
        // help-file-open
        case "help-file-open-slide-1":
            return "If the video and subtitle files are in the same folder and have the same name, they will open automatically."
        case "help-file-open-slide-2":
            return "You can also manually select and open individual video or subtitle files separately."
        // help-video-player
        case "help-video-player-slide-1":
            return "Tap the video screen to play or pause the video."
        case "help-video-player-slide-2":
            return "Drag the L-shaped handle in the bottom-left of the video screen to resize the playback area."
        case "help-video-player-slide-3":
            return "Tap the filename or format text at the top-right to view detailed media resolution info."
        // help-global-canvas
        case "help-global-canvas-slide-1":
            return "In the global canvas at the top, empty regions are shown in purple and subtitle regions in blue to present the overall structure."
        case "help-global-canvas-slide-2":
            return "Scrub or tap a specific region on the global canvas to navigate immediately to that video position."
        // help-zoom-widget
        case "help-zoom-widget-slide-1":
            return "Tap the plus and minus buttons on the zoom panel to scale the timeline waveform in or out."
        case "help-zoom-widget-slide-2":
            return "Tap the triangle icon to lock the timeline screen width to an 8-second interval."
        case "help-zoom-widget-slide-3":
            return "Tap the square icon to automatically fit all subtitles of the open media into a single view."
        // help-playhead
        case "help-playhead-slide-1":
            return "Drag the green vertical playhead to navigate to the desired timestamp."
        case "help-playhead-slide-2":
            return "Swipe upward on a subtitle slice target to split the clip at the playhead."
        case "help-playhead-slide-3":
            return "Swipe the green playhead handle downward to align the nearest subtitle edge to the current playhead."
        // help-touch-widget
        case "help-touch-widget-slide-1":
            return "Pinch or spread two fingers on the touch widget to zoom, and scrub horizontally to scroll the timeline."
        case "help-touch-widget-slide-2":
            return "Press and hold the touch widget to turn the playhead purple and enter fine-tuning frame-scrubbing mode."
        case "help-touch-widget-slide-3":
            return "Swipe down with two fingers on the touch widget to split the subtitle segment at the playhead position."
        case "help-touch-widget-slide-4":
            return "Swipe up with two fingers on a subtitle slice target to split the clip at the playhead."
        // help-special-button
        case "help-special-button-slide-1":
            return "Use the previous and next subtitle buttons to the right of the trackpad to navigate between adjacent segments."
        case "help-special-button-slide-2":
            return "Tap the play/loop button to repeatedly listen to and verify only the audio of the selected segment."
        // help-subtitle-editor
        case "help-subtitle-editor-slide-1":
            return "Card colors change: blue for selected, red for adjusted timing, and yellow for edited text."
        case "help-subtitle-editor-slide-2":
            return "Tap Cap to add a subtitle, Row to split empty space, and Del to delete the subtitle."
        case "help-subtitle-editor-slide-3":
            return "Tap the timestamp of a subtitle card to edit start/end times, or double-tap the text area to edit contents."
        case "help-subtitle-editor-slide-4":
            return "Enable LOCK beside the touch widget when you want the keyboard to stay open for continuous subtitle editing."
        // help-segment-adjustment
        case "help-segment-adjustment-slide-1":
            return "Drag the arrow handles on either side of the segment to change the subtitle duration."
        case "help-segment-adjustment-slide-2":
            return "Tap a subtitle segment to select it, then use the arrow or diamond handles for timing adjustments."
        case "help-segment-adjustment-slide-3":
            return "Drag the diamond handle between subtitles to shift the boundary between adjacent segments."
        case "help-segment-adjustment-slide-4":
            return "Drag a segment adjustment handle over an adjacent subtitle to trigger the merge/overwrite popup."
        // help-shortcuts
        case "help-shortcuts-slide-1":
            return "Without an external keyboard, tap with two fingers on the touch widget to undo, and three fingers to redo."
        case "help-shortcuts-slide-2":
            return "Press Space to play/pause or F2 to enter text editing mode when an external keyboard is connected."
        case "help-shortcuts-slide-3":
            return "Press Tab on an external keyboard, or tap I beside playback, to align the nearest subtitle boundary to the current playhead."
        case "help-shortcuts-slide-4":
            return "Use left/right arrows on an external keyboard to scrub frames, and up/down arrows to navigate between subtitles."
        case "help-shortcuts-slide-5":
            return "Hold Control/Shift + left/right arrows to adjust the start time, and Option/Alt + left/right arrows to adjust the end time."
        case "help-shortcuts-slide-6":
            return "Press Control + Delete on an external keyboard to delete the selected subtitle segment."
        case "help-shortcuts-slide-7":
            return "Without an external keyboard, swipe down with two fingers on the touch widget to split the subtitle at the playhead."
        // help-styling
        case "help-styling-slide-1":
            return "Open the style panel to configure available fonts and adjust the text size."
        case "help-styling-slide-2":
            return "Customize alignment (left/center/right) and choose background box visibility or color."
        // help-export
        case "help-export-slide-1":
            return "Click the export menu to save or share as a standard SubRip subtitle file (SRT)."
        case "help-export-slide-3":
            return "Use Export FCPXML in the menu to create a Final Cut-compatible project file. iPad and MacBook variants plus a video-excluded mode let you continue the project in other editors."
        case "help-export-slide-2":
            return "Render subtitles onto the video as a burn-in movie file (MP4, etc.) for final output."
        // help-ruler-cut-pins
        case "help-ruler-cut-pins-slide-1":
            return "The triangle pins above the timeline ruler mark cut boundaries found by video analysis (VAD / cut analysis). Drag a pin left or right to move that cut boundary precisely."
        case "help-ruler-cut-pins-slide-2":
            return "Long-press a pin without moving it to delete that cut boundary. Long-press an empty spot on the ruler to add a new cut boundary there."
        case "help-ruler-cut-pins-slide-3":
            return "Cut boundaries are magnetic snap targets: playhead scrubs and subtitle boundary drags stick to them. Turn on Subtitle Auto Snap in cut analysis to align nearby subtitles to the boundary."
        // help-clip-editing
        case "help-clip-editing-slide-1":
            return "Tap a clip box on the timeline to select it — the selected clip shows a yellow border. While selected, the << and >> buttons turn yellow and jump to the clip's first/last frame."
        case "help-clip-editing-slide-2":
            return "Swipe up with two fingers over the clip area to split the clip at the playhead; swipe further up to delete the nearest cut boundary and merge the clips. Drag the selected clip left or right to reorder it."
        case "help-clip-editing-slide-3":
            return "Use the ✕ button on the video frame to delete the current clip. Run cut analysis from the Video Analysis menu to split clips automatically at detected cut boundaries."
        // help-auto-caption
        case "help-auto-caption-slide-1":
            return "Open Auto Caption in the bottom menu, download a recognition model, and press start to turn speech into subtitles. You can edit finished sentences while recognition is still running."
        case "help-auto-caption-slide-2":
            return "While recognition runs, the menu button turns blue and shows progress. When it finishes, polish the sentences and save."
        case "help-auto-caption-slide-3":
            return "In Settings under System, Model Storage shows how much space downloaded models use and lets you delete unused models to free space."
        // help-video-analysis
        case "help-video-analysis-slide-1":
            return "Video Analysis in the bottom menu has two tabs: VAD and Cut Analysis. Start VAD to mark speech regions as red bands on the waveform; start Cut Analysis to find scene-change cut boundaries."
        case "help-video-analysis-slide-2":
            return "Cut-analysis precision (−10 to +10) is faster with only strong cuts at low values and finds more cuts more thoroughly at high values. Analysis runs in the background so you can keep editing subtitles, and the menu shows blue while it runs."
        case "help-video-analysis-slide-3":
            return "Turn on Auto Cut Boundaries to chain cut detection after VAD, and Subtitle Auto Snap to align nearby subtitles to the boundaries. Move or delete detected boundaries with the triangle pins on the ruler."
        // help-privacy-policy
        case "help-privacy-policy-slide-1":
            return "Taption is an iPad subtitle editor. This policy explains how the app handles files, purchases, permissions, and app data."
        case "help-privacy-policy-slide-2":
            return "What the app does: open subtitle and video files, edit subtitles on a frame-based timeline, and save output locally."
        case "help-privacy-policy-slide-3":
            return "Accounts: the current version does not create user accounts, sign-in profiles, or cloud sync accounts."
        case "help-privacy-policy-slide-4":
            return "Files and content: subtitle text, playback state, waveform data, and edit history stay on your device."
        case "help-privacy-policy-slide-5":
            return "Purchases: Taption's first public release is a paid upfront app and does not include a separate in-app ad-removal purchase."
        case "help-privacy-policy-slide-6":
            return "Advertising: the first public release does not show banner, interstitial, rewarded, export-gate, ATT, or ad-consent surfaces."
        case "help-privacy-policy-slide-7":
            return "Permissions: Photo Library, Speech Recognition, and Microphone access are requested only when the related features are used."
        case "help-privacy-policy-slide-8":
            return "Auto Caption models: downloaded model resources are local machine-learning resource files stored in the app container. They are not executable code and can be removed from the Auto Caption menu."
        case "help-privacy-policy-slide-9":
            return "Diagnostics: local debug logs remain on device and are not transmitted externally."
        case "help-privacy-policy-slide-10":
            return "Contact: send privacy-related questions to support@taption.app."
        // help-open-source-licenses
        case "help-open-source-licenses-slide-1":
            return "Taption is built with the help of open source software libraries."
        case "help-open-source-licenses-slide-2":
            return "libfvad (BSD 3-Clause License): a standalone voice activity detection subset derived from WebRTC."
        case "help-open-source-licenses-slide-3":
            return "Copyright notice: Copyright (c) 2016 Daniel Pirch. All rights reserved."
        case "help-open-source-licenses-slide-4":
            return "Redistribution and use in source and binary forms are permitted when the BSD 3-Clause License conditions are met."
        default:
            return fallback
        }
    }
}

enum HelpTranslationCache {
    private static let schemaVersion = 1
    private static let folderName = "TaptionHelpTranslationCache"

    static func cachedTopics(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> [HelpTopic]? {
        guard language.needsTranslation else { return sourceTopics }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id,
              payload.sourceSignature == sourceSignature,
              topicsMatch(payload.topics, sourceTopics: sourceTopics) else {
            return nil
        }
        return payload.topics
    }

    static func store(
        _ topics: [HelpTopic],
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) {
        guard language.needsTranslation,
              topicsMatch(topics, sourceTopics: sourceTopics) else {
            return
        }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        let payload = Payload(
            schemaVersion: schemaVersion,
            languageID: language.id,
            sourceSignature: sourceSignature,
            topics: topics
        )

        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: [.atomic])
        } catch {
            try? fileManager.removeItem(at: url)
        }
    }

    static func cacheURL(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> URL {
        cacheURL(
            for: language,
            sourceSignature: signature(for: sourceTopics),
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
    }

    private static func cacheURL(
        for language: HelpLanguage,
        sourceSignature: String,
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        cacheRoot(fileManager: fileManager, rootDirectory: rootDirectory)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent("help-\(safeLanguageID(language.id))-\(sourceSignature).json")
    }

    private static func cacheRoot(
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        if let rootDirectory {
            return rootDirectory
        }
        return fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private static func safeLanguageID(_ languageID: String) -> String {
        languageID
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: "/", with: "_")
    }

    private static func topicsMatch(_ topics: [HelpTopic], sourceTopics: [HelpTopic]) -> Bool {
        guard topics.map(\.id) == sourceTopics.map(\.id) else { return false }
        return zip(topics, sourceTopics).allSatisfy { cachedTopic, sourceTopic in
            cachedTopic.slides.map(\.id) == sourceTopic.slides.map(\.id)
                && zip(cachedTopic.slides, sourceTopic.slides).allSatisfy {
                    $0.imageName == $1.imageName
                }
        }
    }

    private static func signature(for topics: [HelpTopic]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for topic in topics {
            update(&hash, with: topic.id)
            update(&hash, with: topic.title)
            update(&hash, with: topic.summary)
            for slide in topic.slides {
                update(&hash, with: slide.id)
                update(&hash, with: slide.imageName ?? "")
                update(&hash, with: slide.description)
            }
        }
        return String(hash, radix: 16)
    }

    private static func update(_ hash: inout UInt64, with value: String) {
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        hash ^= 0xff
        hash &*= 1_099_511_628_211
    }

    private struct Payload: Codable {
        let schemaVersion: Int
        let languageID: String
        let sourceSignature: String
        let topics: [HelpTopic]
    }
}
