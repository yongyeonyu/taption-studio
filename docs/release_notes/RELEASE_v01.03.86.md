# Taption 01.03.86 (418)

- Release app version: `01.03.86`
- Document version: `01.03.86-ios`
- App build number: `418`
- Bundle identifier: `com.taption.app`

## Scope

- Expose all previously beta-gated paid tools (paid app, no free/paid tiering): video-with-subtitles (burned) export, Final Cut / FCPXML export, Luma export, voice tools, custom font import, speaker settings.
- New "프로젝트" menu consolidating 프로젝트 열기 + FCPXML + Luma into 프로젝트 가져오기 / 프로젝트 내보내기 / 취소, with an Export Project popup (LumaFusion + Final Cut, 영상 제외 checkbox + 맥북/아이패드 target). Final Cut export emits editable caption tracks.
- Clip trim direct-drag: drag a clip's trim arrow to trim without first tapping the clip to select it; auto-selects the clip once at drag start.
- Fix: Export Project popup exports (LumaFusion / Final Cut "출력") now defer the export flow to the next runloop so the picker presents after the popup dismisses.

## Verification

- Simulator BUILD SUCCEEDED. Unit: ProductFeatureAccessTests 5/5; FCP export suites 28/28; clip-trim logic suites 490/0.
- Device build/install/smoke test + owner clip-trim feel-test: Dex + owner.
