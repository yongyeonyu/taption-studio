import Testing
import TaptionCoreEngine
@testable import Taption

@MainActor
struct HelpContentTests {
    private let legalTopicIDs: Set<String> = [
        "help-privacy-policy",
        "help-open-source-licenses"
    ]

    /// The main Help screen lists every topic. Context-help `?` badges were
    /// retired on 2026-09-16, so no topic is hidden behind a surface badge.
    ///
    /// Topics the automated screenshot pipeline illustrates (a subset: the
    /// re-homed topics are animated procedurally instead of captured).
    /// Old tutorial-step topics (`help-tutorial-NN-*`) are not Help topics.
    private static func isTutorialStep(_ topic: HelpTopic) -> Bool {
        topic.id.hasPrefix("help-tutorial-")
    }

    private static let automaticallyCapturedTopicIDs: Set<String> = [
        "help-getting-started",
        "help-timeline-navigation",
        "help-subtitle-editing",
        "help-clip-cut-editing",
        "help-speech-analysis",
        "help-style-export",
        "help-subtitle-learning"
    ]

    /// The reference list. Tutorial steps (`help-tutorial-*`) are a separate
    /// sequential surface with their own tests in `HelpTutorialTests`, so the
    /// reference-list expectations below stay scoped to reference topics.
    private var mainScreenTopics: [HelpTopic] {
        ContextHelpTopicPolicy.mainScreenTopics(HelpContent.topics)
            .filter { !Self.isTutorialStep($0) }
    }

    // The 16 granular feature topics (+2 legal = 18) were consolidated into
    // 6 merged categories (+2 legal = 8) so the topic list displays compactly.
    @Test func helpTopicsStayUniqueAndOrdered() async throws {
        // Owner 2026-09-16: every topic is now on the main list because all
        // surface `?` badges were deleted. The order is driven by `topicOrder`
        // in `Language/screens/help.json`.
        let expectedTopics = [
            "Main Menu",
            "1. Get Started: Open and Play",
            "Video Player, Top Menu and Subtitle Editor",
            "2. Navigate and Zoom the Timeline",
            "3. Edit Subtitles and Shortcuts",
            "4. Edit Clips and Cuts",
            "Touch Widget, Playback Menu and Special Buttons",
            "5. Speech Recognition and Auto Caption Analysis",
            "6. Style and Export",
            "9. Subtitle Learning and AI Training",
            "Privacy Policy",
            "Open Source Notices",
            "Ruler, Playhead and Segment Stack"
        ]

        #expect(mainScreenTopics.map(\.title) == expectedTopics)
        #expect(Set(HelpContent.topicTitles).count == HelpContent.topicTitles.count)
    }

    // Owner directive "주제 분류를 좀 합쳐서 작게 표시": the merged category list must be
    // smaller than the previous 18-topic layout.
    @Test func helpTopicsAreConsolidatedIntoFewerCategories() async throws {
        let previousTopicCount = 18
        #expect(mainScreenTopics.count == 13)
        #expect(mainScreenTopics.count < previousTopicCount)

        let featureTopicCount = mainScreenTopics
            .filter { !legalTopicIDs.contains($0.id) }
            .count
        #expect(featureTopicCount == 11)
    }

    @Test func everyHelpTopicHasAtLeastOneSlide() async throws {
        for topic in HelpContent.topics {
            #expect(!topic.title.isEmpty)
            #expect(!topic.summary.isEmpty)
            #expect(!topic.slides.isEmpty)
            #expect(topic.slides.allSatisfy { !$0.description.isEmpty })
        }
    }

