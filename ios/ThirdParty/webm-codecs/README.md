# Permissive WebM codec source and binary provenance

Taption's WebM compatibility path contains only independently pinned BSD
components. It contains no VLC, libVLC or FFmpeg code.

## Pinned sources

- libvpx `1.15.2`
  - archive SHA-256:
    `26fcd3db88045dee380e581862a6ef106f49b74b6396ee95c2993a260b4636aa`
  - device arm64 library SHA-256:
    `1a0a37594db0e63e8c58047a3274f0b265f165046b14e8f686d731839bb82f6c`
  - simulator arm64 library SHA-256:
    `16d483d8d98efbdf4522d264872c70bd8a35fcff47ff045a6c281b89e1b068e7`
- libwebm `1.0.0.32`
  - tag commit: `b148cb3a1fced8ef285169dbe1b1b01a71b5dd64`
  - archive SHA-256:
    `7fd5e085bda9f8031cf2ad2a1e52d9b7b29cba9c0b96ad2ce794ce89e4249eb8`
- Opus `1.5.2`
  - archive SHA-256:
    `65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1`
  - device arm64 library SHA-256:
    `ed6d2ab301e3de8c14d2c5d51f21973120582bb05f223e247928367737918e5a`
  - simulator arm64 library SHA-256:
    `0fd189dde42cc75dd316bce955e04173c99f22c02a87ab7d034e8df6937282e6`

## Packaged artifact

- Device framework binary SHA-256:
  `39ab9a673f0d1dbebb3240c8254916bd08f97de6307bd9ad7845d7bc89032c74`
- Simulator framework binary SHA-256:
  `c74e571924c6cb6be3bd1ba02b3ac398099ba778c92cdec42a26eb223df397bb`

`Scripts/build_xcframework.sh` builds decoder-only VP8/VP9 libvpx, static Opus,
the libwebm parser and muxer sources, and the narrow Taption bridge for arm64
iOS and arm64 iOS Simulator. The checked patch only teaches upstream libvpx's configure
logic to recognize the arm64 iOS Simulator target.
The script fixes archive member timestamps with `ZERO_AR_DATE=1`; two
consecutive clean rebuilds must produce the packaged hashes above.

Complete BSD notices and WebM patent grants are retained under `Licenses/`.
The Taption bridge exposes container inspection, compressed AV1 packets,
VP8/VP9 decoded YUV, Opus decoded PCM, Opus encoding and AV1/Opus WebM muxing.
The existing pinned dav1d package decodes AV1 packets; AVFoundation/VideoToolbox
remains responsible for H.265/AAC output.
