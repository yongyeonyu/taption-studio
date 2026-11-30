// Minimal CBOR reader for App Attest objects (RELAY1130 second pass). Definite lengths only.
// Supported: unsigned and negative integers, byte strings, text strings, arrays, maps with integer or
// text keys. Tags, floats, simple values, indefinite lengths and 8-byte arguments are refused: none of them
// appears in an attestation or assertion object, and refusing them keeps the reader small.
const MAX_DEPTH = 6;
const text = new TextDecoder("utf-8", { fatal: true });

function head(bytes, at) {
  if (at >= bytes.length) throw new Error("cbor_short");
  const major = bytes[at] >> 5, info = bytes[at] & 31;
  const width = info < 24 ? 0 : info === 24 ? 1 : info === 25 ? 2 : info === 26 ? 4 : -1;
  if (width < 0) throw new Error("cbor_argument");
  if (at + 1 + width > bytes.length) throw new Error("cbor_short");
  let value = width === 0 ? info : 0;
  for (let i = 0; i < width; i++) value = value * 256 + bytes[at + 1 + i];
  return { major, value, next: at + 1 + width };
}

/** Reads one item at `at`. Returns `{ value, next }`; maps come back as `Map`, byte strings as views. */
export function decodeItem(bytes, at = 0, depth = 0) {
  if (depth > MAX_DEPTH) throw new Error("cbor_depth");
  const { major, value, next } = head(bytes, at);
  if (major === 0) return { value, next };
  if (major === 1) return { value: -1 - value, next };
  if (major === 2 || major === 3) {
    const end = next + value;
    if (end > bytes.length) throw new Error("cbor_short");
    const body = bytes.subarray(next, end);
    return { value: major === 2 ? body : text.decode(body), next: end };
  }
  if (major === 4) {
    const items = [];
    let cursor = next;
    for (let i = 0; i < value; i++) {
      const item = decodeItem(bytes, cursor, depth + 1);
      items.push(item.value);
      cursor = item.next;
    }
    return { value: items, next: cursor };
  }
  if (major === 5) {
    const map = new Map();
    let cursor = next;
    for (let i = 0; i < value; i++) {
      const key = decodeItem(bytes, cursor, depth + 1);
      if ((typeof key.value !== "string" && typeof key.value !== "number") || map.has(key.value)) throw new Error("cbor_key");
      const item = decodeItem(bytes, key.next, depth + 1);
      map.set(key.value, item.value);
      cursor = item.next;
    }
    return { value: map, next: cursor };
  }
  throw new Error("cbor_type");
}

/** Reads exactly one item that must use every byte. */
export function decodeCbor(bytes) {
  const item = decodeItem(bytes, 0);
  if (item.next !== bytes.length) throw new Error("cbor_trailing");
  return item.value;
}
