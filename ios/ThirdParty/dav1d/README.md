# dav1d 1.5.2 source and binary provenance

- Upstream: `https://code.videolan.org/videolan/dav1d`
- Release archive: `dav1d-1.5.2.tar.xz`
- Archive SHA-256:
  `cce88ebcffd3f790bde49caa75f97b9cc2dd54ca8f57e38c62707266ec71bc4e`
- Device arm64 static library SHA-256:
  `35969992297faa4b87667bdc55e52e8c06a48afb86d57482db911a57119a932a`
- Simulator arm64 static library SHA-256:
  `29c3d1515a2d35edb2aab4b646a9912262bef76200df115a717b94c0374bf9d7`
- Packaged device framework binary SHA-256:
  `734e117070e6ebe01cd5b4bc2c2deceb360d79a623ddc777a9536d6bedaebb96`
- Packaged simulator framework binary SHA-256:
  `14c5af3ab0c92ad143955878fd6b32571962cc52f1a55f0f7c6eae787b97d9a2`
- License: BSD 2-Clause. The complete notice is in
  `Licenses/BSD-2-Clause.txt`.
- Patent grant: AOM Patent License 1.0. The complete notice is in
  `Licenses/AOM-Patent-License-1.0.txt`.

The XCFramework was built for arm64 iOS 18 and arm64 iOS Simulator 18 from
the pinned archive with dav1d's tools and tests disabled and static-library PIC
enabled. `Scripts/build_xcframework.sh` rebuilds the artifact with Xcode's
current iPhoneOS and iPhoneSimulator SDKs.
The build host needs Meson 1.0 or newer and Ninja on `PATH`.
The script fixes archive member timestamps with `ZERO_AR_DATE=1`; two
consecutive clean rebuilds must produce the packaged hashes above.

The parent Taption pipeline uses dav1d only for compressed AV1 decode. Container
reading, audio, pixel conversion and H.265 output remain Apple-framework paths.
No VLC, libVLC or FFmpeg source or binary is included.
