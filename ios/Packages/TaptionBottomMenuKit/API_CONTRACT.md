# TaptionBottomMenuKit API contract

`TaptionBottomMenuKit` is the UI-free source package for the stable Home-through-
Help action catalog and deterministic menu presentation decisions. It must not
import SwiftUI, UIKit or AppKit, and it does not own localized copy or feature
execution.

## Public API

- Stable iPad/iPhone item identities, order, accessibility IDs and item mapping,
  including the iPad Home footer's paired Save and subtitle-video Export actions.
- Selection priority, popup/action preparation and progress presentation.
- `BottomMenuStatusMessagePolicy` and `BottomMenuStatusSeverity` for admission,
  severity, dwell and progress coalescing.
- `PhoneStatusToastPolicy` for phone-specific status dwell on the shared toast
  lane.

The app adapter owns localized strings, SwiftUI rendering, state mutation,
diagnostics and actual menu actions.
