import Testing
@testable import Taption

struct HelpContentTests {
    @Test func helpTopicsCoverRoadmapPolicySnapshot() async throws {
        let expectedTopics = [
            "Quick Start",
            "Open Files",
            "Edit Subtitles",
            "Video Player",
            "Timeline",
            "Split",
            "Merge",
            "Caption",
            "Export",
            "Free and Premium",
            "Privacy",
            "Known Limits",
            "Open Source"
        ]

        #expect(HelpContent.topicTitles == expectedTopics)
        #expect(Set(HelpContent.topicTitles).count == HelpContent.topicTitles.count)
    }

    @Test func helpTopicsExposeDesktopLikeSections() async throws {
        for topic in HelpContent.topics {
            #expect(!topic.summary.isEmpty)
            #expect(topic.sections.map(\.title) == ["How To Use", "Examples", "Notes"])
            #expect(topic.sections.allSatisfy { !$0.items.isEmpty })
        }
    }

    @Test func editSubtitlesHelpMentionsTouchEditingAndValidation() async throws {
        let text = topicText("edit-subtitles")

        #expect(text.contains("row number or time tag"))
        #expect(text.contains("Tap subtitle editor text once"))
        #expect(text.contains("double-tap it"))
        #expect(text.contains("show the keyboard"))
        #expect(text.contains("Double-tap a timeline subtitle segment"))
        #expect(text.contains("tap the video player once"))
        #expect(text.contains("next player action begins"))
        #expect(text.contains("floating white cross navigation overlay"))
        #expect(text.contains("Long-press its center circle for 0.5 seconds"))
        #expect(text.contains("center icon turns fluorescent blue"))
        #expect(text.contains("Up and Down move to the previous or next editable subtitle row"))
        #expect(text.contains("Left and Right move the text cursor"))
        #expect(text.contains("disabled in gray"))
        #expect(text.contains("Shift+Enter"))
        #expect(text.contains("two visible lines"))
        #expect(text.contains("fluorescent pink"))
        #expect(text.contains("two fingers to Undo"))
        #expect(text.contains("three fingers to Redo"))
        #expect(text.contains("first loaded state"))
        #expect(!text.contains("bottom bar"))
        #expect(text.contains("Tap Settings from the footer menu"))
        #expect(text.contains("invert trackpad direction"))
        #expect(text.contains("White Mode"))
        #expect(text.contains("timeline text size together"))
        #expect(text.contains("tap outside the popup"))
        #expect(text.contains("Tap Voice from the footer menu"))
        #expect(text.contains("Voice panel"))
        #expect(text.contains("next available action"))
        #expect(text.contains("Load Video"))
        #expect(text.contains("Move the playhead into a gap"))
        #expect(text.contains("temporary start boundary"))
        #expect(text.contains("Tap Live VAD"))
        #expect(text.contains("start live microphone capture"))
        #expect(text.contains("tap outside that panel to cancel it"))
        #expect(text.contains("Voice input pending"))
        #expect(text.contains("tap Voice again"))
        #expect(text.contains("live speech-to-text panel"))
        #expect(text.contains("Voice -> Script"))
        #expect(text.contains("Left, Right, Restart, and Record"))
        #expect(text.contains("tap Stop when the line is done"))
        #expect(text.contains("start Live VAD capture"))
        #expect(text.contains("next step is always visible"))
        #expect(text.contains("Speech Recognition and Microphone permission only when you start live voice input"))
        #expect(text.contains("subtitle editor speaker chips"))
        #expect(text.contains("Tap Del on a silence row"))
        #expect(text.contains("Tap Sub on a silence row"))
        #expect(!text.contains("Tap a silence row plus button"))
        #expect(text.contains("pull the later subtitle timing earlier"))
        #expect(text.contains("draggable fluorescent-blue scrollbar"))
        #expect(text.contains("minimum safe left inset"))
        #expect(text.contains("MM:SS.CC"))
        #expect(text.contains("MM:SS"))
        #expect(text.contains("large text mode"))
        #expect(text.contains("monospaced"))
        #expect(text.contains("actual length changes"))
        #expect(text.contains("fluorescent yellow"))
        #expect(text.contains("until Save completes"))
        #expect(text.contains("overlap"))
    }

    @Test func quickStartHelpMentionsFrameFirstTouchWorkflow() async throws {
        let text = topicText("quick-start")

        #expect(text.contains("Open File"))
        #expect(text.contains("Open Video"))
        #expect(text.contains("Photos"))
        #expect(text.contains("play a video directly"))
        #expect(text.contains("touch or Apple Pencil"))
        #expect(text.contains("keyboard"))
        #expect(text.contains("frame-first"))
    }

