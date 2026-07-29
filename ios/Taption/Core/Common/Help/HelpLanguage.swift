import Foundation

enum HelpLanguage: String, CaseIterable, Identifiable, Equatable, Sendable {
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
        self != .english && self != .korean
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
        guard self != .english else { return topics }
        if self == .korean {
            let localized = AppLanguageCatalog.helpTopics(language: .korean)
            // Match by id, not by whole-list equality. The caller may legitimately
            // pass a SUBSET of the catalog — the main Help screen hides the badge-only
            // context topics (`ContextHelpTopicPolicy`), and the trackpad/ruler `?`
            // popups pass a single topic. Whole-list equality made either case fall
            // back to English. Still fail-closed: if any requested id is missing from
            // the Korean catalog the source topics are returned untouched.
            let localizedByID = Dictionary(
                localized.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            guard topics.allSatisfy({ localizedByID[$0.id] != nil }) else { return topics }
            return topics.compactMap { localizedByID[$0.id] }
        }
        // N/A languages show the editable English base immediately. The Help
        // screen then runs Apple Translation from English and caches the result.
        return topics
    }

    private func immediateSummary(for topicID: String, localizedTitle: String) -> String {
        switch self {
        case .english:
            switch topicID {
            case "help-getting-started": return "Open video and subtitle files, then play and inspect the media to start editing."
            case "help-timeline-navigation": return "See the whole structure, zoom in and out, and jump to any position fast."
            case "help-subtitle-editing": return "Select subtitles to fix text, timing, and length, and edit faster with the playhead and shortcuts."
            case "help-clip-cut-editing": return "Split, move, and merge timeline clips, and fine-tune cut boundaries on the ruler."
            case "help-speech-analysis": return "Turn speech into subtitles, and analyze speech regions and scene changes."
            case "help-style-export": return "Refine how subtitles look, then export the finished result in the format you need."
            case "help-privacy-policy": return "Review how Taption handles files, purchases, permissions, and local app data."
            case "help-open-source-licenses": return "View the open source software licenses bundled with Taption."
            default: return localizedTitle
            }
        case .korean:
            switch topicID {
            case "help-getting-started":
                return "영상과 자막을 불러오고 재생하며 화면을 확인합니다."
            case "help-timeline-navigation":
                return "전체 구조를 보고 확대·축소하며 원하는 위치로 이동합니다."
            case "help-subtitle-editing":
                return "자막을 선택해 텍스트·시간·길이를 고치고 단축키로 빠르게 편집합니다."
            case "help-clip-cut-editing":
                return "클립을 나누고 합치며 룰러의 컷 경계를 편집합니다."
            case "help-speech-analysis":
                return "음성을 자막으로 바꾸고 말 구간과 장면 전환을 분석합니다."
            case "help-style-export":
                return "자막 모양을 다듬고 결과물을 원하는 형식으로 내보냅니다."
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
            "help-getting-started": "1. Get Started: Open and Play",
            "help-timeline-navigation": "2. Navigate and Zoom the Timeline",
            "help-subtitle-editing": "3. Edit Subtitles and Shortcuts",
            "help-clip-cut-editing": "4. Edit Clips and Cuts",
            "help-speech-analysis": "5. Speech Recognition and Video Analysis",
            "help-style-export": "6. Style and Export",
            "help-privacy-policy": "Privacy Policy",
            "help-open-source-licenses": "Open Source Licenses"
        ],
        .korean: [
            "help-getting-started": "1. 시작하기: 열고 재생하기",
            "help-timeline-navigation": "2. 타임라인 이동과 확대",
            "help-subtitle-editing": "3. 자막 편집과 단축키",
            "help-clip-cut-editing": "4. 클립과 컷 편집",
            "help-speech-analysis": "5. 음성 인식과 영상 분석",
            "help-style-export": "6. 스타일과 내보내기",
            "help-privacy-policy": "개인정보 처리방침",
            "help-open-source-licenses": "오픈소스 라이선스"
        ],
        .japanese: [
            "help-getting-started": "1. 開いて再生する",
            "help-timeline-navigation": "2. タイムラインの移動とズーム",
            "help-subtitle-editing": "3. 字幕編集とショートカット",
            "help-clip-cut-editing": "4. クリップとカットの編集",
            "help-speech-analysis": "5. 音声認識と映像解析",
            "help-style-export": "6. スタイルと書き出し",
            "help-privacy-policy": "プライバシーポリシー",
            "help-open-source-licenses": "オープンソースライセンス"
        ],
        .spanish: [
            "help-getting-started": "1. Abrir y reproducir",
            "help-timeline-navigation": "2. Navegar y ampliar la línea de tiempo",
            "help-subtitle-editing": "3. Editar subtítulos y atajos",
            "help-clip-cut-editing": "4. Editar clips y cortes",
            "help-speech-analysis": "5. Reconocimiento de voz y análisis de video",
            "help-style-export": "6. Estilo y exportación",
            "help-privacy-policy": "Política de privacidad",
            "help-open-source-licenses": "Licencias de código abierto"
        ],
        .french: [
            "help-getting-started": "1. Ouvrir et lire",
            "help-timeline-navigation": "2. Naviguer et zoomer la timeline",
            "help-subtitle-editing": "3. Modifier les sous-titres et raccourcis",
            "help-clip-cut-editing": "4. Modifier les clips et les coupes",
            "help-speech-analysis": "5. Reconnaissance vocale et analyse vidéo",
            "help-style-export": "6. Style et exportation",
            "help-privacy-policy": "Politique de confidentialité",
            "help-open-source-licenses": "Licences open source"
        ],
        .german: [
            "help-getting-started": "1. Öffnen und abspielen",
            "help-timeline-navigation": "2. Timeline navigieren und zoomen",
            "help-subtitle-editing": "3. Untertitel bearbeiten und Kurzbefehle",
            "help-clip-cut-editing": "4. Clips und Schnitte bearbeiten",
            "help-speech-analysis": "5. Spracherkennung und Videoanalyse",
            "help-style-export": "6. Stil und Export",
            "help-privacy-policy": "Datenschutzrichtlinie",
            "help-open-source-licenses": "Open-Source-Lizenzen"
        ],
        .portuguese: [
            "help-getting-started": "1. Abrir e reproduzir",
            "help-timeline-navigation": "2. Navegar e ampliar a linha do tempo",
            "help-subtitle-editing": "3. Editar legendas e atalhos",
            "help-clip-cut-editing": "4. Editar clipes e cortes",
            "help-speech-analysis": "5. Reconhecimento de voz e análise de vídeo",
            "help-style-export": "6. Estilo e exportação",
            "help-privacy-policy": "Política de privacidade",
            "help-open-source-licenses": "Licenças de código aberto"
        ],
        .hindi: [
            "help-getting-started": "1. खोलें और चलाएं",
            "help-timeline-navigation": "2. टाइमलाइन नेविगेट और ज़ूम करें",
            "help-subtitle-editing": "3. सबटाइटल संपादन और शॉर्टकट",
            "help-clip-cut-editing": "4. क्लिप और कट संपादन",
            "help-speech-analysis": "5. वाक् पहचान और वीडियो विश्लेषण",
            "help-style-export": "6. स्टाइल और निर्यात",
            "help-privacy-policy": "गोपनीयता नीति",
            "help-open-source-licenses": "ओपन सोर्स लाइसेंस"
        ],
        .chineseSimplified: [
            "help-getting-started": "1. 打开并播放",
            "help-timeline-navigation": "2. 浏览与缩放时间线",
            "help-subtitle-editing": "3. 编辑字幕与快捷键",
            "help-clip-cut-editing": "4. 编辑片段与剪切点",
            "help-speech-analysis": "5. 语音识别与视频分析",
            "help-style-export": "6. 样式与导出",
            "help-privacy-policy": "隐私政策",
            "help-open-source-licenses": "开源许可"
        ]
    ]

    private func localizedSlideDescription(for slideID: String, fallback: String) -> String {
        switch slideID {
        // help-getting-started
        case "help-getting-started-slide-1":
            return "File opens video and subtitle files from the Files app. If the video and subtitle share the same folder and the same name, they open together automatically."
        case "help-getting-started-slide-2":
            return "The Video menu also loads clips from your Photos library, and Project reopens saved work. You can also select and open a subtitle file on its own."
        case "help-getting-started-slide-3":
            return "The waveform is drawn automatically when you load a video. A video without audio can still be edited using the ruler and subtitle segments. As device conditions change, Taption adapts editor detail while preserving original media and export quality."
        case "help-getting-started-slide-4":
            return "Tap the video screen to toggle play and pause."
        case "help-getting-started-slide-5":
            return "Drag the L-shaped handle in the bottom-left of the video screen to resize the playback area."
        case "help-getting-started-slide-6":
            return "Tap the filename or format text at the top-right to view detailed media info such as resolution and format."
        // help-timeline-navigation
        case "help-timeline-navigation-slide-1":
            return "The global canvas at the top shows empty regions in purple and subtitle regions in blue for the overall structure. Scrub or tap a region to jump straight to that position."
        case "help-timeline-navigation-slide-2":
            return "Use the plus and minus buttons on the zoom panel to scale the waveform in or out precisely."
        case "help-timeline-navigation-slide-3":
            return "The triangle icon fits the screen to an 8-second window. Subtitle editing is available from this zoom through maximum zoom; wider ranges and the square icon's fit-to-view are read-only for playback and navigation."
        case "help-timeline-navigation-slide-4":
            return "Pinch or spread two fingers on the touch widget to zoom the waveform, and scrub horizontally to scroll the timeline."
        case "help-timeline-navigation-slide-5":
            return "Press and hold the touch widget to turn the playhead purple and enter fine frame-scrubbing mode."
        case "help-timeline-navigation-slide-6":
            return "The yellow << and >> buttons move from the playhead to the nearest subtitle start/end or clip boundary in sorted order, regardless of what is selected. The loop button repeats only the selected segment."
        // help-subtitle-editing
        case "help-subtitle-editing-slide-1":
            return "Subtitle colors show state: blue for selected, red for adjusted timing, and yellow for edited text."
        case "help-subtitle-editing-slide-2":
            return "Cap adds a new subtitle, Row splits an empty gap, and Del deletes the selected subtitle. Tap a timestamp to edit start/end times, or double-tap the text to edit its content."
        case "help-subtitle-editing-slide-3":
            return "Drag the arrow handles on either side of a segment to change subtitle length; long-press a handle until it turns neon yellow to move the segment without changing its length."
        case "help-subtitle-editing-slide-4":
            return "Drag the diamond handle between subtitles to shift only the shared boundary, and drag an adjustment handle over an adjacent subtitle to open the merge/overwrite popup."
        case "help-subtitle-editing-slide-5":
            return "The green bean starts at the playhead center. Drag the playhead or two fingers downward to catch at the 50% split detent; hold for 0.5 seconds to arm delete. A hard sweep before the hold remains pinned to split. Returning to center catches for 0.5 seconds, and releasing there does nothing."
        case "help-subtitle-editing-slide-6":
            return "Long-press the move button at the center of the floating keyboard until it lights up white to reposition the keyboard anywhere you like."
        case "help-subtitle-editing-slide-7":
            return "⌨️ Keyboard shortcuts: Space plays or pauses, F2 edits the selected subtitle, ESC cancels editing, a popup, or clip selection, and Enter confirms an edit or popup. ESC+left/right performs the playback << / >> jump and accelerates when held. Left/right steps one frame (hold to accelerate), Shift+left/right opens overwrite actions for the previous or next subtitle, and Tab aligns a subtitle boundary within 3 seconds to the playhead. While editing text, up/down moves to the beginning/end of the current subtitle, and Shift+Enter inserts a line break in the current subtitle."
        case "help-subtitle-editing-slide-8":
            return "⌨️ Editing shortcuts: Delete removes a character at the caret or deletes the selected subtitle as one undo step. Press Shift alone to open slicing; use left/right and Enter in the split window. Shift+left/right opens overwrite actions for the previous/next subtitle from the current selection. Use arrows to focus a popup action, Enter to apply, and ESC to cancel. Control/Command+left/right adjusts the subtitle start and Option/Alt+left/right adjusts its end. Command+B splits a clip, Option+[ / ] trims the selected clip edge to the playhead, and Command+Option+left/right reorders it; these modified clip commands also work while subtitle text is being edited. Command+Z undoes; Shift+Command+Z or Command+Y redoes. M adds a marker and [ / ] jumps between markers."
        // help-clip-cut-editing
        case "help-clip-cut-editing-slide-1":
            return "Tap a timeline clip to show vertically centered trim arrows. The selected clip gets an emphasized outline, while only the clip under the playhead has a yellow waveform. << and >> visit the nearest subtitle or clip boundary."
        case "help-clip-cut-editing-slide-2":
            return "Swipe up with two fingers over the clip area to catch at the 50% split detent. Hold there for 0.5 seconds to arm merge; a hard sweep before the hold remains pinned to split. Returning to center catches for 0.5 seconds, and releasing at center does nothing. Drag a selected clip left or right to reorder it."
        case "help-clip-cut-editing-slide-3":
            return "Use the ✕ button on the video frame to delete the current clip. Running Cut Analysis from Video Analysis splits clips automatically at the detected cut boundaries."
        case "help-clip-cut-editing-slide-4":
            return "User markers are red with a yellow outline. Tap an empty ruler spot or press M on a hardware keyboard to create one and enter a memo; tap a marker to edit its memo, or long-press it to delete. Cut Analysis does not create marker pins."
        case "help-clip-cut-editing-slide-5":
            return "Cut boundaries are magnetic snap targets, so playhead scrubs and subtitle-boundary drags stick to them. Imported subtitles align immediately to existing cuts, and Subtitle Auto Snap realigns and displays them as each new cut is confirmed."
        // help-speech-analysis
        case "help-speech-analysis-slide-1":
            return "In Auto Caption (STT), pick a recognition model, download it, and press start to turn speech into subtitles. You can edit finished sentences before recognition completes."
        case "help-speech-analysis-slide-2":
            return "While recognition runs, the menu button turns blue and shows progress. When it finishes, polish the sentences and save."
        case "help-speech-analysis-slide-3":
            return "In Settings › System, Recognition Model Storage shows how much space downloaded models use and lets you delete unused models to free space."
        case "help-speech-analysis-slide-4":
            return "Video Analysis has VAD, Cut Analysis, and Speaker Recognition tabs. VAD marks speech regions on the waveform, Cut Analysis finds scene-change boundaries, and Speaker Recognition groups subtitle voices into up to four speakers on device. It only labels who is speaking — subtitle timing, text, and line count never change — and a caption already written as two dialogue lines gets a speaker per line."
        case "help-speech-analysis-slide-5":
            return "Cut-analysis precision (−10 to +10) is faster with only strong cuts at low values and finds more cuts at high values. Cut Analysis and Auto Caption use background-compatible processing that does not require GPU permission; force-quitting stops them."
        case "help-speech-analysis-slide-6":
            return "Turn on Auto Cut Boundaries so cut detection follows VAD, and Subtitle Auto Snap so nearby subtitles align to the boundaries. Align Cuts & Gaps moves only the closest subtitle edge to each exact cut. When no cut exists, it closes gaps up to three seconds at a VAD edge or 50:50 midpoint. It also repairs overlapping captions and trims or removes overlapping silence rows."
        // help-style-export
        case "help-style-export-slide-1":
            return "In the Caption panel's Text tab, choose a font and size, and adjust alignment, line spacing, weight, and color."
        case "help-style-export-slide-2":
            return "The Background tab controls the background box visibility, color, and opacity; the Effect tab sets the border and shadow."
        case "help-style-export-slide-3":
            return "Use the Save menu to save or share a standard SubRip file (SRT). In Settings you can choose plain text or speaker-color formatting."
        case "help-style-export-slide-4":
            return "In the Caption panel's Export tab, render a subtitles-only video or a burn-in video with subtitles (MP4/MOV) for your final output."
        case "help-style-export-slide-5":
            return "In the FCPXML menu, choose For iPad or For Mac and an exclude-video mode to build a Final Cut-compatible project and continue in other editors."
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
            return "Taption is built with open source software and on-device machine-learning resources."
        case "help-open-source-licenses-slide-2":
            return "dav1d 1.5.2 (BSD 2-Clause License and AOM Patent License 1.0) decodes AV1 only when the native Apple media path cannot decode the source."
        case "help-open-source-licenses-slide-3":
            return "libwebm 1.0.0.32 demuxes WebM, libvpx 1.15.2 decodes VP8/VP9, and Opus 1.5.2 decodes Opus audio under BSD 3-Clause terms and the applicable WebM patent grants."
        case "help-open-source-licenses-slide-4":
            return "AVFoundation, Core Media, and VideoToolbox create the HEVC/AAC compatibility output. Taption does not bundle VLC or FFmpeg."
        case "help-open-source-licenses-slide-5":
            return "WhisperKit from Argmax OSS 1.0.0 runs speech recognition under the MIT License. Its notices cover Apache 2.0 swift-transformers-derived code; downloaded OpenAI Whisper model code and weights are MIT-licensed."
        case "help-open-source-licenses-slide-6":
            return "libfvad provides WebRTC-derived voice activity detection under the BSD 3-Clause License. WebRTC audio processing, Abseil, RNNoise, and applicable patent notices are also included."
        case "help-open-source-licenses-slide-7":
            return "Taption's shipping speaker diarization is first-party code. It links no third-party diarization library and downloads no diarization weights."
        case "help-open-source-licenses-slide-8":
            return "Complete third-party license and patent texts are included in the app bundle and enumerated by Taption-Third-Party-Notice-Index.txt."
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
