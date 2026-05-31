# Android Runtime Proof

This note captures the current strong proof path for the Taption Android starter.

## Fixture Pack

Canonical Android proof fixtures:

- `android/app/src/androidTest/assets/no_audio_fallback_8s.mp4`
- `android/app/src/androidTest/assets/no_audio_fallback_8s.srt`

These are copied from the iPad repo fixture pack so Android and iPad can compare the same subtitle timing contract.

## Strongest Acceptance

Use these commands from `android/`:

```bash
./gradlew testDebugUnitTest assembleDebug connectedDebugAndroidTest
```

Current strong proof is:

- unit tests pass
- debug APK assembles
- connected instrumentation test `BurnedSubtitleVideoExporterInstrumentedTest` passes
- the exporter creates `*_자막입힘.mp4`
- exported duration stays aligned with the fixture duration

## Manual Runtime Flow

Recommended emulator:

- `TaptionGoogle35Tablet`

Manual smoke path:

1. Launch the app.
2. Open `no_audio_fallback_8s.mp4` with SAF.
3. Open `no_audio_fallback_8s.srt` with SAF.
4. Confirm filename chips, `Rows 2`, `Overlaps 0`, player surface, timeline blocks, and playhead rail.
5. Tap `Premium Export`.
6. In DEBUG builds, use `Live / Free / Premium` override to verify free-vs-premium gating.
7. In `Premium`, run burned export and confirm the output path under `Android/data/com.soseolgayumossi.taption/files/Movies/TaptionExports/`.

## Billing Proof Surface

The Android Premium shell currently proves:

- one Google Play Billing client lifecycle in the starter
- product query for `com.soseolgayumossi.easycaption.removeads`
- Premium gate UI for burned-in export
- purchase launch seam
- restore-by-query seam
- DEBUG-only local override for `Live / Free / Premium`

What is not yet strong proof:

- a real Play Console purchase on this machine
- a successful restore from a real Google Play account
- server-side receipt verification

## Emulator Reality

Important difference discovered during proof:

- `google_apis` system images open normal `DocumentsUI` and are suitable for SAF file-open proof.
- `aosp_atd` images can open `com.android.fakesystemapp` blank picker surfaces for `ACTION_OPEN_DOCUMENT`, so they are not strong evidence for the file-open flow.

## Weak vs Strong Evidence

Strong:

- connected instrumentation export pass
- manual `DocumentsUI` open on `google_apis` emulator
- visible player/timeline/subtitle proof

Weak:

- headless ADB taps to prove playback actually started
- SAF picker proof on `aosp_atd`
- claiming billing success without a configured Play Console product