    @Test func openFilesHelpMentionsMatchingFilenamePairs() async throws {
        let text = topicText("open-files")

        #expect(text.contains("same-basename"))
        #expect(text.contains("same folder"))
        #expect(text.contains("automatically scans"))
        #expect(text.contains(".aissproj"))
        #expect(text.contains("editable final.srt track"))
        #expect(text.contains("Photos picker"))
        #expect(text.contains("selected video"))
        #expect(text.contains("without copying it into app storage"))
        #expect(text.contains("no separate folder-selection step"))
        #expect(text.contains("Recent Projects"))
        #expect(text.contains("open the project again with Open File"))
        #expect(text.contains("interview.srt"))
        #expect(text.contains("interview.MP4"))
        #expect(text.contains(".SRT"))
        #expect(text.contains("travel.mov"))
    }

    @Test func videoPlayerHelpMentionsLightweightFrameSync() async throws {
        let text = topicText("video-player")

        #expect(text.contains("lightweight player"))
        #expect(text.contains("footer transport buttons"))
        #expect(text.contains("Tap the center of the player"))
        #expect(text.contains("temporary center overlay icon"))
        #expect(text.contains("bottom-left corner of the player"))
        #expect(text.contains("two-line time and frame badge"))
        #expect(text.contains("built-in number pad"))
        #expect(text.contains("replace the selected current frame"))
        #expect(text.contains("preview that frame in the player behind the popup"))
        #expect(text.contains("confirm with OK"))
        #expect(text.contains("restore the original frame"))
        #expect(text.contains("Tap the dimmed background to restore the original frame"))
        #expect(!text.contains("Use Cancel"))
        #expect(text.contains("bottom-right corner of the player"))
        #expect(text.contains("Tap the filename and video info area"))
        #expect(text.contains("filename stays visible in a shortened form"))
        #expect(text.contains("metadata line trims away first"))
        #expect(text.contains("Video Info"))
        #expect(text.contains("recorded date"))
        #expect(text.contains("camera tags"))
        #expect(text.contains("location tags"))
        #expect(text.contains("codec, bit rate, audio"))
        #expect(text.contains("pixel format"))
        #expect(text.contains("YCbCr"))
        #expect(text.contains("HDR details"))
        #expect(text.contains("popup number pad instead of the system keyboard"))
        #expect(text.contains("tap the dimmed background to close it"))
        #expect(text.contains("video overlay, subtitle editor row, and segment track selection match"))
        #expect(text.contains("AVPlayerLayer"))
    }

    @Test func exportHelpMentionsHardwareEncodingAndNonLosslessBurnedRender() async throws {
        let text = topicText("export")

        #expect(text.contains("AVFoundation and VideoToolbox"))
        #expect(text.contains("resolution, frame rate, and orientation"))
        #expect(text.contains("codec family"))
        #expect(text.contains("bitrate and color metadata"))
        #expect(text.contains("mathematically lossless"))
    }

