// Minimal X.509 reader and chain check for App Attest (RELAY1130 second pass). ECDSA P-256/P-384 only.
// It reads what the attestation check needs: signed bytes, signature, names, validity, public key point,
// extensions. It does not do revocation, name constraints or policy processing.
// The trust anchor is always passed in by the caller: no certificate is embedded in this file.
const OID_EC_PUBLIC_KEY = "1.2.840.10045.2.1";
const OID_BASIC_CONSTRAINTS = "2.5.29.19";
const OID_KEY_USAGE = "2.5.29.15";
const SIGNATURE_HASH = { "1.2.840.10045.4.3.2": "SHA-256", "1.2.840.10045.4.3.3": "SHA-384" };
const CURVES = { "1.2.840.10045.3.1.7": { name: "P-256", size: 32 }, "1.3.132.0.34": { name: "P-384", size: 48 } };
const UNDERSTOOD_CRITICAL = new Set([OID_BASIC_CONSTRAINTS, OID_KEY_USAGE]);
export const MAX_CHAIN_CERTIFICATES = 4;

const sameBytes = (a, b) => a.length === b.length && a.every((value, i) => value === b[i]);

// MARK: DER

/** One DER element at `at`: `{ tag, at, start, end }` (value is `bytes[start..end)`). Definite lengths only. */
export function readTlv(bytes, at, limit = bytes.length) {
  if (at + 2 > limit) throw new Error("der_short");
  const tag = bytes[at];
  let length = bytes[at + 1], start = at + 2;
  if (length === 0x80) throw new Error("der_indefinite");
  if (length & 0x80) {
    const count = length & 0x7f;
    if (count > 4 || start + count > limit) throw new Error("der_length");
    length = 0;
    for (let i = 0; i < count; i++) length = length * 256 + bytes[start + i];
    start += count;
  }
  const end = start + length;
  if (end > limit) throw new Error("der_overflow");
  return { tag, at, start, end };
}

/** The elements inside a constructed element; they must fill it exactly. */
export function children(bytes, parent) {
  const out = [];
  for (let at = parent.start; at < parent.end;) {
    const child = readTlv(bytes, at, parent.end);
    out.push(child);
    at = child.end;
  }
  return out;
}

const expect = (element, tag) => { if (!element || element.tag !== tag) throw new Error("der_shape"); return element; };

function oid(bytes, element) {
  expect(element, 0x06);
  const body = bytes.subarray(element.start, element.end);
  if (body.length === 0) throw new Error("der_oid");
  const parts = [Math.min(Math.floor(body[0] / 40), 2)];
  parts.push(body[0] - parts[0] * 40);
  let value = 0;
  for (let i = 1; i < body.length; i++) {
    value = value * 128 + (body[i] & 0x7f);
    if (!(body[i] & 0x80)) { parts.push(value); value = 0; }
  }
  return parts.join(".");
}

