# Taption 01.05.85 (617)

- Release app version: `01.05.85`
- Document version: `01.05.85-ios`
- App build number: `617`

## File-transfer-independent beta proof

- Preserves the 616 cold first-input materialization reanchor.
- Adds an opt-in beta-only `TAPTION_BETA_DEVICE_TEST_STDOUT_JSONL=1` route that
  mirrors each completed proof record to the attached process console.
- Keeps normal app launches and beta runs without the explicit flag unchanged.
- Allows physical-device performance proof to be collected when a local-network
  CoreDevice app-container file transfer session is unavailable.
