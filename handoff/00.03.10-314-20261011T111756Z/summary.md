# 00.03.10 (314) · DEV011P396 iPad handoff

- Cycle completed with explicit open gates, 2026-10-11 KST.
- Candidate: `157c3beb529650cdec3c2f69bf585b4903a54b97`, main/upstream matched and clean before canonical build. Later documentation commits are not installed source.
- Source/build/sign, install/launch and full Help SHA/version readback: PASS. iPad14,6 / iPadOS27.0.1, com.taption.studio. Transport was localNetwork.
- New version checkpoint exact1/1 and physical UI session exact1/1 PASS, missing/failed/skipped0. Prior source tests reused only after hash checks; final38 source hashes match.
- Physical iPad with actual decoder and separate user-video fixture:24 admitted input/navigation/split checks PASS. Most hardware events came from XCTest. Physical Esc was separately confirmed by the user, app began/ended logs and popup disappearance.
- Original documents, caption/frame/clip data and57/78queues preserved. After normal reopen,428/430 old project files and91/91queue files remain byte-identical; only2 derived waveform cache files changed.60 files belong to two new controlled test projects.
- Returned normal app to ‘포르쉐 바이브 최종’,489source captions/505display rows, F41015/107669(11:24). Same screen observed after UI runner exit.
- Follow-up KEY011E397: physical F2/HID59, editing-mode Shift+Right merge popup Esc cancellation twice, stable target/frame and restored edit focus confirmed in logs; same-caption input after Esc confirmed by the user. Physical popup Enter confirmation preserved editing through key-up, and a later separate Enter exited editing. These are observations on a separate real-video fixture without new app code.
- Open: physical Shift+Left flow, actual text input immediately after popup Enter, remaining peripheral combinations/IME, keyboard rotation, physical I entry, split-popup edge touch/inside routing distinction, full-video cut/VAD and STT quality. A right-edge tap that reached the video gesture is excluded from split cursor PASS. TestFlight was not performed.
- Canonical detailed evidence: `../../ios/Reports/DEV011P396/result.md`. Small verdict copies are in this cycle. Raw logs, xcresults, screenshot sequence and container backups remain in the request Reports directory.
