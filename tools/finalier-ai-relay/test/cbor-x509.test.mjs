// The two small parsers behind the attestation check: CBOR (src/cbor.js) and X.509 DER (src/x509.js).
import assert from "node:assert/strict";
import { X509Certificate } from "node:crypto";
import test from "node:test";
import { webCrypto } from "../src/app-attest.js";
import { decodeCbor, decodeItem } from "../src/cbor.js";
import { certificateFromText, children, issuedBy, parseCertificate, readTlv, verifyChain } from "../src/x509.js";
import { DAY, basicConstraints, cbor, certificate, makeAttestation, makePki, pem } from "../support/attest-helpers.mjs";
import { NOW, b64, enc, seq, tlv } from "../support/helpers.mjs";

test("cbor: integers, strings, arrays and maps are read", () => {
  assert.equal(decodeCbor(Uint8Array.from([0x17])), 23);
  assert.equal(decodeCbor(Uint8Array.from([0x18, 0xff])), 255);
  assert.equal(decodeCbor(Uint8Array.from([0x19, 0x01, 0x00])), 256);
  assert.equal(decodeCbor(Uint8Array.from([0x1a, 0x00, 0x01, 0x00, 0x00])), 65_536);
  assert.equal(decodeCbor(Uint8Array.from([0x26])), -7);
  assert.equal(decodeCbor(cbor.text("apple-appattest")), "apple-appattest");
  assert.deepEqual([...decodeCbor(cbor.bytes([1, 2, 3]))], [1, 2, 3]);
  assert.deepEqual(decodeCbor(cbor.array([cbor.uint(1), cbor.text("a")])), [1, "a"]);
  const map = decodeCbor(cbor.map([[cbor.text("k"), cbor.uint(300)], [cbor.uint(1), cbor.array([])]]));
  assert.deepEqual([map.get("k"), map.get(1)], [300, []]);
  assert.deepEqual(decodeItem(Uint8Array.from([0x01, 0x02]), 0), { value: 1, next: 1 });
});

test("cbor: anything outside the supported subset or past the end throws", () => {
  const bad = [
    [], [0x18], [0x42, 0x01], [0x62, 0xff, 0xfe], // short, short argument, short body, invalid UTF-8
    [0x5f, 0xff], [0x9f, 0xff], [0xbf, 0xff], // indefinite lengths
    [0x1b, 0, 0, 0, 0, 0, 0, 0, 1], // 8-byte argument
    [0xc0, 0x00], [0xf5], [0xfa, 0, 0, 0, 0], // tag, simple value, float
    [0xa1, 0x41, 0x00, 0x00], // byte-string key
    [0xa2, 0x61, 0x61, 0x00, 0x61, 0x61, 0x01], // duplicate key
    [0x01, 0x02], // trailing byte
    [0x81, 0x81, 0x81, 0x81, 0x81, 0x81, 0x81, 0x81, 0x00], // too deep
  ];
  for (const bytes of bad) assert.throws(() => decodeCbor(Uint8Array.from(bytes)), `0x${Buffer.from(bytes).toString("hex")}`);
});

test("der: lengths are definite, bounded and must fit their parent", () => {
  assert.deepEqual(readTlv(Uint8Array.from([0x04, 0x02, 9, 9]), 0), { tag: 0x04, at: 0, start: 2, end: 4 });
  assert.equal(readTlv(tlv(0x04, new Uint8Array(300)), 0).end, 304);
  for (const bytes of [[0x04], [0x04, 0x03, 1], [0x30, 0x80, 0, 0], [0x04, 0x85, 0, 0, 0, 0, 1, 0], [0x04, 0x82, 0x01]]) {
    assert.throws(() => readTlv(Uint8Array.from(bytes), 0), `0x${Buffer.from(bytes).toString("hex")}`);
  }
  const outer = Uint8Array.from([0x30, 0x03, 0x04, 0x02, 1, 2]); // the child runs past its parent
  assert.throws(() => children(outer, { start: 2, end: 5 }));
});

