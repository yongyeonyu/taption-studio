# Premium Cross-Device Purchase / Restore Release Gate

Date: 2026-06-02
Scope: Same Apple account iPhone + iPad `Remove Ads` / Premium entitlement proof.

## Current Preflight Evidence
- Connected iPad: `소설가유모씨의 iPad`, `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, `available (paired)`, iPad Pro 12.9-inch 6th generation.
- Connected iPhone: `소설가유모씨의 iPhone`, `C44AF739-127D-572D-AD83-417C7E879045`, `available (paired)`, iPhone 14 Pro.
- Product ID: `com.soseolgayumossi.easycaption.removeads`.
- Code owner: `PremiumEntitlementBackend` defaults to StoreKit when `AISS_PREMIUM_BACKEND` is not set.
- StoreKit owner: `RemoveAdsStoreKitClient` wraps product load, purchase, `AppStore.sync()`, `Transaction.currentEntitlements`, and `Transaction.updates`.
- Automation evidence surface: `app_launched`, `remove_ads_entitlement_restore_started`, `remove_ads_transaction_updates_started`, `purchase_state_changed`, and `remove_ads_storekit_result`.
- Valid StoreKit result contexts for this gate: `manual_purchase`, `manual_restore`, `launch`, and `transaction_update`.
- Current in-app automation log path: `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl` inside the app data container.

## Required Proof Build
- Prefer an archived Release/TestFlight/App Store-sandbox build because DEBUG builds can activate local fallback after StoreKit failures.
- If a developer-installed build must be used for setup, the gate is not accepted unless the launch log contains `premium_backend_mode=storekit` and no StoreKit failure is followed by a DEBUG fallback purchase/restore message.
- The latest connected-iPad debug install proves build/install/launch health only. It does not prove cross-device StoreKit entitlement sharing.
- Do not change StoreKit product ID, entitlement logic, bundle ID, or local unlock behavior while running this gate. The proof must cover the current shipping path.

## Do Not Count As Proof
- Do not count simulator StoreKit Testing as same-account iPhone + iPad proof.
- Do not count DEBUG local unlock fallback as proof. DEBUG builds can activate local unlock after a StoreKit failure, so cross-device proof must use a StoreKit-backed path where the result is not created by `debugFallbackPurchaseResultIfNeeded`.
- Do not count only one device, only unit tests, or only product metadata as proof.
- Do not count a purchase state label without matching automation logs and app behavior.

## User Approval Required Before Execution
- Confirm whether the run uses Sandbox Apple ID, TestFlight/App Store sandbox purchase, or real App Store purchase.
- Confirm both devices are signed into the same Apple account or same sandbox tester for the intended environment.
- Approve deleting/reinstalling the app on both devices because the first step requires a fresh free state.
- Approve any real or sandbox purchase prompt interaction.
- Confirm whether logs/screenshots may include device names, product ID, and purchase state.

## Safe Preflight Before Approval
- Run the local preflight below to verify release-gate tooling without touching installs, accounts, purchases, restores, or app data:
```bash
Scripts/preflight_premium_cross_device_gate.sh
```
- A preflight pass only proves the local helper/verifier/runbook path is ready and connected-device visibility was attempted. It does not prove purchase success, restore success, same-account entitlement sharing, or Final release readiness.
- Do not use preflight output as release-gate evidence. Real proof starts only after the user approves the account environment, app delete/reinstall, purchase/restore prompt interaction, and evidence privacy scope above.

## Evidence Capture
- Capture one automation log bundle per device before switching devices. The app writes JSONL under its app data container temp path at `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl`; project-root copies should be stored under `Reports/Automation/` with device and timestamp in the filename.
- Use the helper below after each proof step:
```bash
DEVICE_ID=<device-id> DEVICE_LABEL=<ipad-or-iphone-step> Scripts/collect_device_automation_log.sh
```
- The helper copies app install metadata, app-container automation file listing, and `latest.jsonl` into `Reports/Automation/<timestamp>-<device-label>-*`.
- The copied `latest.jsonl` must be fresh for the step being proven. If its modification time or newest `app_launched` timestamp predates the current proof action, relaunch the app, repeat the step if needed, and collect again.
- The copied `*-app.json` must be paired with its matching `*-latest.jsonl` so the verifier can reject same-file reuse, wrong app version/build, wrong bundle ID, and purchase/cross-device evidence captured from the same physical device.
- After the five proof bundles are collected, run the verifier:
```bash
Scripts/verify_premium_cross_device_evidence.py \
  --fresh-free-a Reports/Automation/<device-a-fresh-free>-latest.jsonl \
  --fresh-free-a-app Reports/Automation/<device-a-fresh-free>-app.json \
  --fresh-free-b Reports/Automation/<device-b-fresh-free>-latest.jsonl \
  --fresh-free-b-app Reports/Automation/<device-b-fresh-free>-app.json \
  --purchase Reports/Automation/<device-a-purchase>-latest.jsonl \
  --purchase-app Reports/Automation/<device-a-purchase>-app.json \
  --cross-device Reports/Automation/<device-b-unlock>-latest.jsonl \
  --cross-device-app Reports/Automation/<device-b-unlock>-app.json \
  --restore Reports/Automation/<restore-after-reinstall>-latest.jsonl \
  --restore-app Reports/Automation/<restore-after-reinstall>-app.json \
  --expected-version 00.00.03 \
  --expected-build 2 \
  --min-timestamp <proof-start-iso8601>
