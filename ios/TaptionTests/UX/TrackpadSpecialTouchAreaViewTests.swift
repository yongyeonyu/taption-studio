import Testing
@testable import Taption

struct TrackpadSpecialTouchAreaViewTests {
    @Test func playbackActionsRequireLoadedVideo() {
        #expect(TrackpadScriptAction.playback.requiresLoadedVideo)
        #expect(TrackpadScriptAction.repeatPlayback.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.previous.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.next.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.backspace.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.space.requiresLoadedVideo)

        #expect(!TrackpadScriptAction.playback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: false,
            preservesKeyboardOnPress: false
        ))
        #expect(TrackpadScriptAction.playback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: true,
            preservesKeyboardOnPress: false
        ))
        #expect(!TrackpadScriptAction.repeatPlayback.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: false,
            preservesKeyboardOnPress: false
        ))
    }

    @Test func keyboardNavigationCanStillPreserveEditingFocus() {
        #expect(TrackpadScriptAction.previous.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(TrackpadScriptAction.cursorLeft.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(TrackpadScriptAction.backspace.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(!TrackpadScriptAction.restart.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: true,
            preservesKeyboardOnPress: false
        ))
    }
}
