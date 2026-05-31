# Taption Android

Native Android starter for Taption.

Current scope:
- Open a video file with SAF.
- Open an SRT file with SAF.
- Play video with Media3 ExoPlayer.
- Show subtitle list, timeline overview, and playhead.
- Export a burned-in subtitle MP4 from the loaded video and subtitle rows.
- Gate burned-in export behind a Premium shell that uses Google Play Billing and a DEBUG-only local override.
- Reuse the iPad app's subtitle behavior spec in pure Kotlin:
  - SRT parsing and imported text normalization
  - frame quantization
  - 1~3-frame short-gap absorption
  - overlap detection

Notes:
- The canonical Premium product id is `com.soseolgayumossi.easycaption.removeads`, matching the current iPad app.
- The Android starter uses Google Play Billing Library `9.0.0` and a DEBUG-only `Live / Free / Premium` override so free-vs-premium UI can be tested without real purchases.
- The strongest export proof is the connected instrumentation test `BurnedSubtitleVideoExporterInstrumentedTest`, which uses the fixture pack under `app/src/androidTest/assets/`.
- Runtime proof steps, fixture pack details, and the `google_apis` vs `aosp_atd` picker difference are documented in [docs/ANDROID_RUNTIME_PROOF.md](./docs/ANDROID_RUNTIME_PROOF.md).
