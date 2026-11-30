// Builders for App Attest registration tests: a certificate chain under a root generated in the test (never
// Apple's) and an attestation object shaped like the one in Apple's "Attestation Object Validation Guide".
import { APP_ID, NOW, cat, enc, int, makeDevice, oidBytes, rawToDer, seq, sha256, tlv, utc } from "./helpers.mjs";

export const DAY = 86_400_000;
export const NONCE_OID = "1.2.840.113635.100.8.2";
export const PRODUCTION_AAGUID = cat(enc("appattest"), new Uint8Array(7));
export const DEVELOPMENT_AAGUID = enc("appattestdevelop");
export const POLICY = Object.freeze({ validationCategories: [2, 4], requireExtensions: true, minBundleVersion: null });
const ROOT_NAME = "Test App Attestation Root CA", MIDDLE_NAME = "Test App Attestation CA 1";
const SIGNATURE_OID = { "P-256": "1.2.840.10045.4.3.2", "P-384": "1.2.840.10045.4.3.3" };

const newKey = (curve) => crypto.subtle.generateKey({ name: "ECDSA", namedCurve: curve }, true, ["sign", "verify"]);
export const randomChallenge = () => Buffer.from(crypto.getRandomValues(new Uint8Array(32))).toString("base64url");
export const pem = (der) => `-----BEGIN CERTIFICATE-----\n${Buffer.from(der).toString("base64").replace(/(.{64})/g, "$1\n")}\n-----END CERTIFICATE-----\n`;

// MARK: X.509

export const name = (commonName) => seq(tlv(0x31, seq(oidBytes("2.5.4.3"), tlv(0x0c, enc(commonName)))));
export const extension = (oid, value, critical = false) => seq(oidBytes(oid), ...(critical ? [tlv(0x01, [0xff])] : []), tlv(0x04, value));
export const basicConstraints = (isCA) => extension("2.5.29.19", seq(...(isCA ? [tlv(0x01, [0xff])] : [])), true);

export async function certificate({ subject, issuer, subjectKey, issuerKey, from, to, extensions = [], innerSignatureOid }) {
  const issuerCurve = issuerKey.publicKey.algorithm.namedCurve;
  const signatureOid = SIGNATURE_OID[issuerCurve];
  const spki = new Uint8Array(await crypto.subtle.exportKey("spki", subjectKey.publicKey));
  const tbs = seq(
    tlv(0xa0, int([2])), int([7]), seq(oidBytes(innerSignatureOid ?? signatureOid)), name(issuer), seq(utc(from), utc(to)), name(subject), spki,
    ...(extensions.length ? [tlv(0xa3, seq(...extensions))] : []),
  );
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: issuerCurve === "P-384" ? "SHA-384" : "SHA-256" }, issuerKey.privateKey, tbs));
  return seq(tbs, seq(oidBytes(signatureOid)), tlv(0x03, cat([0], rawToDer(raw))));
}

/** A test root and one intermediate. Options bend one property at a time. */
export async function makePki(o = {}) {
  const rootKey = await newKey("P-384"), midKey = await newKey("P-384");
  const rootCert = await certificate({
    subject: ROOT_NAME, issuer: ROOT_NAME, subjectKey: rootKey, issuerKey: rootKey,
    from: o.rootFrom ?? NOW - 3650 * DAY, to: o.rootTo ?? NOW + 3650 * DAY, extensions: [basicConstraints(true)],
  });
  const midCert = await certificate({
    subject: MIDDLE_NAME, issuer: o.midIssuerName ?? ROOT_NAME, subjectKey: midKey, issuerKey: o.midSigner ?? rootKey,
    from: o.midFrom ?? NOW - 365 * DAY, to: o.midTo ?? NOW + 365 * DAY,
    extensions: [...(o.midIsCA === false ? [basicConstraints(false)] : [basicConstraints(true)]), ...(o.midExtensions ?? [])],
  });
  return { rootKey, rootCert, midKey, midCert };
}

// MARK: CBOR