test("x509: the reader agrees with Node's own parser on a generated certificate", async () => {
  const made = await makeAttestation();
  for (const der of [made.leafCert, made.pki.midCert, made.pki.rootCert]) {
    const ours = parseCertificate(der), node = new X509Certificate(der);
    assert.equal(ours.notBefore, Date.parse(node.validFrom));
    assert.equal(ours.notAfter, Date.parse(node.validTo));
    assert.equal(ours.isCA, node.ca);
    const jwk = node.publicKey.export({ format: "jwk" });
    assert.deepEqual([...ours.publicKey], [4, ...Buffer.from(jwk.x, "base64url"), ...Buffer.from(jwk.y, "base64url")]);
    assert.equal(ours.curve.name, jwk.crv);
  }
  const leaf = parseCertificate(made.leafCert), middle = parseCertificate(made.pki.midCert), root = parseCertificate(made.pki.rootCert);
  assert.equal(await issuedBy(leaf, middle, webCrypto), true);
  assert.equal(await issuedBy(middle, root, webCrypto), true);
  assert.equal(await issuedBy(leaf, root, webCrypto), false);
  assert.equal(leaf.extensions.get("2.5.29.19").critical, true);
});

test("x509: malformed certificates throw", async () => {
  const { leafCert } = await makeAttestation();
  assert.throws(() => parseCertificate(Uint8Array.from([...leafCert, 0])), "trailing byte");
  assert.throws(() => parseCertificate(leafCert.subarray(0, leafCert.length - 1)), "cut short");
  assert.throws(() => parseCertificate(seq(seq(), seq(), tlv(0x03, [0]))), "empty parts");
  const rsaLike = Uint8Array.from(leafCert);
  const at = Buffer.from(rsaLike).indexOf(Buffer.from("2a8648ce3d0201", "hex")); // id-ecPublicKey
  rsaLike[at + 6] = 0x02;
  assert.throws(() => parseCertificate(rsaLike), "not an EC key");
});

test("x509: the configured root is one certificate as PEM or base64, nothing else", async () => {
  const { rootCert } = await makePki();
  assert.deepEqual([...certificateFromText(pem(rootCert))], [...rootCert]);
  assert.deepEqual([...certificateFromText(`  ${b64(rootCert)}\n`)], [...rootCert]);
  for (const text of [undefined, null, 7, "", "REPLACE_WITH_APPLE_APP_ATTEST_ROOT_CA_PEM", b64(enc("y".repeat(300))), pem(rootCert) + pem(rootCert)]) {
    assert.equal(certificateFromText(text), null);
  }
});

test("x509: verifyChain returns the parsed leaf for a good chain and null for a bad one", async () => {
  const { rootCert, midKey, midCert } = await makePki();
  const leafKey = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const leaf = await certificate({ subject: "leaf", issuer: "Test App Attestation CA 1", subjectKey: leafKey, issuerKey: midKey, from: NOW - DAY, to: NOW + DAY, extensions: [basicConstraints(false)] });
  const good = await verifyChain({ chain: [leaf, midCert], root: rootCert, now: NOW, cryptoImpl: webCrypto });
  assert.equal(good.curve.name, "P-256");
  assert.equal(await verifyChain({ chain: [leaf, midCert], root: rootCert, now: NOW + 2 * DAY, cryptoImpl: webCrypto }), null, "later, the leaf has expired");
  assert.equal(await verifyChain({ chain: [leaf, enc("junk")], root: rootCert, now: NOW, cryptoImpl: webCrypto }), null);
  assert.equal(await verifyChain({ chain: "x", root: rootCert, now: NOW, cryptoImpl: webCrypto }), null);
  // The injected crypto decides: a verifier that says no, or throws, breaks the chain.
  assert.equal(await verifyChain({ chain: [leaf, midCert], root: rootCert, now: NOW, cryptoImpl: { verifyEcdsa: async () => false } }), null);
  assert.equal(await verifyChain({ chain: [leaf, midCert], root: rootCert, now: NOW, cryptoImpl: { verifyEcdsa: async () => { throw new Error("boom"); } } }), null);
});
