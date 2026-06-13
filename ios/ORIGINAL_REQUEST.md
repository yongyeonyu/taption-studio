# Original User Request

## Request — 2026-06-12T19:31:53Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: main ahead 3 release candidate review before 01.00.01
요청: ACK first to root. Support review only, no patch, no commit, no push, no TestFlight. Review the local ahead commits and current clean tree for release-blocking risks before version 01.00.01: AV1 direct playback/HEVC export separation, single-gap overwrite popup suppression, keyboard/floating editor behavior, singleEdgeMove/body move timeline regressions, and release version surfaces. Return DEX_REVIEW_READY with concrete blockers only, safe small fixes if any, and must-run verification. Do not broaden.

## Request — 2026-06-13T03:47:07Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: Taption AV1 playback and subtitle segment move-mode owner review
요청: ACK first to root. Support review only: no patch, no commit, no push, no TestFlight. Review likely owner files for two risks: (1) AV1 MP4 audio-only/no-video playback while export remains HEVC/H.265, especially VideoPlaybackUXController, LightweightVideoPlayerView, VideoCompatibilityPlaybackPipeline, ContentViewModel+MediaOpen; (2) subtitle segment long-press move mode contract: long press arrow/body enters fixed-duration whole-segment move, both arrows yellow, one attached side detaches on move, both attached sides blocks entry, red dotted preview must translate fixed width not resize. Return DEX_REVIEW_READY with concrete owner files, root cause hypotheses, safe patch points, and must-run focused tests. Do not broaden.

## Request — 2026-06-13T04:13:42Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: Taption attached subtitle move-mode and AV1 Q-only preview
요청: ACK first to root. Support review only: no patch, no commit, no push. Re-check two regressions after Dex commit 97a5b012: (1) user wants subtitle segments that are attached to other subtitle segments to enter whole-segment move mode; but if both adjacent sides are silence/gap, that is not the desired move-mode scenario. Identify exact gating rule and test cases. (2) AV1 video preview currently shows only 'Q' while audio plays; direct original AV1 playback must stay, export remains HEVC/H.265. Review renderer path SystemVideoPlayerView vs previous LightweightVideoPlayerView and likely cause of Q placeholder. Return DEX_REVIEW_READY with owner files, root cause, safe patch points, focused tests. Do not broaden.
