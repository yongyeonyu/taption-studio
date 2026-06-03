import Foundation

struct HelpSection: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let items: [String]
}

struct HelpTopic: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let summary: String
    let sections: [HelpSection]
}

enum HelpContent {
    static var versionLabel: String { AppVersion.bundleReleaseTag }

    static let topics: [HelpTopic] = [
        topic(
            id: "quick-start",
            title: "Quick Start",
            summary: "Start with one SRT, one video, or a matching pair, then edit subtitles directly on the frame-based timeline.",
            howTo: [
                "Tap Open File and choose an SRT file, a video file, or both.",
                "Tap Open Video to choose and play a video directly from Photos.",
                "Use the subtitle editor, player, waveform, and subtitle segment track as one synced workspace.",
                "Use touch or Apple Pencil for timing edits first, and open the keyboard only when text needs correction.",
                "Tap Exit in the editor to close the current workspace; tap Exit again from Home to quit."
            ],
            examples: [
                "Open lesson.srt and lesson.mp4 from the same folder to load them together.",
                "Select a subtitle in the editor and the same row and segment are centered and highlighted."
            ],
            notes: [
                "The app uses English UI labels for global App Store release.",
                "Editing is frame-first: displayed times are calculated from frames."
            ]
        ),
        topic(
            id: "open-files",
            title: "Open Files",
            summary: "Open SRT and video files with the same-basename pairing behavior used by the desktop editor, or play a Photos video directly.",
            howTo: [
                "Tap Open File from Home or the editor bottom bar.",
                "Choose an SRT file to load subtitles, choose a supported video file to load the player, or choose a desktop .aissproj file to load its editable final.srt track.",
                "Tap Open Video to show the system Photos picker and play the selected video through the Photos video pipeline.",
                "After you choose one subtitle or video file, Taption automatically scans that file's folder and opens the same-name matching subtitle or video when iOS grants access to the sibling file, including uppercase extensions such as .MP4 or .SRT.",
                "After a desktop .aissproj opens successfully, use Recent Projects on Home to reopen it quickly."
            ],
            examples: [
                "Choosing interview.srt also opens interview.mp4 or interview.MP4 when both files are in the same folder.",
                "Choosing travel.mov also opens travel.srt when the matching subtitle exists.",
                "Choosing a video from Photos plays that selected video without copying it into app storage; use Open File when you need same-folder SRT pairing.",
                "Choosing Desktop Sample.aissproj loads Desktop Sample.assets/subtitles/final.srt as the editable track.",
                "Tap a Recent Projects row to reopen the latest desktop project without browsing from the root of Files again."
            ],
            notes: [
                "Only file types supported by the app are shown in the picker.",
                "Same-folder pairing runs automatically after you pick one file; there is no separate folder-selection step in the normal flow.",
                "If iOS no longer grants access to a recent project location, open the project again with Open File.",
                "The Photos picker gives the app access only to the video you choose, and Open Video does not copy that video into app storage.",
                "Files stay on device unless the user chooses a cloud location through iOS Files."
            ]
        ),
        topic(
            id: "edit-subtitles",
            title: "Edit Subtitles",
            summary: "Edit subtitle text, order, speaker, timing, silence rows, and overlap warnings without leaving the editor.",
            howTo: [
                "Tap a row number or time tag to select that subtitle without opening the keyboard.",
                "Selecting a subtitle keeps the editor text in its normal readable color and uses the outer selection box instead of recoloring the row text.",
                "Tap subtitle editor text once to select only; double-tap it to enter text edit mode, keep the player and segment layout stable, show the keyboard, and keep the editing text centered.",
                "Double-tap a timeline subtitle segment to enter timeline text edit mode.",
                "If text editing is open, tap the trackpad area once to end that edit and dismiss the keyboard before the next trackpad gesture begins.",
                "If subtitle editor text editing is open, tap the video player once to end that edit and dismiss the keyboard before the next player action begins.",
                "While the keyboard is visible, a floating white cross navigation overlay appears outside the keyboard. Long-press its center circle for 0.5 seconds until the center icon turns fluorescent blue, then drag it anywhere outside the keyboard area.",
                "In subtitle editor text editing, Up and Down move to the previous or next editable subtitle row without closing the keyboard. Left and Right move the text cursor one character at a time.",
                "In timeline subtitle text editing, Left and Right move the text cursor and Up or Down stay visible but disabled in gray.",
                "Use Shift+Enter while editing subtitle text to keep one subtitle on two visible lines.",
                "Tap anywhere in the editor with two fingers to Undo, or with three fingers to Redo, to recover timing, text, add-row, delete-row, split, merge, speaker, and segment edits.",
                "The current editing session keeps subtitle edit snapshots so repeated Undo can return to the first loaded state.",
                "Active bottom-bar menu text turns fluorescent pink so the selected menu is visible while editing.",
                "Tap Settings from the footer menu to invert trackpad direction, switch White Mode, or change subtitle editor and timeline text size together, then tap outside the popup when you want to dismiss it.",
                "Tap Voice from the footer menu to open the Voice panel, which now shows the next available action instead of failing silently.",
                "If the panel says Load Video, open a video first. If it says Move the playhead into a gap, move into a silence gap before marking a temporary start boundary.",
                "Create a placeholder subtitle segment first, then select Voice input pending and tap Voice again to open the live speech-to-text panel for that same segment.",
                "Use Voice -> Script to switch the special touch area into Script controls: Left, Right, Restart, and Record.",
                "In Script mode, tap Stop when the line is done, review the transcript, then tap OK to apply that segment.",
                "Tap Live VAD from the Voice panel to start live microphone capture, speak naturally, then stop to build subtitle rows automatically.",
                "While Voice Capture is open, tap outside that panel to cancel it and clear the current live session.",
                "Use subtitle editor speaker chips to cycle Speaker 1, Speaker 2, and Speaker 3.",
                "Tap Del on a silence row to remove that silence span and pull the later subtitle timing earlier by the same duration.",
                "The subtitle editor keeps a wide draggable fluorescent-blue scrollbar and pushes time tags to the minimum safe left inset for faster scanning.",
                "Subtitle time tags keep a monospaced desktop-like style; they show `MM:SS.CC` by default and switch to `MM:SS` automatically when large text mode needs more room.",
                "Unsaved subtitle trims and other actual length changes turn time tags fluorescent pink, and unsaved text edits turn subtitle text fluorescent yellow until Save completes.",
                "Rows that cause subtitle timing overlap are shown as invalid timing rows so they can be fixed before export."
            ],
            examples: [
                "Tap Sub on a silence row to turn a gap into a new subtitle.",
                "Tap Del on a silence row you do not need, then let the later subtitles slide earlier to close that gap.",
                "Create a temporary Voice input pending segment in a silence gap, then fill it with the Voice Input panel after you speak and stop listening.",
                "Use Live VAD to capture a short spoken phrase and insert one or more subtitle rows after the detector and speech pass finish.",
                "In Script mode, record one subtitle, move Right, and continue; when one subtitle gets longer, following subtitles shift later automatically to keep continuity.",
                "Correct a typo in the subtitle editor while the waveform and segment track remain available for timing checks."
            ],
            notes: [
                "Silence rows are editing helpers and are not exported as subtitle cues.",
                "The keyboard layout is different for subtitle-editor text editing and timeline segment text editing.",
                "Voice requests Speech Recognition and Microphone permission only when you start live voice input for a selected placeholder segment or start Live VAD capture.",
                "The Voice panel keeps Voice Input, Voice Segment, and Live VAD visible together so the next step is always visible.",
                "Script mode keeps per-segment temporary recording metadata so Restart can archive the previous take before replacing it."
            ]
        ),
        topic(
            id: "video-player",
            title: "Video Player",
            summary: "Preview video with a lightweight player that stays synced to the active subtitle and timeline frame.",
            howTo: [
                "Use the footer transport buttons to step back, play or pause, step forward, and jump between subtitle-friendly positions.",
                "Tap the center of the player to toggle Play or Pause directly, and watch the temporary center overlay icon confirm the action.",
                "Read the two-line time and frame badge at the bottom-left corner of the player to compare current position against total duration.",
                "Tap the time and frame badge to open the built-in number pad, replace the selected current frame or use the left and right frame buttons, preview that frame in the player behind the popup, then confirm with OK.",
                "Tap the dimmed background to restore the original frame before the popup opened.",
                "Tap the filename and video info area at the bottom-right corner of the player to open Video Info.",
                "When the player narrows, the filename stays visible in a shortened form and the metadata line trims away first.",
                "Tap or drag the timeline while playing to pause and move the playhead intentionally."
            ],
            examples: [
                "When playback reaches a subtitle, the video overlay, subtitle editor row, and segment track selection match.",
                "Open Video Info to compare file name, file size, recorded date, camera tags, location tags, resolution, FPS, duration, total frames, current frame and time, codec, bit rate, audio, pixel format, chroma, color primaries, transfer, YCbCr, and HDR details.",
                "If playback feels heavy on an older iPad, playback performance diagnostics are logged for CPU and memory review."
            ],
            notes: [
                "The player is AVPlayerLayer-based to stay light on low-end iPad hardware.",
                "Go to Frame uses the popup number pad instead of the system keyboard.",
                "Video Info has no close button; tap the dimmed background to close it.",
                "Frame labels are the source of truth; time labels are display values calculated from frames."
            ]
        ),
        topic(
            id: "timeline",
            title: "Timeline",
            summary: "Use the global canvas, ruler, waveform, playhead, arrows, diamonds, snap points, and subtitle segments as a frame-based editor.",
            howTo: [
                "Drag the waveform or ruler to scrub the playhead in frame units.",
                "Use the lower global canvas to see silence and subtitle lanes across the whole file, then tap or drag it to seek by frame while the subtitle editor follows the focused subtitle.",
                "The timeline canvas uses the longer of the video length or subtitle length. If the video runs longer, Taption adds a trailing silence row. If subtitles run longer, the extra tail stays editable while the waveform stops at the real media end.",
                "Subtitle rows with real timing overlap also glow fluorescent red on the global canvas, while covered clean rows stay in the normal subtitle color.",
                "After a global canvas seek, press Play and the subtitle segment viewport resumes following the new playhead position from that frame instead of staying parked on the old viewport.",
                "Use the dimmed dotted main trackpad area under the global canvas: drag with one finger to pan subtitle segments, and each time the focused subtitle changes the playhead snaps to that subtitle start frame. Double tap the trackpad to open text editing for the selected subtitle segment. Keep dragging at the file edge to walk subtitle focus all the way to the first or last visible subtitle with the same playhead-follow rule, then press and hold with one finger until the playhead turns fluorescent purple before dragging to move the playhead by frame. Pinch with two fingers for fine playhead-centered zoom.",
                "The solid gray special touch area under the zoom tools on the right side is not part of the pan or pinch surface. Tap anywhere inside that boxed area when you want a quick playback toggle without starting a trackpad gesture.",
                "If subtitle text is already being edited, the first tap on the trackpad only closes that edit and dismisses the keyboard; start the actual pan, pinch, or playhead move on the next touch.",
                "Drag the fluorescent-blue subtitle editor scrollbar sideways to resize the left and right split between subtitle editor and video player.",
                "Drag the horizontal gray handle at the bottom center of the video player to resize the subtitle editor and timeline split.",
                "Touch a timeline subtitle segment to select it immediately, and a settled tap still moves the playhead to that segment.",
                "Drag a detached arrow across a silence gap with magnetic snapping to move only the current subtitle until it magnet-snaps to the neighbor edge and pauses once without changing the neighbor duration.",
                "When two subtitle segments already touch, pushing an arrow moves the neighbor; pulling the arrow away leaves a silence gap.",
                "Diamonds stay hidden across silence gaps and appear only when two subtitle segments already touch.",
                "Drag a diamond only on an already attached boundary when two touching subtitle segments should move together.",
                "Keep dragging after that first stop to resize while attached. When you reach the far edge of the next subtitle, the drag pauses again and lifting opens the same Merge, Overwrite, or Delete proposal. If the dragged subtitle is a blank manual Add Row subtitle, that popup collapses to Merge only. Keep pushing farther to grow that proposal across more covered subtitles.",
                "When an arrow or attached diamond magnet-snaps, a fluorescent pink boundary glow appears on both sides of the snapped edge.",
                "Arrow and diamond drags turn fluorescent green while selected.",
                "Long-press the selected subtitle segment until its border turns fluorescent red, then drag left or right to add previous or next subtitles into the same fluorescent-red selection range.",
                "Release the long-press range selection to open a touch-widget popup with Merge, Overwrite, and Delete.",
                "Arrow and diamond drags preview at the device display refresh rate and commit the subtitle timing when you lift.",
                "Long subtitle tracks render only the visible window with a Canvas-backed 2D layer, and long waveform/ruler views draw only the current viewport so jumping between distant subtitles stays fast.",
                "Use plus and minus tools to zoom the subtitle segment track, the triangle tool to show ten seconds, and the square tool to fit."
            ],
            examples: [
                "Pan the dimmed dotted main trackpad area with one finger to move through subtitle segments while the playhead follows each newly focused subtitle start frame, then double tap the trackpad to edit the selected subtitle text.",
                "Drag the end arrow to close the silence gap first, then keep pushing to grow the Merge, Overwrite, or Delete proposal across covered subtitles. Blank manual Add Row subtitles keep the same resize and merge path, but their popup stays Merge only.",
                "Use a diamond on an attached boundary when two touching subtitles should slide together without opening a merge popup.",
                "Long-press a selected subtitle segment, drag across neighboring subtitles, then open the Merge, Overwrite, and Delete popup."
            ],
            notes: [
                "All timeline movement is frame-based, not floating-point time based.",
                "Timeline subtitle segment speaker badges are hidden in this build to keep segment text visually dominant.",
                "Arrow merge targeting restores the covered subtitle to its original timing and shows it in fluorescent green at 50% dimming before you choose an action.",
                "Waveform data is loaded in the background and drawn from a low-resolution cache; if no waveform is available, the fallback ruler remains editable.",
                "Expanded long-video scrubbing keeps the timeline responsive by updating the frame UI immediately, using a display-only 720p video preview hint, reducing preview video seeks, and committing an exact video seek when you release.",
                "Touch filtering suppresses one-frame reverse jitter during drags while still allowing deliberate frame-by-frame correction.",
                "The ruler separates second and frame cues: the upper marks stay on whole seconds, while the lower ticks stay on the frame grid. At 30 fps each visible second shows 30 lower ticks, and at 60 fps it shows 60.",
                "If the global canvas viewport is already pinned to the file edge, continued trackpad pan shifts subtitle focus toward that same edge and snaps the playhead to each newly focused subtitle start frame until the first or last subtitle is reached.",
                "A fresh install always opens with the default editor, player, and ruler split before you drag the bottom split handle or subtitle editor scrollbar.",
                "The dot texture stays on the main trackpad surface only; the right-side control column stays plain, the zoom tools sit at the top, and the special touch area stays inside a solid gray box directly underneath with the play button centered there while the whole box acts as the playback tap target.",
                "The bottom rectangular split handle and subtitle editor scrollbar react to layout resize; nearby ruler, playhead, and empty canvas drags keep their own gesture ownership.",
                "The iPad trackpad uses a one-finger press-to-arm playhead move so pan, pinch zoom, and touch-first Undo stay separate on the same surface.",
                "When the playhead turns fluorescent purple after the hold, drag keeps frame-based movement locked until you release, pinch zoom stays paused during that purple moving state, pinch intent still suppresses accidental two-finger Undo for that touch session, and fit by pinch still requires a deliberate close gesture so normal zooming does not snap back accidentally.",
                "Playhead split and silence add use the raised fluorescent green playhead handle instead of a subtitle-body slice gesture, keeping the handle clear of diamond controls."
            ]
        ),
        topic(
            id: "split",
            title: "Split",
            summary: "Split silence rows or cut a subtitle segment from the playhead.",
            howTo: [
                "Tap Add on a silence row to divide that gap into two silence rows.",
                "Move the playhead to the exact frame where the subtitle should be divided.",
                "Drag anywhere on the raised fluorescent green rectangular playhead handle downward into the subtitle segment to open Split Subtitle.",
                "The segment is cut first; then use the simple character cursor to slice the subtitle text into the first and second subtitles.",
                "The Split Subtitle popup opens inside the touch widget so the timeline stays visible while you choose the text slice point.",
                "Move the popup cursor one character at a time with the left and right controls; no original or preview panes are shown.",
                "Drag the rectangular playhead handle downward on a silence gap to show inline fluorescent pink arrows beside the playhead, then choose the previous or next silence side."
            ],
            examples: [
                "Park the playhead on a spoken pause, pull the rectangular handle down, then nudge the text cursor until the words match the new timing.",
                "Park the playhead inside silence, pull the handle down, then tap the inline arrow on the side that should become a new subtitle."
            ],
            notes: [
                "Subtitle body drag is disabled; use the playhead handle for split and the trackpad area for timeline navigation.",
                "The raised playhead handle stays above the subtitle track, keeping the handle clear of diamond controls so split and boundary edits remain separate.",
                "Trackpad pan, playhead drag, and pinch gestures are paused while a touch-widget edit popup or silence inline choice is open.",
                "Tap outside the silence arrows to cancel the inline choice.",
                "The split frame is clamped inside the original subtitle so both new subtitles keep a minimum duration."
            ]
        ),
        topic(
            id: "merge",
            title: "Merge",
            summary: "Use desktop-style arrow overlap proposals or selected-segment long-press targeting to merge subtitles or delete a covered subtitle.",
            howTo: [
                "Drag a segment arrow until it covers an adjacent subtitle.",
                "Diamonds only move an already attached boundary and do not open merge or overwrite proposals.",
                "Long-press the selected subtitle segment, drag left or right to extend a fluorescent-red selection range, then release to open the touch-widget popup.",
                "The long-press popup shows Merge, Overwrite, and Delete, and tapping outside the popup cancels it.",
                "Choose Merge to combine both subtitle texts and timing into one subtitle in timeline order.",
                "Merge keeps the subtitle you dragged, matching the desktop arrow merge policy.",
                "When the current subtitle covers the previous subtitle, Merge joins the previous text before the current text.",
                "Choose over write to keep the dragged subtitle text and remove the subtitle it covered.",
                "If the dragged or covered subtitle is a blank manual Add Row subtitle, the popup reduces to Merge only so the empty row can join timing without offering Overwrite or Delete."
            ],
            examples: [
                "Merge two short subtitles when they should read as one line.",
                "Use over write when a long corrected subtitle intentionally replaces a small mistaken one.",
                "Use arrow overlap when you want the two-button over write or merger proposal, or use long-press range selection when you want the three-action popup."
            ],
            notes: [
                "The editor prevents accidental overlap during normal drag edits.",
                "Arrow proposals restore the covered subtitle's original size and dim the target subtitle in fluorescent green before you choose an action.",
                "Merge, Overwrite, and Delete are explicit popup actions, not silent automatic changes."
            ]
        ),
        topic(
            id: "style",
            title: "Caption",
            summary: "Adjust subtitle overlay style from the bottom bar using the desktop export dialog's text, effect, and background groups.",
            howTo: [
                "Tap Caption in the editor bottom bar.",
                "Use Text for font family, one-step size, alignment, line spacing, vertical position, bold, and text color.",
                "Use Effect for border width, border color, shadow, shadow offset, and shadow color.",
                "Use Background for subtitle box color, opacity, live rounded corners, margin, and background width.",
                "The caption popup keeps one fixed size across Text, Effect, and Background so the panel does not jump while you switch tabs.",
                "Tap outside the caption popup when you want to dismiss it without applying changes.",
                "Tap Apply to update the video subtitle preview immediately."
            ],
            examples: [
                "Use a cyan text color with a black background when the video is bright.",
                "Keep Background Width on Fit 0 to wrap only the subtitle text, or switch to Manual Width 50% through 100% for a centered box with a fixed video-relative width.",
                "Reset to Default to return to the Apple SD Gothic Neo, 42px, center-aligned, white-bold subtitle style."
            ],
            notes: [
                "The mobile style panel keeps the desktop setting groups but uses touch-friendly buttons and swatches.",
                "Settings changes trackpad direction, app chrome readability, and editor text scale only; it does not change subtitle export style values.",
                "Default background is black at 50% opacity with 10px rounded corners and 10px margin.",
                "Caption Export can render a subtitle-only MP4 or MOV with the current draft style by using Match Loaded Video or the HD, FHD, and Premium UHD width presets, and it can also render a Premium video-with-subtitles export at the loaded video resolution."
            ]
        ),
        topic(
            id: "export",
            title: "Export",
            summary: "Save edited subtitles as SRT, render a subtitle-only MP4 or MOV, or export the loaded video with burned-in subtitles from Caption.",
            howTo: [
                "Tap Save to open a save summary with changed subtitle counts before the file write begins.",
                "Choose Save to update the current linked SRT file or editable project final.srt when one is already open.",
                "Choose Save As to open the iOS document sheet with an auto-numbered copy name such as interview_00.srt.",
                "Tap outside the save summary when you want to cancel it without starting Save or Save As.",
                "Open Caption and switch to Export when you want to render a subtitle-only MP4 or MOV with the current draft subtitle look.",
                "Use Export Video with Subtitles when you want the currently loaded video encoded again with the edited subtitles burned into the picture.",
                "Review red overlap rows before saving so exported subtitle timing stays valid.",
                "When no current subtitle file is linked, Save falls back to the iOS document sheet just like Save As.",
                "Subtitle-only video export can use Match Loaded Video, HD 1280, FHD 1920, or Premium UHD 3840 from Caption.",
                "Open Settings and choose Video Export Format when you want Subtitle Video export and Video with Subtitles export to save as MP4 or MOV."
            ],
            examples: [
                "Open a video and matching SRT, adjust timing, then choose Save to write the corrected subtitles back into the current file.",
                "Choose Save As to create interview_00.srt, then use Save again to keep updating the original linked subtitle file.",
                "Open Caption, choose Match Loaded Video or FHD 1920, then export a subtitle-only video named like interview_자막.mov or interview_자막.mp4.",
                "Open Caption and use Export Video with Subtitles to create interview_자막입힘.mp4 or interview_자막입힘.mov at the loaded video resolution.",
                "Subtitle-only video export and Video with Subtitles export use the same edited subtitle timeline and the same Video Export Format setting."
            ],
            notes: [
                "The save summary shows Changed subtitles, Text changes, Timing changes, Current file, and Save As file.",
                "Free users may see a short ad after choosing Save or Save As.",
                "Internal free builds show a placeholder save ad after the save choice and before the direct save or document sheet continues.",
                "When subtitle edits stay unsaved, Taption writes a temporary autosave backup SRT about 30 seconds after the last change, again when the app moves to the background, and offers to restore it the next time the app opens.",
                "Subtitle-only MP4 or MOV export is available from Caption, and Video with Subtitles export is a Premium action that uses the loaded video resolution.",
                "Video with Subtitles export uses Apple's AVFoundation and VideoToolbox system encoder path, keeps the loaded video resolution, frame rate, and orientation, and follows the source codec family plus bitrate and color metadata as closely as the selected hardware export preset allows.",
                "Because subtitles and avatars are burned into the picture, lossy sources still need a new encode pass, so this path aims to stay visually source-faithful instead of being mathematically lossless.",
                "The large adaptive top banner is for the free plan; Premium hides banner ads and skips short save ads plus export-gate ads when the purchase is active, but the save summary still appears.",
                "Failed or cancelled exports should not advertise a finished output file."
            ]
        ),
        topic(
            id: "free-and-pro",
            title: "Free and Premium",
            summary: "Understand which editing features are free, which tools are Premium, and where ads may appear.",
            howTo: [
                "Use core SRT editing, video preview, frame timeline editing, split, merge, speaker assignment, and SRT save in the free plan.",
                "A large adaptive top banner stays visible across Home and editor screens in the free plan.",
                "Save always opens the subtitle save summary first, and free SRT save can run a short ad only after the user chooses Save or Save As.",
                "Expect only the persistent top banner during editing; export gate ads should not interrupt playback, dragging, Pencil split, or text editing.",
                "Speaker Settings, Speech Recognition, subtitle video widths above FHD, and Video with Subtitles export open a Premium unlock popup in the free plan.",
                "Buy Premium to unlock those tools, hide banner ads, and skip short SRT save ads plus export-gate ads.",
                "Each new download starts in the free plan, and the local Premium unlock only stays active for the currently installed build.",
                "Use Restore Purchases to re-check the current installed build's Premium unlock state on this device.",
                "If the Google consent flow requires it, open Settings and use Ad Privacy to review the privacy options form."
            ],
            examples: [
                "A free user can edit subtitles normally, review the save summary, then may see a short ad before the save finishes.",
                "A free user can export subtitle-only video at HD or FHD, while Voice, Speaker Settings, UHD-width subtitle video export, and Video with Subtitles export show the Premium unlock popup.",
                "A restored Premium purchase keeps the save summary but suppresses the short save ad without changing subtitle content.",
                "A Premium user can open Speaker Settings, run Speech Recognition, export subtitle-only MP4 or MOV at Match Loaded Video, HD, FHD, or UHD, and export Video with Subtitles without the unlock popup."
            ],
            notes: [
                "Premium currently unlocks locally on this device after purchase confirmation in the Premium popup, but only for the currently installed build.",
                "The entitlement backend is intentionally separated so App Store or StoreKit billing can replace the local unlock later.",
                "The top banner now uses the real Google Mobile Ads SDK with Taption's Home Top Banner ad unit.",
                "Video with Subtitles export uses the same Video Export Format setting as subtitle-only export but always renders at the loaded video resolution.",
                "Advanced future features may still split into separate tiers only after the editor workflow is stable."
            ]
        ),
        topic(
            id: "privacy",
            title: "Privacy",
            summary: "Know how files, ads, purchases, and diagnostics are handled.",
            howTo: [
                "Opened files are read from the location the user chooses in iOS Files.",
                "Automation logs record small state values such as event names, frame numbers, counts, and short filenames for QA.",
                "Ad and purchase data follow the active App Privacy disclosure for the current Google Mobile Ads and Premium unlock setup.",
                "Apple Speech asks for Speech Recognition only when the user starts auto-caption, speech-to-text, live voice input, or Live VAD capture."
            ],
            examples: [
                "The app logs that a video loaded, but should not copy a full private file path into automation logs.",
                "A purchase restore re-checks the current installed build's Premium unlock state instead of changing subtitle content.",
                "Opening an existing video file should not ask for Microphone permission unless the user records new live audio."
            ],
            notes: [
                "Current internal builds use Taption's AdMob app ID and Home Top Banner ad unit; account approval and app review may still limit live ad serving.",
                "Voice placeholder creation does not request Speech Recognition or Microphone permission.",
                "The app requests Speech Recognition and Microphone permission only after you choose live voice input for a selected placeholder segment or start Live VAD capture.",
                "Do not use this app as a backup system; keep original SRT and video files."
            ]
        ),
        topic(
            id: "known-limits",
            title: "Known Limits",
            summary: "Track current limitations so the Help screen stays honest while the editor is still under active development.",
            howTo: [
                "Use SRT import and export as the stable subtitle workflow.",
                "Use simulator snapshots or connected-device installs for QA until TestFlight is active.",
                "Use the desktop app as the reference when a mobile editing behavior is unclear."
            ],
            examples: [
                "Video with Subtitles export now exists, but it still needs more real-device runtime proof across more codecs and orientations.",
                "Voice now creates a temporary placeholder segment first, then fills that selected segment with live speech-to-text in a later step.",
                "Voice can also run Live VAD capture to detect spoken ranges automatically and insert subtitle rows after the recording stops.",
                "Subtitle-only export and Video with Subtitles export share the same style timeline and file-format setting, but they use different render pipelines."
            ],
            notes: [
                "The mobile app intentionally changes some desktop mouse behaviors for touch, Apple Pencil, keyboard, and small-screen ergonomics.",
                "Desktop .aissproj support is staged: the app can load and save the editable final.srt track while preserving STT1/STT2 reference tracks, but full project JSON save compatibility is still a later phase.",
                "Some App Store monetization features are documented before real store products are connected.",
                "Current Live VAD capture uses the built-in WebRTC VAD (BSD) detector path and sends the recorded audio to on-device Apple Speech only after you stop the session.",
                "No extra open-source notice is needed for the video player or burned subtitle export path because both use Apple system frameworks; the current third-party notice remains the BSD libfvad/WebRTC VAD detector path."
            ]
        ),
        topic(
            id: "open-source",
            title: "Open Source",
            summary: "Review the open source libraries and licenses used in Taption.",
            howTo: [
                "Taption includes third-party open-source components.",
                "WebRTC VAD (Voice Activity Detector) - Copyright (c) 2011, The WebRTC project authors. All rights reserved.",
                "libfvad - Copyright (c) Daniel Jones, WebRTC project authors."
            ],
            examples: [
                "The Live VAD feature uses the WebRTC VAD engine under the BSD-3-Clause license for on-device speech detection."
            ],
            notes: [
                "WebRTC VAD is licensed under the BSD-3-Clause License: Redistribution and use in source and binary forms, with or without modification, are permitted provided that the copyright notice and license conditions are met."
            ]
        )
    ]

    static var topicTitles: [String] {
        topics.map(\.title)
    }

    private static func topic(
        id: String,
        title: String,
        summary: String,
        howTo: [String],
        examples: [String],
        notes: [String]
    ) -> HelpTopic {
        HelpTopic(
            id: id,
            title: title,
            summary: summary,
            sections: [
                HelpSection(id: "\(id)-how-to", title: "How To Use", items: howTo),
                HelpSection(id: "\(id)-examples", title: "Examples", items: examples),
                HelpSection(id: "\(id)-notes", title: "Notes", items: notes)
            ]
        )
    }
}