    @Test func timelineHelpMentionsDesktopEditingToolsAndFrameRules() async throws {
        let text = topicText("timeline")

        #expect(text.contains("global canvas"))
        #expect(text.contains("silence and subtitle lanes"))
        #expect(text.contains("glow fluorescent red on the global canvas"))
        #expect(text.contains("arrows"))
        #expect(text.contains("diamonds"))
        #expect(text.contains("trackpad area"))
        #expect(text.contains("dimmed dotted main trackpad area"))
        #expect(text.contains("drag with one finger"))
        #expect(text.contains("Double tap the trackpad"))
        #expect(text.contains("first tap on the trackpad only closes that edit"))
        #expect(text.contains("special touch area"))
        #expect(text.contains("quick playback toggle"))
        #expect(text.contains("file edge"))
        #expect(text.contains("first or last visible subtitle"))
        #expect(text.contains("press and hold with one finger"))
        #expect(text.contains("fluorescent purple"))
        #expect(text.contains("Pinch with two fingers"))
        #expect(text.contains("fine playhead-centered zoom"))
        #expect(text.contains("fluorescent-blue subtitle editor scrollbar sideways"))
        #expect(text.contains("horizontal gray handle"))
        #expect(text.contains("Touch a timeline subtitle segment to select it immediately"))
        #expect(text.contains("bottom rectangular split handle"))
        #expect(text.contains("magnetic snapping"))
        #expect(text.contains("pauses once without changing the neighbor duration"))
        #expect(text.contains("move only the current subtitle"))
        #expect(text.contains("Diamonds stay hidden across silence gaps"))
        #expect(text.contains("fluorescent pink boundary glow"))
        #expect(text.contains("Drag a diamond only on an already attached boundary"))
        #expect(text.contains("Keep dragging after that first stop to resize while attached"))
        #expect(text.contains("When you reach the far edge of the next subtitle"))
        #expect(text.contains("fluorescent green while selected"))
        #expect(text.contains("move the playhead"))
        #expect(text.contains("pushing an arrow moves the neighbor"))
        #expect(text.contains("pulling the arrow away leaves a silence gap"))
        #expect(text.contains("device display refresh rate"))
        #expect(text.contains("Canvas-backed 2D"))
        #expect(text.contains("visible window"))
        #expect(text.contains("upper marks stay on whole seconds"))
        #expect(text.contains("lower ticks stay on the frame grid"))
        #expect(text.contains("30 fps each visible second shows 30 lower ticks"))
        #expect(text.contains("60 fps it shows 60"))
        #expect(text.contains("subtitle editor follows the focused subtitle"))
        #expect(text.contains("press Play"))
        #expect(text.contains("resumes following the new playhead position"))
        #expect(text.contains("draw only the current viewport"))
        #expect(text.contains("reducing preview video seeks"))
        #expect(text.contains("exact video seek when you release"))
        #expect(text.contains("All timeline movement is frame-based"))
        #expect(text.contains("Touch filtering"))
        #expect(text.contains("one-frame reverse jitter"))
        #expect(text.contains("playhead snaps to that subtitle start frame"))
        #expect(text.contains("same playhead-follow rule"))
        #expect(text.contains("fresh install"))
        #expect(text.contains("default editor, player, and ruler split"))
        #expect(text.contains("special touch area stays inside a solid gray box directly underneath"))
        #expect(text.contains("zoom tools sit at the top"))
        #expect(text.contains("one-finger press-to-arm playhead move"))
        #expect(text.contains("pinch zoom stays paused"))
        #expect(text.contains("suppresses accidental two-finger Undo"))
        #expect(text.contains("deliberate close gesture"))
        #expect(text.contains("speaker badges are hidden"))
        #expect(text.contains("display-only 720p video preview hint"))
        #expect(text.contains("Long-press the selected subtitle segment"))
        #expect(text.contains("fluorescent red"))
        #expect(text.contains("fluorescent-red selection range"))
        #expect(text.contains("Merge, Overwrite, and Delete"))
        #expect(text.contains("fluorescent green at 50% dimming"))
        #expect(text.contains("without opening a merge popup"))
        #expect(text.contains("Merge, Overwrite, or Delete proposal"))
        #expect(text.contains("grow that proposal across more covered subtitles"))
    }

    @Test func splitHelpMentionsPlayheadSliceAndPopupTextSlice() async throws {
        let text = topicText("split")

        #expect(text.contains("Tap Add on a silence row"))
        #expect(!text.contains("Tap Split on a silence row"))
        #expect(text.contains("Move the playhead to the exact frame"))
        #expect(text.contains("Drag anywhere on the raised fluorescent green rectangular playhead handle downward"))
        #expect(text.contains("keeping the handle clear of diamond controls"))
        #expect(text.contains("The segment is cut first"))
        #expect(text.contains("simple character cursor"))
        #expect(text.contains("opens inside the touch widget"))
        #expect(text.contains("one character at a time"))
        #expect(text.contains("inline fluorescent pink arrows"))
        #expect(text.contains("Tap outside the silence arrows to cancel"))
        #expect(text.contains("gestures are paused while a touch-widget edit popup or silence inline choice is open"))
        #expect(text.contains("Subtitle body drag is disabled"))
    }

    @Test func mergeHelpMentionsProposalActions() async throws {
        let text = topicText("merge")

        #expect(text.contains("Merge"))
        #expect(text.contains("keeps the subtitle you dragged"))
        #expect(text.contains("arrow merge policy"))
        #expect(text.contains("Diamonds only move an already attached boundary"))
        #expect(text.contains("previous text before the current text"))
        #expect(text.contains("explicit popup actions"))
        #expect(text.contains("Long-press the selected subtitle segment"))
        #expect(text.contains("Merge, Overwrite, and Delete"))
        #expect(text.contains("over write"))
        #expect(text.contains("merger"))
        #expect(text.contains("tapping outside the popup cancels it"))
        #expect(text.contains("fluorescent green"))
        #expect(text.contains("not silent automatic changes"))
        #expect(text.contains("blank manual Add Row subtitle"))
        #expect(text.contains("Merge only"))
    }

    @Test func exportHelpMentionsSRTSaveAndSubtitleVideoOutput() async throws {
        let text = topicText("export")

        #expect(text.contains("save summary"))
        #expect(text.contains("changed subtitle counts"))
        #expect(text.contains("Current file"))
        #expect(text.contains("Save As file"))
        #expect(text.contains("Save As"))
        #expect(text.contains("interview_00.srt"))
        #expect(text.contains("Tap outside the save summary"))
        #expect(text.contains("switch to Export"))
        #expect(text.contains("red overlap rows"))
        #expect(text.contains("short ad after choosing Save or Save As"))
        #expect(text.contains("subtitle-only MP4 or MOV"))
        #expect(text.contains("short save ads"))
        #expect(text.contains("Match Loaded Video"))
        #expect(text.contains("HD 1280"))
        #expect(text.contains("FHD 1920"))
        #expect(text.contains("Premium UHD 3840"))
        #expect(text.contains("Video Export Format"))
        #expect(text.contains("interview_자막.mov"))
        #expect(text.contains("interview_자막.mp4"))
        #expect(text.contains("Export Video with Subtitles"))
        #expect(text.contains("interview_자막입힘.mp4"))
        #expect(text.contains("should not advertise a finished output file"))
    }