const head = (major, n) => (n < 24 ? [(major << 5) | n] : n < 256 ? [(major << 5) | 24, n] : [(major << 5) | 25, n >> 8, n & 255]);
export const cbor = {
  uint: (n) => Uint8Array.from(head(0, n)),
  text: (value) => cat(head(3, enc(value).length), enc(value)),
  bytes: (value) => cat(head(2, value.length), value),
  array: (items) => cat(head(4, items.length), ...items),
  map: (pairs) => cat(head(5, pairs.length), ...pairs.flat()),
};

/** The extensions dictionary of an attestation, spelled as in Apple's sample (category = 4 little-endian bytes). */
export const appExtensions = ({ category = 4, version = "379", keys = ["apple_bundle_version_01", "apple_validation_category_01"] } = {}) => cbor.map([
  [cbor.text(keys[0]), typeof version === "string" ? cbor.text(version) : version],
  [cbor.text(keys[1]), typeof category === "number" ? cbor.bytes([category, 0, 0, 0]) : category],
]);
export const assertionExtensions = (o = {}) => appExtensions({ ...o, keys: ["bundleVersion", "validationCategory"] });

const coseKey = (point) => cat([0xa5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20], point.subarray(1, 33), [0x22, 0x58, 0x20], point.subarray(33));
const u32 = (n) => [n >>> 24, (n >>> 16) & 255, (n >>> 8) & 255, n & 255];

// MARK: attestation object

/**
 * What `attestKey` would return for `challenge`, under the test PKI. Every option replaces one part so a
 * test can break exactly one verification step.
 */
export async function makeAttestation(o = {}) {
  const pki = o.pki ?? await makePki();
  const device = o.device ?? await makeDevice();
  const challenge = o.challenge ?? randomChallenge();
  const keyIdBytes = await sha256(device.publicKey);
  const credentialId = o.credentialId ?? keyIdBytes;
  const authData = cat(
    await sha256(enc(o.appId ?? APP_ID)), [0x40], u32(o.counter ?? 0), o.aaguid ?? PRODUCTION_AAGUID,
    [credentialId.length >> 8, credentialId.length & 255], credentialId, coseKey(device.publicKey),
    o.extensions === undefined ? appExtensions() : o.extensions,
  );
  const clientDataHash = await sha256(Buffer.from(o.signedChallenge ?? challenge, "base64url"));
  const nonce = await sha256(cat(authData, clientDataHash));
  const nonceExtension = o.nonceExtension === undefined ? seq(tlv(0xa1, tlv(0x04, nonce))) : typeof o.nonceExtension === "function" ? o.nonceExtension(nonce) : o.nonceExtension;
  const leafCert = await certificate({
    subject: "test credential", issuer: o.leafIssuerName ?? MIDDLE_NAME, subjectKey: o.certifiedKey ?? device.pair, issuerKey: o.leafSigner ?? pki.midKey,
    from: o.leafFrom ?? NOW - DAY, to: o.leafTo ?? NOW + 2 * DAY, innerSignatureOid: o.leafInnerSignatureOid,
    extensions: [basicConstraints(false), ...(nonceExtension ? [extension(NONCE_OID, nonceExtension)] : []), ...(o.leafExtensions ?? [])],
  });
  const x5c = o.x5c ? o.x5c(leafCert, pki) : [leafCert, pki.midCert];
  const statement = cbor.map([[cbor.text("x5c"), cbor.array(x5c.map(cbor.bytes))], [cbor.text("receipt"), cbor.bytes(enc("test receipt"))], ...(o.statementExtra ?? [])]);
  const attestation = cat(cbor.map([
    [cbor.text("fmt"), cbor.text(o.fmt ?? "apple-appattest")], [cbor.text("attStmt"), statement], [cbor.text("authData"), cbor.bytes(authData)], ...(o.extra ?? []),
  ]), o.trailing ?? []);
  return { attestation, keyId: o.keyId ?? device.keyId, challenge, device, pki, authData, leafCert };
}
