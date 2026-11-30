// Pro subscription entitlement: the StoreKit signed transaction is verified with the pinned chain check,
// then the subscription rule decides. The certificate chain here is made in the test (the root hash is injected).
import assert from "node:assert/strict";
import test from "node:test";
import { RECHECK_MS, subscriptionExpiry, verifyEntitlement } from "../src/entitlement.js";
import { BUNDLE_ID, NOW, PRODUCT_ID, chain, jws, makeWorld, subscription } from "../support/helpers.mjs";

const RULES = { now: NOW, bundleId: BUNDLE_ID, productIds: [PRODUCT_ID] };

test("a live subscription for this app and product entitles; anything else does not", () => {
  assert.equal(subscriptionExpiry(subscription(), RULES), NOW + 20 * 86_400_000);
  for (const [extra, why] of [
    [{ bundleId: "com.example.other" }, "another app"], [{ productId: "com.example.finalier.other" }, "another product"],
    [{ type: "Non-Consumable" }, "not a subscription"], [{ revocationDate: NOW - 1 }, "refunded"],
    [{ expiresDate: NOW }, "expired"], [{ expiresDate: undefined }, "no expiry"], [{ environment: "Sandbox" }, "sandbox on a production relay"],
    [{ environment: "Xcode" }, "local test transaction"],
  ]) {
    assert.equal(subscriptionExpiry(subscription(extra), RULES), null, why);
  }
  assert.equal(subscriptionExpiry(subscription({ environment: "Sandbox" }), { ...RULES, allowSandbox: true }), NOW + 20 * 86_400_000);
  assert.equal(subscriptionExpiry(null, RULES), null);
});

test("one presentation is trusted for a day at most, and never past the expiry", async () => {
  const made = await chain();
  const long = await verifyEntitlement(await jws(made, subscription()), { ...RULES, rootSha256: made.rootSha256 });
  assert.deepEqual(long, { ok: true, until: NOW + RECHECK_MS });
  const short = await verifyEntitlement(await jws(made, subscription({ expiresDate: NOW + 60_000 })), { ...RULES, rootSha256: made.rootSha256 });
  assert.deepEqual(short, { ok: true, until: NOW + 60_000 });
});

test("a transaction that Apple did not sign is refused", async () => {
  const made = await chain();
  const good = await jws(made, subscription());
  assert.equal((await verifyEntitlement(good, RULES)).error, "untrusted_root", "the test chain is not Apple's root");
  const other = await chain();
  assert.equal((await verifyEntitlement(await jws(made, subscription(), { signWith: other.leaf }), { ...RULES, rootSha256: made.rootSha256 })).error, "bad_signature");
  const [head, , sig] = good.split(".");
  const forged = `${head}.${Buffer.from(JSON.stringify(subscription({ expiresDate: NOW + 9e9 }))).toString("base64url")}.${sig}`;
  assert.equal((await verifyEntitlement(forged, { ...RULES, rootSha256: made.rootSha256 })).error, "bad_signature");
  assert.equal((await verifyEntitlement("a.b", RULES)).ok, false);
});

test("the entitlement route turns a verified subscription into gate access, and a refund takes it away", async () => {
  const w = await makeWorld({ entitled: false });
  const made = await chain();
  const deps = { rootSha256: made.rootSha256 };
  assert.equal((await w.check()).status, 403, "no subscription yet");

  const granted = await w.send("/v1/entitlement", { signedTransaction: await jws(made, subscription()) }, { deps });
  assert.deepEqual([granted.status, await granted.json()], [200, { entitledUntil: NOW + RECHECK_MS }]);
  assert.equal((await w.check()).status, 200);
  w.now += RECHECK_MS;
  assert.equal((await w.check()).status, 403, "the app must present the transaction again after a day");

  const again = await w.send("/v1/entitlement", { signedTransaction: await jws(made, subscription()) }, { deps });
  assert.equal(again.status, 200);
  const refunded = await w.send("/v1/entitlement", { signedTransaction: await jws(made, subscription({ revocationDate: w.now })) }, { deps });
  assert.deepEqual([refunded.status, (await refunded.json()).code], [403, "not_entitled"]);
  assert.equal((await w.check()).status, 403);
  assert.equal(w.bedrock.calls.length, 1);
});

test("the entitlement route needs the device assertion and a transaction", async () => {
  const w = await makeWorld({ entitled: false });
  const made = await chain();
  const bare = new Request("https://relay.test/v1/entitlement", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ signedTransaction: await jws(made, subscription()) }) });
  assert.equal((await w.handle(bare, { rootSha256: made.rootSha256 })).status, 401);
  assert.equal((await w.send("/v1/entitlement", { transaction: "x" })).status, 422);
  assert.equal((await w.send("/v1/entitlement", { signedTransaction: await jws(made, subscription()) })).status, 403, "without the injected test root the chain is not Apple's");
  assert.equal((await w.store.getDevice(w.device.keyId)).entitledUntil, 0);
});

test("a payload that cannot be verified leaves a live entitlement in place", async () => {
  const w = await makeWorld({ entitled: false });
  const made = await chain();
  const deps = { rootSha256: made.rootSha256 };
  assert.equal((await w.send("/v1/entitlement", { signedTransaction: await jws(made, subscription()) }, { deps })).status, 200);
  const until = (await w.store.getDevice(w.device.keyId)).entitledUntil;
  const other = await chain();
  for (const [unverifiable, why] of [
    ["a.b", "malformed"],
    [await jws(made, subscription(), { signWith: other.leaf }), "bad signature"],
    [await jws(other, subscription()), "foreign root"],
  ]) {
    const refused = await w.send("/v1/entitlement", { signedTransaction: unverifiable }, { deps });
    assert.equal(refused.status, 403, why);
    assert.equal((await w.store.getDevice(w.device.keyId)).entitledUntil, until, why);
  }
  assert.equal((await w.check()).status, 200, "still entitled");
});
