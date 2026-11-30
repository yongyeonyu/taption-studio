// Pro subscription check for finalier-ai-relay (RELAY1130, owner decision 2026-11-29: monthly Pro subscription).
// The JWS chain and signature check is the pinned BOKKI `app-store.js` `verifySignedTransaction`.
// BOKKI's `grantsPro` is for a one-time purchase, so the subscription rule lives here.
//
// UNVERIFIED against Apple's App Store Server API documentation in this work: the decoded transaction field
// names and values used below (`type` "Auto-Renewable Subscription", `expiresDate` in milliseconds,
// `revocationDate`, `environment` "Production" / "Sandbox").
// Known limit: without the App Store Server API the relay only sees what the app presents, so a refund is
// noticed at the next presentation; `RECHECK_MS` bounds how long one presentation is trusted.
import { verifySignedTransaction } from "./pinned/app-store.js";

export const RECHECK_MS = 24 * 3_600_000;
const SUBSCRIPTION_TYPE = "Auto-Renewable Subscription";

/** Whether a verified transaction is a live FINALiER Pro subscription. Returns the expiry (ms) or null. */
export function subscriptionExpiry(transaction, { now, bundleId, productIds, allowSandbox = false }) {
  if (!transaction || transaction.bundleId !== bundleId || !productIds.includes(transaction.productId)) return null;
  if (transaction.type !== SUBSCRIPTION_TYPE || transaction.revocationDate) return null;
  if (transaction.environment !== "Production" && !(allowSandbox && transaction.environment === "Sandbox")) return null;
  return Number.isFinite(transaction.expiresDate) && transaction.expiresDate > now ? transaction.expiresDate : null;
}

/** `{ ok: true, until }` (the time this presentation stops counting) or `{ ok: false, error }`. */
export async function verifyEntitlement(jws, { now, bundleId, productIds, allowSandbox = false, rootSha256 }) {
  const verified = await verifySignedTransaction(jws, rootSha256 ? { now, rootSha256 } : { now });
  if (!verified.ok) return { ok: false, error: verified.error };
  const expiry = subscriptionExpiry(verified.transaction, { now, bundleId, productIds, allowSandbox });
  if (expiry === null) return { ok: false, error: "not_entitled" };
  return { ok: true, until: Math.min(expiry, now + RECHECK_MS) };
}