    // Every feature-topic slide must carry a screenshot asset name so none are
    // forgotten when the Help screens are captured; legal topics stay imageless.
    @Test func featureSlidesAssignImageNamesAndLegalSlidesDoNot() async throws {
        for topic in HelpContent.topics where !Self.isTutorialStep(topic) {
            if legalTopicIDs.contains(topic.id) {
                #expect(
                    topic.slides.allSatisfy { $0.imageName == nil },
                    "Legal topic \(topic.id) must not carry slide images"
                )
            } else {
                for slide in topic.slides {
                    let name = try #require(
                        slide.imageName,
                        "\(slide.id) is missing an imageName"
                    )
                    #expect(
                        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "\(slide.id) has an empty imageName"
                    )
                }
            }
        }
    }

    // Screenshots are shared by asset-catalog name, so every assigned name must be
    // unique across all slides or two slides would collide on one image.
    @Test func slideImageNamesAreUniqueAcrossAllTopics() async throws {
        let names = HelpContent.topics
            .flatMap(\.slides)
            .compactMap(\.imageName)

        #expect(Set(names).count == names.count)
        // 6 + 6 + 8 + 5 + 6 + 5 + 3 illustrated feature slides on the Help
        // screen that the screenshot pipeline covers.
        let mainScreenNames = mainScreenTopics
            .filter { Self.automaticallyCapturedTopicIDs.contains($0.id) }
            .flatMap(\.slides)
            .compactMap(\.imageName)
        #expect(mainScreenNames.count == 39)
    }

    // Names are lowercase_snake and prefixed by their topic so the asset catalog
    // stays grouped and collision-free.
    @Test func slideImageNamesFollowTopicPrefixConvention() async throws {
        let prefixes: [String: String] = [
            "help-main-menu": "help_main_menu_",
            "help-getting-started": "help_getting_started_",
            "help-timeline-navigation": "help_timeline_",
            "help-subtitle-editing": "help_subtitle_",
            "help-clip-cut-editing": "help_clip_",
            "help-speech-analysis": "help_speech_",
            "help-style-export": "help_style_",
            // The ruler badge topic and the two topics re-homed from deleted
            // badges (owner captures these by hand / they are animated).
            "help-video-and-editor": "help_video_editor_",
            "help-timeline-segments": "help_timeline_segments_",
            "help-touch-widget": "help_touch_widget_",
            "help-subtitle-learning": "help_subtitle_learning_"
        ]

        // Tutorial steps carry one page-level screenshot per step, not one per
        // bullet, so they are covered by `HelpTutorialTests` instead.
        for topic in HelpContent.topics
        where !legalTopicIDs.contains(topic.id) && !Self.isTutorialStep(topic) {
            let prefix = try #require(prefixes[topic.id], "No prefix mapped for \(topic.id)")
            for slide in topic.slides {
                let name = try #require(slide.imageName)
                #expect(name.hasPrefix(prefix), "\(name) should start with \(prefix)")
                #expect(name == name.lowercased(), "\(name) must be lowercase")
                #expect(!name.contains(" "), "\(name) must not contain spaces")
            }
        }
    }

    // Every topic must carry both English (authoring base) and Korean text so no
    // string is left half-localized after the reorganization.
    @Test func everyHelpTopicHasBothKoreanAndEnglishText() async throws {
        let koreanTopics = HelpLanguage.korean.immediateLocalizedTopics(from: HelpContent.topics)
        let englishTopics = HelpLanguage.english.immediateLocalizedTopics(from: HelpContent.topics)

        #expect(koreanTopics.count == HelpContent.topics.count)
        #expect(koreanTopics.count == englishTopics.count)

        for (korean, english) in zip(koreanTopics, englishTopics) {
            #expect(korean.id == english.id)

            #expect(!korean.title.isEmpty)
            #expect(!korean.summary.isEmpty)
            #expect(korean.slides.allSatisfy { !$0.description.isEmpty })

            #expect(!english.title.isEmpty)
            #expect(!english.summary.isEmpty)
            #expect(english.slides.allSatisfy { !$0.description.isEmpty })

            #expect(korean.slides.count == english.slides.count)

            // Feature topics are authored separately in each language, so the
            // English strings must not fall back to the Korean base text.
            // Tutorial steps are deliberately EXCLUDED: owner decision
            // (2026-09-16) ships them as English source only and lets the
            // on-device translation pipeline localize them per device
            // language, so Korean legitimately matches English until a
            // translation is cached.
            if !legalTopicIDs.contains(korean.id), !Self.isTutorialStep(korean) {
                #expect(korean.title != english.title)
                for (koreanSlide, englishSlide) in zip(korean.slides, english.slides) {
                    #expect(koreanSlide.description != englishSlide.description)
                }
            }
        }
    }

    @Test func helpGettingStartedMentionsOpenPairingAndPlayback() async throws {
        let text = topicText("help-getting-started")
        #expect(text.contains("파일") || text.contains("앨범") || text.contains("프로젝트"))
        #expect(text.contains("파형"))
        #expect(text.contains("재생") || text.contains("일시정지"))
    }

    // Build 34: the zoom row's fit controls are text buttons — a seconds label
    // ("8s") and a percent label — not the retired triangle/square glyphs, so
    // the help must name what is actually printed on them.
    @Test func helpTimelineNavigationMentionsCanvasZoomAndTouch() async throws {
        let text = topicText("help-timeline-navigation")
        #expect(text.contains("보라색") || text.contains("파란색"))
        #expect(text.contains("초 버튼"))
        #expect(text.contains("% 버튼"))
        #expect(!text.contains("세모"))
        #expect(!text.contains("네모"))
        #expect(text.contains("반복") || text.contains("이전") || text.contains("다음"))
    }

    @Test func touchWidgetHelpNamesSlowFastAndBoundarySearchShortcuts() async throws {
        let english = try #require(
            HelpContent.topics.first(where: { $0.id == "help-touch-widget" })
        )
        let englishText = english.slides.map(\.description).joined(separator: " ").lowercased()
        #expect(english.slides.count == 32)
        #expect(english.slides.allSatisfy { $0.description.contains(" — ") })
        #expect(englishText.contains("touch and hold for about 0.2 seconds"))
        #expect(englishText.contains("double tap and hold"))
        #expect(englishText.contains("two-finger double tap"))
        #expect(englishText.contains("two-finger tap"))
        #expect(englishText.contains("three-finger tap"))

        let korean = try #require(
            HelpLanguage.korean
                .immediateLocalizedTopics(from: HelpContent.topics)
                .first(where: { $0.id == "help-touch-widget" })
        )
        let koreanText = korean.slides.map(\.description).joined(separator: " ")
        #expect(korean.slides.count == 32)
        #expect(korean.slides.allSatisfy { $0.description.contains(" — ") })
        #expect(koreanText.contains("약 0.2초 길게 누른 뒤"))
        #expect(koreanText.contains("더블 탭 후 길게 누른 채"))
        #expect(koreanText.contains("두 손가락 더블 탭"))
        #expect(koreanText.contains("두 손가락 탭"))
        #expect(koreanText.contains("세 손가락 탭"))
    }

    /// Build 34: the trackpad badge is the widget's complete gesture reference.
    /// Each expectation below names one SHIPPED contract, so a policy that is
    /// renamed or dropped without touching the help fails here rather than
    /// leaving the popup describing a gesture the widget no longer runs.
    @Test func touchWidgetHelpCoversEveryShippedTrackpadGesture() async throws {
        let korean = try #require(
            HelpLanguage.korean
                .immediateLocalizedTopics(from: HelpContent.topics)
                .first(where: { $0.id == "help-touch-widget" })
        )
        let koreanText = korean.slides.map(\.description).joined(separator: " ")

        // TrackpadFrameDetentPolicy — one-finger travel settles exactly on the
        // selected frame.
        #expect(koreanText.contains("플레이헤드 이동"))
        #expect(koreanText.contains("정확히 멈춥니다"))
        // Touch-and-hold owns frame search; a held double tap owns the 1x…6x ladder.
        #expect(koreanText.contains("프레임 단위 탐색"))
        #expect(koreanText.contains("빠르게 탐색"))
        #expect(koreanText.contains("6배속"))
        // TimelineTrackpadGesturePolicy — two-finger pinch and vertical slice.
        #expect(koreanText.contains("확대·축소"))
        #expect(koreanText.contains("50% 지점"))
        // EditorMultiFingerUndoRedoGestureLayer — 2 = undo, 3 = redo.
        #expect(koreanText.contains("실행 취소 — 두 손가락 탭"))
        #expect(koreanText.contains("다시 실행 — 세 손가락 탭"))
        // SubtitleSplitTrackpadHandleRoutingPolicy — drag moves the handle and
        // the dialog's primary button is the app-standard confirm.
        #expect(koreanText.contains("분할 위치 이동"))
        #expect(koreanText.contains("분할 적용"))
        #expect(!koreanText.contains("반반"))
        // preservesKeyboardOnTouch — the keyboard survives a pad touch.
        #expect(koreanText.contains("키보드를 닫지 않고 다른 프레임 확인"))

        let englishText = try #require(
            HelpContent.topics.first(where: { $0.id == "help-touch-widget" })
        ).slides.map(\.description).joined(separator: " ").lowercased()
        #expect(englishText.contains("search frame by frame"))
        #expect(englishText.contains("search quickly"))
        #expect(englishText.contains("one-finger horizontal drag"))
        #expect(englishText.contains("exact frame"))
        #expect(englishText.contains("three-finger tap"))
        #expect(englishText.contains("move the split point"))
    }

    @Test func helpSubtitleEditingMentionsColorsHandlesAndShortcuts() async throws {
        let text = topicText("help-subtitle-editing")
        #expect(text.contains("파란색") || text.contains("노란색") || text.contains("빨간색"))
        #expect(text.contains("핸들"))
        #expect(text.contains("병합") || text.contains("덮어쓰기"))
        #expect(text.contains("플레이헤드"))
        #expect(text.contains("분할") || text.contains("삭제"))
        #expect(text.contains("스페이스바"))
        #expect(text.contains("f2"))
        #expect(text.contains("실행 취소") || text.contains("다시 실행"))
    }

    @Test func helpClipCutEditingMentionsClipsBoundariesAndSnap() async throws {
        let text = topicText("help-clip-cut-editing")
        #expect(text.contains("클립"))
        #expect(text.contains("컷 경계") || text.contains("삼각 핀"))
        #expect(text.contains("자석") || text.contains("자동 스냅"))
        // `topicText` reads the shipped catalog (Language/screens/help.json →
        // LanguageCatalog.json); HelpContent's Swift `fallbackTopics` is only used
        // when that catalog is empty. The shipped copy says the selected clip gets
        // an emphasized outline, which is what the code actually renders —
        // `nleClipSegmentBoxes` strokes the selected block with
        // `NLEClipStripVisualStyle.selectedClipBoxStroke` over
        // `selectedClipWaveformSurface` (pinned by
        // `fullHeightClipSurfaceOwnsSelectionAndRailOnlyOwnsReorderChrome`).
        // The old "선택과 무관" expectation pinned the opposite claim and only ever
        // matched the dead fallback string.
        #expect(text.contains("선택 클립"))
        #expect(text.contains("노란색"))
        #expect(text.contains("불러오는 즉시"))
    }

    /// AUTORN1130 (FEAT-031 "Help entry"): Help says where the on-device
    /// filler and silence cleanup is, what it needs, and that one undo
    /// restores the cut.
    @Test func helpClipCutEditingExplainsFillerAndSilenceCleanup() async throws {
        let text = topicText("help-clip-cut-editing")
        #expect(text.contains("군말·무음 정리"))
        #expect(text.contains("음성 감지"))
        #expect(text.contains("후보 띠"))
        #expect(text.contains("실행 취소 한 번"))
    }

    @Test func helpSpeechAnalysisMentionsSttVadAndPrecision() async throws {
        let text = topicText("help-speech-analysis")
        #expect(text.contains("자동 자막") || text.contains("모델"))
        #expect(text.contains("vad") || text.contains("컷분석"))
        #expect(text.contains("정밀도"))
        #expect(text.contains("백그라운드"))
        let englishText = HelpLanguage.english
            .immediateLocalizedTopics(from: HelpContent.topics)
            .first(where: { $0.id == "help-speech-analysis" })?
            .slides
            .map(\.description)
            .joined(separator: " ")
            .lowercased() ?? ""
        #expect(englishText.contains("align cuts & gaps"))
        #expect(englishText.contains("deterministic integer-frame midpoint"))
        #expect(englishText.contains("50:50 boundary"))
        #expect(englishText.contains("actually executed boundary model"))
    }

    @Test func helpStyleExportMentionsFontSrtAndFcpxml() async throws {
        let text = topicText("help-style-export")
        #expect(text.contains("글꼴") || text.contains("정렬") || text.contains("배경"))
        #expect(text.contains("srt") || text.contains("저장"))
        #expect(text.contains("fcpxml"))
        #expect(text.contains("내보내기"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel.contains(AppVersion.bundleReleaseTag))
        #expect(HelpContent.versionLabel.contains("(\(AppVersion.bundleBuildNumber))"))
        #expect(HelpContent.versionLabel.contains("LoRA Policy v01.02.00"))
    }

    @Test func helpVersionDetailsExposeAppLibraryEngineAndLearningContracts() {
        let groups = HelpVersionCatalog.groups
        let dependencyGroups = HelpVersionCatalog.dependencyGroups
        let dependencyEntries = dependencyGroups.flatMap(\.entries)
        let dependencyVersions = Dictionary(
            uniqueKeysWithValues: dependencyEntries.compactMap { entry in
                entry.value.map { (entry.id, $0) }
            }
        )
        let expectedDependencyVersions = [
            "dependency-taptionavatarpolicy": "01.00.00",
            "dependency-taptionbottommenukit": "01.01.00",
            "dependency-taptioncoreengine": TaptionCoreEngineVersion.current,
            "dependency-taptioncutanalysisruntime": "1.4.0",
            "dependency-taptioncutanalysiskit": "1.4.0",
            "dependency-taptiondav1d": "1.0.0",
            "dependency-finalierprojectformatkit": "01.04.00",
            "dependency-taptionspeechservercore": "01.00.00",
            "dependency-taptionspeechpolicy": "01.02.00",
            "dependency-taptionsubtitlepolicy": "01.02.00",
            "dependency-taptionthemekit": "01.00.00",
            "dependency-taptionvideooutputkit": "01.01.00",
            "dependency-taptionvadruntime": "01.00.00",
            "dependency-taptionwebmcodecs": "1.1.1",
            "dependency-taption-waveform-runtime": "01.09.00",
            "dependency-swift-package-argmax-oss-swift": "1.0.0",
            "dependency-swift-package-fluidaudio": "0.18.6",
            "dependency-swift-package-swift-argument-parser": "1.8.2",
            "dependency-swift-package-swift-custom-dump": "1.6.1",
            "dependency-swift-package-swift-snapshot-testing": "1.19.2",
            "dependency-swift-package-swift-syntax": "603.0.2",
            "dependency-swift-package-xctest-dynamic-overlay": "1.11.0",
            "dependency-library-dav1d": "1.5.2",
            "dependency-library-libwebm": "1.0.0.32",
            "dependency-library-libvpx": "1.15.2",
            "dependency-library-opus": "1.5.2",
            "dependency-library-webrtc-apm": "v2.1",
            "dependency-library-libfvad": "v1.0-14-g532ab66",
            "dependency-library-taptioncutanalysiskit": "1.4.0",
            "dependency-library-taptiondav1d": "1.0.0",
            "dependency-library-taptionwebmcodecs": "1.1.1"
        ]

        #expect(groups.map(\.kind) == [.appInformation, .packages, .libraries, .buildTest])
        #expect(groups[0].entries.map(\.id) == ["app", "build", "commit", "date"])
        #expect(dependencyGroups.map(\.kind) == [.packages, .libraries, .buildTest])
        #expect(dependencyEntries.count >= expectedDependencyVersions.count)
        #expect(Set(dependencyEntries.map(\.id)).count == dependencyEntries.count)
        #expect(expectedDependencyVersions.allSatisfy { dependencyVersions[$0.key] == $0.value })
        #expect(
            dependencyEntries.allSatisfy {
                $0.sourceOwner?.isEmpty == false
            }
        )
        #expect(
            dependencyEntries.first {
                $0.id == "dependency-taptioncoreengine"
            }?.fallbackTitle == "TaptionCoreEngine"
        )
        #expect(dependencyEntries.allSatisfy { $0.titleKey == nil })
        let packageEntries = dependencyGroups[0].entries
        let libraryEntries = dependencyGroups[1].entries
        let buildTestEntries = dependencyGroups[2].entries
        #expect(packageEntries.count >= 14)
        #expect(libraryEntries.count == 11)
        #expect(
            packageEntries.filter {
                $0.id == "dependency-taptioncutanalysisruntime"
            }.count == 1
        )
        #expect(
            packageEntries.contains {
                $0.id == "dependency-taptioncutanalysiskit"
            } == false
        )
        #expect(packageEntries.allSatisfy { $0.scope == .shipping })
        #expect(
            buildTestEntries.map(\.fallbackTitle)
                == [
                    "eventsource",
                    "mlx-swift",
                    "swift-argument-parser",
                    "swift-asn1",
                    "swift-collections",
                    "swift-crypto",
                    "swift-custom-dump",
                    "swift-huggingface",
                    "swift-jinja",
                    "swift-numerics",
                    "swift-snapshot-testing",
                    "swift-syntax",
                    "TaptionCutAnalysisKit",
                    "TaptionEditorTestSupport",
                    "TaptionSpeechServerCore",
                    "xctest-dynamic-overlay",
                    "yyjson"
                ]
        )
        #expect(buildTestEntries.allSatisfy { $0.scope == .buildTest })
        #expect(
            libraryEntries.allSatisfy { $0.scope == .shipping }
        )
        for entries in [
            packageEntries.filter { $0.scope == .shipping },
            libraryEntries,
            buildTestEntries
        ] {
            let names = entries.map(\.fallbackTitle)
            #expect(
                names == names.sorted {
                    $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
                }
            )
        }
        let displayedLibraryEntries = groups[2].entries
        #expect(displayedLibraryEntries.dropLast(2) == libraryEntries[...])
        #expect(displayedLibraryEntries.suffix(2).map(\.id) == ["lora", "dl"])
        #expect(displayedLibraryEntries.first(where: { $0.id == "lora" })?.value?.contains("01.02.00") == true)
        #expect(displayedLibraryEntries.first(where: { $0.id == "dl" })?.value?.contains("01.02.00") == true)
        #expect(groups[3].entries == buildTestEntries)
    }

    @Test func dependencyVersionCatalogFailsVisiblyForMissingOrInvalidData() {
        let missing = HelpVersionCatalog.dependencyGroups(from: nil)
        #expect(missing.map(\.kind) == [.packages, .libraries, .buildTest])
        #expect(missing.allSatisfy { $0.entries.count == 1 })
        #expect(
            missing.flatMap(\.entries).map(\.id) == [
                "dependency-catalog-unavailable-packages",
                "dependency-catalog-unavailable-libraries",
                "dependency-catalog-unavailable-build_test"
            ]
        )
        #expect(missing.flatMap(\.entries).allSatisfy { $0.value == nil })
        #expect(
            missing.flatMap(\.entries).allSatisfy {
                $0.titleKey == AppUIStrings.helpVersionDependencyCatalogKey
            }
        )

        let invalidSchema = Data(
            #"{"schemaVersion":1,"entries":[]}"#.utf8
        )
        #expect(
            HelpVersionCatalog.dependencyGroups(from: invalidSchema)
                == missing
        )
        let missingMetadata = Data(
            #"{"schemaVersion":3,"entries":[{"id":"same","name":"A","version":"1","kind":"library"}]}"#.utf8
        )
        #expect(
            HelpVersionCatalog.dependencyGroups(from: missingMetadata)
                == missing
        )
        let duplicate = Data(
            #"{"schemaVersion":3,"entries":[{"id":"same","name":"A","version":"1","kind":"library","sourceOwner":"a","scope":"shipping"},{"id":"same","name":"B","version":"2","kind":"package","sourceOwner":"b","scope":"build_test"}]}"#.utf8
        )
        #expect(
            HelpVersionCatalog.dependencyGroups(from: duplicate)
                == missing
        )
    }

    @Test func helpVersionGroupLabelsUseAuthoredKoreanCopy() {
        let korean = AppUILocalization(language: .korean)

        #expect(korean.text(
            key: AppUIStrings.helpVersionAppInformationTitleKey,
            source: AppUIStrings.helpVersionAppInformationTitle
        ) == "앱 정보")
        #expect(korean.text(
            key: AppUIStrings.helpVersionPackagesTitleKey,
            source: AppUIStrings.helpVersionPackagesTitle
        ) == "패키지")
        #expect(korean.text(
            key: AppUIStrings.helpVersionLibrariesTitleKey,
            source: AppUIStrings.helpVersionLibrariesTitle
        ) == "라이브러리")
        #expect(korean.text(
            key: AppUIStrings.helpVersionBuildTestTitleKey,
            source: AppUIStrings.helpVersionBuildTestTitle
        ) == "빌드/테스트 전용(비출시)")
        #expect(korean.text(
            key: AppUIStrings.helpVersionDateKey,
            source: AppUIStrings.helpVersionDateTitle
        ) == "날짜")
    }

    @Test func helpPrivacyPolicyContainsCanonicalOwnerAndRetentionFields() async throws {
        let english = try #require(
            HelpContent.topics.first(where: { $0.id == "help-privacy-policy" })
        )
        let korean = try #require(
            HelpLanguage.korean
                .immediateLocalizedTopics(from: HelpContent.topics)
                .first(where: { $0.id == "help-privacy-policy" })
        )
        let englishText = english.slides.map(\.description).joined(separator: " ").lowercased()
        let koreanText = "\(korean.summary) \(korean.slides.map(\.description).joined(separator: " "))"

        #expect(english.slides.count == 10)
        #expect(englishText.contains("controller / seller: bokkiyaw."))
        #expect(!englishText.contains("yongyeon"))
        #expect(englishText.contains("support@bokkiyaw.com"))
        #expect(englishText.contains("previous 24 hours"))
        #expect(englishText.contains("share sheet closes"))
        #expect(englishText.contains("first released publicly on the app store"))
        #expect(englishText.contains("offered worldwide"))
        #expect(englishText.contains("no separate public-facing business address"))
        #expect(!englishText.contains("pending legal owner confirmation"))
        #expect(korean.slides.count == english.slides.count)
        #expect(koreanText.contains("판매자: BOKKIYAW."))
        #expect(!koreanText.contains("Yongyeon"))
        #expect(koreanText.contains("support@bokkiyaw.com"))
        #expect(koreanText.contains("이전 24시간"))
        #expect(koreanText.contains("공유 시트가 닫히면"))
    }

    @Test func helpOpenSourceNoticeBrowserIsScopedAndCanonical() async throws {
        let text = topicText("help-open-source-licenses")
        let englishTopic = HelpLanguage.english
            .immediateLocalizedTopics(from: HelpContent.topics)
            .first(where: { $0.id == "help-open-source-licenses" })
        let englishText = englishTopic?
            .slides
            .map(\.description)
            .joined(separator: " ")
            .lowercased() ?? ""

        #expect(englishTopic?.slides.count == 1)
        #expect(text.contains("open source") || text.contains("notices") || text.contains("오픈소스") || text.contains("고지"))
        #expect(englishText.contains("commercially compatible"))
        #expect(englishText.contains("every notice file"))
        #expect(HelpNoticeCatalog.definitions.count == 15)
        #expect(Set(HelpNoticeCatalog.definitions.map(\.id)).count == HelpNoticeCatalog.definitions.count)
        #expect(
            Set(HelpNoticeCatalog.requiredFileNames).count
                == HelpNoticeCatalog.requiredFileNames.count
        )
        #expect(
            HelpNoticeCatalog.requiredFileNames.allSatisfy {
                !$0.localizedCaseInsensitiveContains("vlc")
                    && !$0.localizedCaseInsensitiveContains("ffmpeg")
            }
        )
        #expect(!text.contains("swiftvlc"))
    }

    @Test func everyBundledThirdPartyNoticeIsReachableFromOneCatalogTab() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let noticesDirectory = repositoryRoot
            .appendingPathComponent("Taption/Resources/ThirdPartyNotices")
        let bundledFileNames = try FileManager.default
            .contentsOfDirectory(atPath: noticesDirectory.path)
            .filter { $0 != "Taption-Third-Party-Notice-Index.txt" }

        #expect(Set(bundledFileNames) == Set(HelpNoticeCatalog.requiredFileNames))
        for fileName in bundledFileNames {
            let text = try String(
                contentsOf: noticesDirectory.appendingPathComponent(fileName),
                encoding: .utf8
            )
            #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @Test func appBundleLoadsEveryThirdPartyNotice() {
        let catalog = HelpNoticeCatalog.load(bundle: .main)

        #expect(catalog.isComplete)
        #expect(catalog.missingFiles.isEmpty)
        #expect(catalog.components.count == HelpNoticeCatalog.definitions.count)
    }

    private func topicText(_ id: String) -> String {
        let koreanTopics = HelpLanguage.korean.immediateLocalizedTopics(
            from: HelpContent.topics
        )
        guard let topic = koreanTopics.first(where: { $0.id == id }) else {
            return ""
        }
        let slideText = topic.slides.map(\.description).joined(separator: " ")
        return "\(topic.summary) \(slideText)".lowercased()
    }
}