    @Test func styleHelpMentionsDesktopGroupsAndTouchControls() async throws {
        let text = topicText("style")

        #expect(text.contains("desktop export dialog"))
        #expect(text.contains("Text for font family, one-step size"))
        #expect(text.contains("Effect for border width"))
        #expect(text.contains("Background for subtitle box color"))
        #expect(text.contains("live rounded corners"))
        #expect(text.contains("fixed size across Text, Effect, and Background"))
        #expect(text.contains("Tap outside the caption popup"))
        #expect(text.contains("Background Width on Fit 0"))
        #expect(text.contains("Manual Width 50%"))
        #expect(text.contains("50% through 100%"))
        #expect(text.contains("Apple SD Gothic Neo, 42px"))
        #expect(text.contains("touch-friendly buttons and swatches"))
        #expect(text.contains("Settings changes trackpad direction"))
        #expect(text.contains("does not change subtitle export style values"))
    }

    @Test func freeAndProHelpDefinesAdBoundariesAndRemoveAds() async throws {
        let text = topicText("free-and-pro")

        #expect(text.contains("core SRT editing"))
        #expect(text.contains("large adaptive top banner"))
        #expect(text.contains("ads should not interrupt playback"))
        #expect(text.contains("Premium"))
        #expect(text.contains("short SRT save ads"))
        #expect(text.contains("save summary"))
        #expect(text.contains("after the user chooses Save or Save As"))
        #expect(text.contains("hide banner ads"))
        #expect(text.contains("subtitle video widths above FHD"))
        #expect(text.contains("Video with Subtitles export"))
        #expect(text.contains("Each new download starts in the free plan"))
        #expect(text.contains("Restore Purchases"))
        #expect(text.contains("currently installed build"))
        #expect(text.contains("App Store or StoreKit billing can replace the local unlock later"))
        #expect(text.contains("Home Top Banner ad unit"))
        #expect(text.contains("unlock popup"))
        #expect(text.contains("restored Premium purchase"))
        #expect(text.contains("HD or FHD"))
        #expect(text.contains("UHD-width subtitle video export"))
        #expect(text.contains("Video with Subtitles export"))
    }

    @Test func privacyHelpMentionsLiveSpeechPermissionBoundary() async throws {
        let text = topicText("privacy")

        #expect(text.contains("Speech Recognition"))
        #expect(text.contains("auto-caption"))
        #expect(text.contains("speech-to-text"))
        #expect(text.contains("Live VAD capture"))
        #expect(text.contains("Opening an existing video file should not ask for Microphone permission"))
        #expect(text.contains("Voice placeholder creation does not request"))
        #expect(text.contains("only after you choose live voice input"))
        #expect(text.contains("selected placeholder segment or start Live VAD capture"))
    }

    @Test func knownLimitsHelpMentionsStagedAISSProjectSupport() async throws {
        let text = topicText("known-limits")

        #expect(text.contains("Desktop .aissproj support is staged"))
        #expect(text.contains("load and save the editable final.srt track"))
        #expect(text.contains("preserving STT1/STT2 reference tracks"))
        #expect(text.contains("full project JSON save compatibility"))
        #expect(text.contains("Video with Subtitles export now exists"))
        #expect(text.contains("temporary placeholder segment first"))
        #expect(text.contains("fills that selected segment with live speech-to-text"))
        #expect(text.contains("Live VAD capture"))
        #expect(text.contains("WebRTC VAD (BSD)"))
        #expect(text.contains("on-device Apple Speech"))
    }

    @Test func helpVersionLabelTracksAppVersion() async throws {
        #expect(HelpContent.versionLabel == AppVersion.releaseTag)
        #expect(HelpContent.versionLabel == "v\(AppVersion.current)")
    }

    @Test func openSourceHelpMentionsWebRTCVADAndLibfvad() async throws {
        let text = topicText("open-source")

        #expect(text.contains("WebRTC VAD"))
        #expect(text.contains("libfvad"))
        #expect(text.contains("BSD-3-Clause"))
    }

    private func topicText(_ id: String) -> String {
        guard let topic = HelpContent.topics.first(where: { $0.id == id }) else {
            return ""
        }
        let sectionText = topic.sections.flatMap(\.items).joined(separator: " ")
        return "\(topic.summary) \(sectionText)"
    }
}