```
- The verifier rejects stale bundles with no StoreKit event after the latest `app_launched`, missing `premium_backend_mode=storekit`, DEBUG fallback messages, single-file reuse across proof steps, same physical device reused for purchase and cross-device proof, wrong app metadata, wrong product ID, wrong StoreKit context, non-StoreKit purchase source, missing transaction listener evidence, and missing fresh-free state on either device.
- Before trusting a future verifier edit, run the local regression suite:
```bash
Scripts/test_verify_premium_cross_device_evidence.py
```
- The regression suite uses only temporary JSONL/app-metadata fixtures. It does not touch connected devices, Apple accounts, app installs, purchases, or restores.
- Capture screenshots or short screen recordings only for state transitions: fresh Free state, purchase completion on device A, Premium state on device B, and restore-after-reinstall Premium state.
- Each accepted evidence bundle must include the `app_launched` event with version/build and `premium_backend_mode`, then the relevant StoreKit result event.
- Redact account email, payment sheet details, and full user file paths. Device names, product ID, version, build, purchase state, and entitlement state are allowed if the user approves.

## Acceptance Checklist
1. Fresh free install on both devices.
   - Delete or reinstall the app on iPhone and iPad.
   - Launch both devices without debug premium override.
   - Evidence: collect one bundle per device. Each `app_launched` has `premium_backend_mode=storekit`; visible state is `Free`; `purchase_state` is `free`; restore/current entitlement result is `not_purchased`; premium-gated controls still show Premium prompt.
2. Purchase Premium on device A.
   - Trigger the in-app Premium purchase through the app UI.
   - Complete StoreKit purchase using the approved account.
   - Evidence: `remove_ads_storekit_result` with `status=purchased`, `context=manual_purchase`; `purchase_state_changed` with `state=active`, `source=storekit`, `purchase_state=remove_ads`; premium controls unlock.
3. Prove same-account unlock on device B.
   - Launch the app on the other device after purchase on device A.
   - Wait for launch entitlement restore and transaction updates.
   - Evidence: `remove_ads_entitlement_restore_started`, `remove_ads_transaction_updates_started`, and `remove_ads_storekit_result` with `status=restored` or `purchased`, `context=launch` or `transaction_update`; visible state becomes `Premium`; premium controls unlock without a second purchase.
4. Restore after reinstall.
   - Delete/reinstall the app on at least one device.
   - Use Restore Purchase or launch entitlement restore, depending on the chosen proof path.
   - Evidence: `remove_ads_storekit_result` with `status=restored`, `context=manual_restore` or `launch`; visible state is `Premium`; premium controls unlock.

## Failure Modes To Record
- StoreKit product unavailable or wrong product ID.
- Purchase prompt cancelled, pending, unverified, revoked, or failed.
- Device locked, not trusted, provisioning profile missing, or install blocked.
- Devices use different Apple accounts or different sandbox testers.
- Launch restore is delayed and only resolves after manual Restore Purchase.
- DEBUG local fallback produces `purchased` without real StoreKit entitlement.
- App reinstall does not start from free state because local data was not cleared.
- Automation logs missing one of the required events.
- `app_launched` reports `premium_backend_mode=local_unlock` or a DEBUG fallback message appears after a StoreKit failure.
- Automation evidence exists only on the purchasing device, leaving cross-device sharing unproven.

## Current Status
Preflight and runbook only. Real purchase/restore proof was not executed in this run because it requires user approval for account environment, app data reset, and purchase/restore interactions.

2026-06-02 preflight:
- Added `Scripts/preflight_premium_cross_device_gate.sh`.
- Preflight passed: required release-gate files were present, helper/verifier scripts were executable, verifier regression suite passed 7 cases, and `devicectl` listed both the iPad and iPhone as `available (paired)`.
- This preflight is approval-readiness evidence only. It does not prove purchase success, restore success, same-account entitlement sharing, or current automation log freshness.

2026-06-02 helper smoke:
- Added `Scripts/collect_device_automation_log.sh`.
- Read-only iPad smoke copied current app metadata and `Reports/Automation/latest.jsonl` to `Reports/Automation/20260602-075929-ipad-smoke-*`.
- That smoke targeted the legacy `Documents/Reports/Automation` path and copied an older stale log, so it does not count as current automation-log path proof.
- Accepted future proof must use the updated helper default path `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation`, and must explicitly confirm fresh timestamps after each purchase/restore step.
- Read-only iPhone smoke confirmed Taption `00.00.03` build `2` is installed, but the legacy `Documents/Reports/Automation` path was not present. Accepted future proof must launch the current app on iPhone first, wait for fresh `app_launched` / StoreKit logging under the temp path, then collect again.
- Added `Scripts/verify_premium_cross_device_evidence.py` to reject weak JSONL and app-metadata evidence after user-approved proof collection.
- Added `Scripts/test_verify_premium_cross_device_evidence.py`; current local regression coverage passes for valid fixture acceptance and false-positive rejection around same-file reuse, same-device proof reuse, stale role events, app metadata mismatch, DEBUG fallback, and missing second-device fresh-free evidence.
