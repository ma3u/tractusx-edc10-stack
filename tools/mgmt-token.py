#!/usr/bin/env python3
"""Local Management API token issuer of the "plain" participant (upstream EDC image). Local test key, signs with openssl.

  mgmt-token.py init                 create .secrets/plain-mgmt-key.pem and .secrets/plain-jwks/.well-known/jwks.json
  mgmt-token.py token [sub] [scope]  print a signed JWT (default: an admin service account)
"""
import base64, json, os, subprocess, sys, time, uuid

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEY = os.path.join(HERE, ".secrets", "plain-mgmt-key.pem")
JWKS = os.path.join(HERE, ".secrets", "plain-jwks", ".well-known", "jwks.json")
ISSUER = "http://plain-jwks:8000"
KID = "plain-mgmt-1"

def b64(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def init():
    os.makedirs(os.path.dirname(JWKS), exist_ok=True)
    subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", KEY], check=True)
    os.chmod(KEY, 0o600)
    mod = subprocess.run(["openssl", "rsa", "-in", KEY, "-noout", "-modulus"], check=True, capture_output=True, text=True).stdout
    n = bytes.fromhex(mod.strip().split("=", 1)[1])
    with open(JWKS, "w") as f:
        json.dump({"keys": [{"kty": "RSA", "use": "sig", "alg": "RS256", "kid": KID, "n": b64(n), "e": "AQAB"}]}, f)

def token(sub="plain-admin", scope="management-api:admin management-api:read management-api:write"):
    now = int(time.time())
    h = b64(json.dumps({"alg": "RS256", "typ": "JWT", "kid": KID}).encode())
    p = b64(json.dumps({"iss": ISSUER, "sub": sub, "scope": scope, "iat": now, "nbf": now, "exp": now + 3600, "jti": str(uuid.uuid4())}).encode())
    sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", KEY], input=f"{h}.{p}".encode(), check=True, capture_output=True).stdout
    return f"{h}.{p}.{b64(sig)}"

if __name__ == "__main__":
    if sys.argv[1:2] == ["init"]: init()
    else: print(token(*sys.argv[2:]))
