# IPHNUX1107 iPhone popup matrix (p3b, iPhone 17 Pro simulator, portrait)

Run: `PhonePopupInventoryUITests` (EN and KO), 2 tests, 0 failures, `p3b.xcresult`.

Legend:
- **fits:** the popup root stays inside the window.
- **close ok:** a real tap on the close control removed the popup.
- **n/a:** the popup has no close-button identifier. These close by scrim, grabber or their own actions.

| Popup | Opener | EN | KO | Size (pt) |
|---|---|---|---|---|
| Auto Caption | auto → Auto Caption | fits, close ok | fits, close ok | 403×874 container |
| Voice segments tab | auto → Voice segments | fits, close ok | fits, close ok | 403×874 |
| Cut analysis tab | auto → Cut analysis | fits, close ok | fits, close ok | 403×874 |
| Speakers tab | auto → Speakers | fits, close ok | fits, close ok | 403×874 |
| Translation tab | auto → Translation | fits, close ok | fits, close ok | 403×874 |
| Subtitle Style | style → Subtitle style | fits, close ok | fits, close ok | 403×874 |
| Avatar Packs | style → Avatar packs | fits, close ok | fits, close ok | 403×663 |
| Chapters | subtitle → Chapters | fits, n/a | fits, n/a | 403×874 |
| Subtitle search | subtitle → Search | fits, n/a | fits, n/a | 391×145 / 391×93 |
| Marker memo | edit → Add marker | fits, close ok | fits, close ok | 402×874 |
| Open Files | project → Open files | fits, close ok | fits, close ok | 371×197 |
| Project Export | project → Export project | fits, n/a | fits, n/a | 403×485 |
| Media Manager | project → Media manager | fits, close ok | fits, close ok | 403×670 |
| Review Package | project → Review package | fits, close ok | fits, close ok | 403×504 / 403×491 |
| Settings | project → Settings | fits, close ok | fits, close ok | 403×874 |
| Help | project → Help | fits, close ok | fits, close ok | 379×640 |
| Video Export | top bar → Export | fits, n/a | fits, n/a | 403×641 |
| Video Info | top bar → title | fits, n/a | fits, n/a | 402×874 |

**Harness note:** XCUITest `isHittable` reads false for the close buttons of the full-screen popup containers even though they are on top. A coordinate tap at the button centre closes them, so the matrix uses the tap.

**Not covered here:**
- The touch-widget gesture popups (split, merge/overwrite, selection actions, playhead slice, clip merge) and the time editor. They are reached by gestures and forced seams, not by the dock.
- Speaker avatar menus, the frame jump, proofreading and marker preview.
- The prompt cards: speaker-save, import or damage repair, AV1.
- System alerts and sheets.
- Landscape: phase 4.
- Physical iPhone.
