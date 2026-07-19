# Taption 01.03.59

Release app version: 01.03.59
Document version: 01.03.59-ios
App build number: 391

## External keyboard editing recovery

- F2 enters the selected timeline subtitle text input directly and acquires its caret without a follow-up segment tap.
- A stale SwiftUI focus flag in normal mode no longer reverses the first F2 press into an edit-exit request.
- Subtitle-split popup arrow keys take priority over global frame stepping.
- Split-popup left and right arrows move one text character and synchronize the split frame and playhead.
- Existing playback-follow and fit-to-view drag optimizations remain included.
