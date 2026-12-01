#!/usr/bin/env python3
"""Minimal App Store Connect API client for FREREL1201 (owner: "383 심사 ㄱㄱ").

Usage: asc.py GET /v1/apps?filter[bundleId]=com.taption.studio
       asc.py POST /v1/reviewSubmissions '{"data": ...}'
Reads the committed identity and the local .p8; never prints the key or token.
"""
import base64, json, sys, time, urllib.request, urllib.error
from pathlib import Path
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, utils

REPO = Path(__file__).resolve().parents[3]
CFG = json.loads((REPO / "ios/Config/AppStoreConnect.json").read_text())
KEY = Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{CFG['keyID']}.p8"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token() -> str:
    header = {"alg": "ES256", "kid": CFG["keyID"], "typ": "JWT"}
    now = int(time.time())
    payload = {"iss": CFG["issuerID"], "iat": now, "exp": now + 1000, "aud": "appstoreconnect-v1"}
    signing = f"{b64(json.dumps(header).encode())}.{b64(json.dumps(payload).encode())}"
    key = serialization.load_pem_private_key(KEY.read_bytes(), password=None)
    der = key.sign(signing.encode(), ec.ECDSA(hashes.SHA256()))
    r, s = utils.decode_dss_signature(der)
    return f"{signing}.{b64(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))}"


def call(method: str, path: str, body: str | None = None):
    url = path if path.startswith("http") else f"https://api.appstoreconnect.apple.com{path}"
    req = urllib.request.Request(url, method=method, data=body.encode() if body else None)
    req.add_header("Authorization", f"Bearer {token()}")
    if body:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as err:
        raw = err.read()
        return err.code, (json.loads(raw) if raw else None)


if __name__ == "__main__":
    status, data = call(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    print(json.dumps({"status": status, "body": data}, ensure_ascii=False, indent=1))