function time(bytes, element) {
  const value = new TextDecoder().decode(bytes.subarray(element.start, element.end));
  const m = element.tag === 0x17 ? /^(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(value)
    : element.tag === 0x18 ? /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/.exec(value) : null;
  if (!m) throw new Error("der_time");
  const year = element.tag === 0x17 ? Number(m[1]) + (Number(m[1]) < 50 ? 2000 : 1900) : Number(m[1]);
  return Date.UTC(year, Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
}

/** BIT STRING with no unused bits -> its bytes. */
function bitString(bytes, element) {
  expect(element, 0x03);
  if (element.end - element.start < 1 || bytes[element.start] !== 0) throw new Error("der_bits");
  return bytes.subarray(element.start + 1, element.end);
}

// MARK: certificate

/**
 * Reads one certificate. Throws on anything unexpected.
 * `publicKey` is the uncompressed X9.62 point, `extensions` maps OID -> `{ critical, value }`.
 */
export function parseCertificate(der) {
  const top = expect(readTlv(der, 0), 0x30);
  if (top.end !== der.length) throw new Error("der_trailing");
  const parts = children(der, top);
  if (parts.length !== 3) throw new Error("der_shape");
  const [tbs, outerAlgorithm, signature] = parts;
  expect(tbs, 0x30);
  const fields = children(der, tbs);
  let i = fields[0]?.tag === 0xa0 ? 1 : 0; // [0] version
  expect(fields[i++], 0x02); // serial number
  const innerAlgorithm = expect(fields[i++], 0x30);
  const issuer = expect(fields[i++], 0x30);
  const validity = children(der, expect(fields[i++], 0x30));
  const subject = expect(fields[i++], 0x30);
  const spki = children(der, expect(fields[i++], 0x30));
  if (validity.length !== 2 || spki.length !== 2) throw new Error("der_shape");

  const signatureOid = oid(der, children(der, expect(outerAlgorithm, 0x30))[0]);
  // The algorithm inside the signed part must be the one the signature claims.
  if (!sameBytes(der.subarray(innerAlgorithm.at, innerAlgorithm.end), der.subarray(outerAlgorithm.at, outerAlgorithm.end))) throw new Error("x509_algorithm");
  const hash = SIGNATURE_HASH[signatureOid];
  if (!hash) throw new Error("x509_algorithm");

  const keyAlgorithm = children(der, expect(spki[0], 0x30));
  if (keyAlgorithm.length !== 2 || oid(der, keyAlgorithm[0]) !== OID_EC_PUBLIC_KEY) throw new Error("x509_key");
  const curve = CURVES[oid(der, keyAlgorithm[1])];
  const publicKey = bitString(der, spki[1]);
  if (!curve || publicKey.length !== 1 + 2 * curve.size || publicKey[0] !== 0x04) throw new Error("x509_key");

  const extensions = new Map();
  for (const field of fields.slice(i)) {
    if (field.tag !== 0xa3) continue; // [1]/[2] unique IDs are not used
    const list = children(der, field);
    if (list.length !== 1) throw new Error("der_shape");
    for (const extension of children(der, expect(list[0], 0x30))) {
      const entry = children(der, expect(extension, 0x30));
      const id = oid(der, entry[0]);
      const critical = entry.length === 3 ? (expect(entry[1], 0x01), der[entry[1].start] !== 0) : false;
      const value = expect(entry[entry.length - 1], 0x04);
      if (entry.length < 2 || entry.length > 3 || extensions.has(id)) throw new Error("x509_extension");
      extensions.set(id, { critical, value: der.subarray(value.start, value.end) });
    }
  }

  let isCA = false;
  const basic = extensions.get(OID_BASIC_CONSTRAINTS);
  if (basic) {
    const inner = children(basic.value, expect(readTlv(basic.value, 0), 0x30));
    isCA = inner[0]?.tag === 0x01 && basic.value[inner[0].start] !== 0;
  }
  return {
    tbs: der.subarray(tbs.at, tbs.end),
    hash,
    signature: bitString(der, signature),
    issuer: der.subarray(issuer.at, issuer.end),
    subject: der.subarray(subject.at, subject.end),
    notBefore: time(der, validity[0]),
    notAfter: time(der, validity[1]),
    curve,
    publicKey,
    extensions,
    isCA,
  };
}

/** PEM text or bare base64 of one DER certificate -> bytes, or null. */
export function certificateFromText(value) {
  if (typeof value !== "string") return null;
  const body = value.replace(/-----(BEGIN|END) CERTIFICATE-----/g, "").replace(/\s+/g, "");
  if (body.length < 100 || !/^[A-Za-z0-9+/]+={0,2}$/.test(body)) return null;
  try {
    const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
    parseCertificate(der);
    return der;
  } catch {
    return null;
  }
}

// MARK: chain

/** True when `child` names `parent` as issuer, `parent` is a CA and its key signed `child`. */
export async function issuedBy(child, parent, cryptoImpl) {
  if (!sameBytes(child.issuer, parent.subject) || !parent.isCA) return false;
  let signed = false;
  try {
    signed = await cryptoImpl.verifyEcdsa({
      curve: parent.curve.name, size: parent.curve.size, hash: child.hash, publicKey: parent.publicKey, signature: child.signature, message: child.tbs,
    });
  } catch {
    signed = false;
  }
  return signed === true;
}

const inValidity = (certificate, now) => certificate.notBefore <= now && now <= certificate.notAfter;
const understood = (certificate) => [...certificate.extensions].every(([id, extension]) => !extension.critical || UNDERSTOOD_CRITICAL.has(id));

/**
 * Checks `chain` (DER certificates, leaf first, at least one intermediate) up to the trust anchor `root`
 * (DER, supplied by configuration). Every certificate must be inside its validity period at `now`, each one
 * must be issued by the next, and the last one by `root`. Returns the parsed leaf, or null.
 */
export async function verifyChain({ chain, root, now, cryptoImpl }) {
  if (!Array.isArray(chain) || chain.length < 2 || chain.length > MAX_CHAIN_CERTIFICATES) return null;
  let path;
  try {
    path = [...chain, root].map((der) => parseCertificate(der));
  } catch {
    return null;
  }
  for (const certificate of path) {
    if (!inValidity(certificate, now) || !understood(certificate)) return null;
  }
  for (let i = 0; i + 1 < path.length; i++) {
    if (!(await issuedBy(path[i], path[i + 1], cryptoImpl))) return null;
  }
  return path[0];
}
