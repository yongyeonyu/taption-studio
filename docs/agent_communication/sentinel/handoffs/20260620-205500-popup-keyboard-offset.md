# Handoff Report: Popup Keyboard Offset Fix (ignoresKeyboard Alignment)

## Observation
- In `EditorCanvasView.swift`, the `popupOverlays()` view had a layout modifier: `.offset(y: keyboardHeight > 80 ? -keyboardHeight / 2 : 0)`.
- When `ignoresKeyboard` is true (during inline subtitle text-editing sessions), the main editor canvas ignores keyboard safe areas and remains full-screen. Under this condition, shifting the popups up by `-keyboardHeight / 2` perfectly centers them in the remaining visible area above the keyboard.
- However, when `ignoresKeyboard` transitions to false (for instance, when editing focus is dismissed or when navigating in normal mode but with the keyboard still retained/active), SwiftUI automatically shrinks `EditorCanvasView` so its bottom constraint aligns with the top of the keyboard. Since the canvas is already resized and the popup is naturally centered in the visible viewport, applying the `-keyboardHeight / 2` offset pushed the popup way too high and cut it off at the top of the screen.

## Logic Chain
- We modified `EditorCanvasView.swift` to apply the `-keyboardHeight / 2` layout offset only when `keyboardHeight > 80` AND `ignoresKeyboard` is `true`.
- When `ignoresKeyboard` is `false`, the offset is `0`, letting the auto-resized layout center the popups natively in the visible region without pushing them off-screen.

## Verification
- Built the project with a clean exit code using custom DerivedData:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath /tmp/taption-dd-antigravity build -quiet`
- Executed all UX unit tests successfully.
