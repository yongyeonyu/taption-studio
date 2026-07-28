#!/usr/bin/env python3
"""Write Taption's self-contained public Help, Support and Privacy page."""

from __future__ import annotations

import argparse
from pathlib import Path


DEFAULT_OUTPUT_PATH = Path(
    "ios/Reports/ValidationEvidence/taption_help_support_page_candidate.html"
)

PAGE_SOURCE = """\
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Taption Help and Support</title>
  <meta name="description" content="Taption Help, Support, Privacy, and Open Source Notices.">
  <style>
    :root { color-scheme: light dark; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
    body { margin: 0 auto; max-width: 760px; padding: 32px 20px 64px; line-height: 1.55; }
    h1 { margin-bottom: 8px; }
    h2 { margin-top: 32px; }
    .summary { font-size: 1.08rem; }
  </style>
</head>
<body>
  <main>
    <h1>Taption Help and Support</h1>
    <p class="summary">Taption is a paid upfront subtitle editor for iPad and iPhone. It opens and edits SRT captions with a touch-first, frame-based video timeline.</p>

    <h2>Auto Caption</h2>
    <p>Auto Caption creates on-device subtitle drafts. User media, subtitle text, waveform data, Auto Caption drafts, and local diagnostics are not uploaded by the current app build. Downloaded model resources stay in the app container and can be removed from the Auto Caption menu.</p>

    <h2>Editing Help</h2>
    <p>Open a video, an SRT file, or a matching video and SRT pair. Taption keeps the subtitle editor, video preview, waveform, ruler, fixed-center playhead, clip lane, and subtitle lane synchronized to the same project frame.</p>
    <p>Pan or pinch the timeline from its navigation surfaces. Drag subtitle arrows to trim start and end frames, use connected-boundary handles where available, and use snapping to align edits with nearby subtitle, clip, cut, or playhead boundaries.</p>

    <h2>Support</h2>
    <p>For support, contact support@taption.app. Include the Taption version and build, device model, iOS or iPadOS version, orientation, and a short description of the video and subtitle workflow.</p>

    <h2 id="privacy">Privacy</h2>
    <p>Taption does not create user accounts or a developer-operated cloud identity. User-selected subtitle and video files remain on the device unless the user explicitly exports or shares them through iOS.</p>
    <p>The first public release is a paid upfront app with no in-app purchases, advertising surfaces, or ad tracking. It is prepared for the App Store privacy label Data Not Collected.</p>
    <p>Photo Library, Speech Recognition, and Microphone permissions are requested only when the related feature is used. Local debug logs may be stored on the device for troubleshooting and are not transmitted by default.</p>

    <h2>Open Source Notices</h2>
    <p>Taption bundles permissively licensed open-source components and the complete matching license files in the app.</p>
    <p>Video and audio codec components include dav1d under BSD 2-Clause terms, plus libwebm, libvpx, and Opus under BSD 3-Clause terms.</p>
    <p>Voice activity detection uses libfvad under BSD 3-Clause terms, including its WebRTC-derived attribution and patent notice.</p>
    <p>Noise reduction uses WebRTC audio processing. The bundled notices also cover Abseil, RNNoise, and applicable patent notices.</p>
    <p>WhisperKit from Argmax OSS 1.0.0 runs speech recognition under the MIT License. Its notices cover Apache 2.0 swift-transformers-derived code. Downloaded OpenAI Whisper model code and weights are MIT-licensed.</p>
    <p>Speaker diarization uses Taption first-party code and does not bundle an external diarization model.</p>
  </main>
</body>
</html>
"""


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT_PATH), help="HTML output path")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    output_path = Path(args.output)
    if not output_path.is_absolute():
        output_path = Path(args.repo_root) / output_path
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(PAGE_SOURCE, encoding="utf-8")
    print(output_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
