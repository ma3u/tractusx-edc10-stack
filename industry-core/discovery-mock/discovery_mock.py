#  Copyright (c) 2026 Contributors to the Eclipse Foundation
#
#  See the NOTICE file(s) distributed with this work for additional
#  information regarding copyright ownership.
#
#  This program and the accompanying materials are made available under the
#  terms of the Apache License, Version 2.0 which is available at
#  https://www.apache.org/licenses/LICENSE-2.0.
#
#  SPDX-License-Identifier: Apache-2.0
"""
discovery-mock: the central Catena-X discovery services the Industry Core Hub's consumer side calls, for the local
EDC 1.0 stack. Standard library only. It plays three roles, as the tractusx-sdk discovery clients address them:

  - the central IdP (Keycloak): GET .../realms/<realm>/.well-known/openid-configuration and
    POST .../realms/<realm>/protocol/openid-connect/token (client credentials) hand out an opaque bearer token
  - the Discovery Finder: POST /api/administration/connectors/discovery/search {"types": ["bpn"]}
    -> {"endpoints": [{"type": "bpn", "endpointAddress": <EDC discovery>, ...}]}
  - the EDC Discovery: POST /api/administration/connectors/discovery ["BPNL..."]
    -> [{"bpn": "BPNL...", "connectorEndpoint": [<DSP endpoint>]}]

The BPN -> DSP endpoint table comes from CONNECTORS ("<bpn>=<dsp url>,<bpn>=<dsp url>"). Every call needs the bearer
token it issued, like the real services. Local test stack only: no TLS, no real identity checks.
"""
import json
import os
import secrets
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "8080"))
BASE = os.environ.get("BASE_URL", f"http://discovery-mock:{PORT}")
CONNECTORS = dict(pair.split("=", 1) for pair in os.environ.get("CONNECTORS", "").split(",") if "=" in pair)
EDC_DISCOVERY = "/api/administration/connectors/discovery"
FINDER = EDC_DISCOVERY + "/search"
TOKENS = set()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("discovery-mock %s\n" % (fmt % args))

    def reply(self, status, body):
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def authorized(self):
        auth = self.headers.get("Authorization") or ""
        return auth.startswith("Bearer ") and auth[7:] in TOKENS

    def do_GET(self):
        path = urllib.parse.urlsplit(self.path).path
        if path == "/health":
            return self.reply(200, {"status": "UP"})
        if path.endswith("/.well-known/openid-configuration"):
            issuer = BASE + path[: -len("/.well-known/openid-configuration")]
            return self.reply(200, {
                "issuer": issuer,
                "token_endpoint": issuer + "/protocol/openid-connect/token",
                "userinfo_endpoint": issuer + "/protocol/openid-connect/userinfo",
                "jwks_uri": issuer + "/protocol/openid-connect/certs",
                "grant_types_supported": ["client_credentials"],
            })
        if path.endswith("/protocol/openid-connect/certs"):
            return self.reply(200, {"keys": []})
        return self.reply(404, {"error": "not found"})

    def do_POST(self):
        path = urllib.parse.urlsplit(self.path).path
        raw = self.body()
        if path.endswith("/protocol/openid-connect/token"):
            form = urllib.parse.parse_qs(raw.decode())
            if form.get("grant_type", [""])[0] != "client_credentials" or not form.get("client_id"):
                return self.reply(400, {"error": "unsupported_grant_type"})
            token = secrets.token_urlsafe(24)
            TOKENS.add(token)
            return self.reply(200, {"access_token": token, "token_type": "Bearer", "expires_in": 3600,
                                    "refresh_expires_in": 0, "scope": "openid profile email"})
        if path.endswith("/protocol/openid-connect/userinfo"):
            return self.reply(200, {"sub": "local"}) if self.authorized() else self.reply(401, {"error": "invalid_token"})
        if not self.authorized():
            return self.reply(401, {"error": "missing or unknown bearer token"})
        try:
            request = json.loads(raw or b"null")
        except ValueError:
            return self.reply(400, {"error": "body is not JSON"})
        if path == FINDER:
            types = request.get("types", []) if isinstance(request, dict) else []
            endpoints = [{"type": "bpn", "description": "EDC discovery (local mock)", "endpointAddress": BASE + EDC_DISCOVERY,
                          "documentation": "", "resourceId": "local-edc-discovery"}] if "bpn" in types else []
            return self.reply(200, {"endpoints": endpoints})
        if path == EDC_DISCOVERY:
            bpns = request if isinstance(request, list) else []
            return self.reply(200, [{"bpn": bpn, "connectorEndpoint": [CONNECTORS[bpn]]} for bpn in bpns if bpn in CONNECTORS])
        return self.reply(404, {"error": "not found"})


if __name__ == "__main__":
    print(f"discovery-mock listening on :{PORT}, connectors {CONNECTORS}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
