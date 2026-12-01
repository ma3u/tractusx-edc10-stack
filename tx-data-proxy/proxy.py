"""
tx-data-proxy: the data endpoint behind siglet for pull transfers in the local Tractus-X EDC 1.0 stack.

EDC 1.0 ships no data plane. siglet answers the control plane's Data Plane Signaling and issues the access token
of a pull transfer, but it does not serve data. This proxy does, the way the Tractus-X data plane's public API did:

  1. the consumer calls  http://tx-data-proxy:8080/<side>/<path>?<query>  with the access token in Authorization
  2. the token is verified by the side's siglet (POST /tokens/verify: signature, expiry and revocation)
  3. the token's datasetId claim names the asset; its HttpData data address is read from the provider's
     Management API (v4)
  4. the request is forwarded to the asset's baseUrl, with path, query, method and body (proxyPath,
     proxyQueryParams, proxyMethod and proxyBody are honoured when the asset sets them to "false")

Local test stack only: no TLS, the management API key comes from the environment.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

EDC = "https://w3id.org/edc/v0.0.1/ns/"
PORT = int(os.environ.get("PORT", "8080"))
CACHE_SECONDS = 30
_cache = {}


def side_config(side):
    prefix = side.upper()
    siglet = os.environ.get(f"{prefix}_SIGLET_URL")
    if not siglet:
        return None
    return {
        "siglet": siglet,
        "audience": os.environ.get(f"{prefix}_DID"),
        "management": os.environ[f"{prefix}_MANAGEMENT_URL"],
        "api_key": os.environ[f"{prefix}_API_KEY"],
    }


def http_json(method, url, body=None, headers=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"content-type": "application/json", **(headers or {})})
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read() or b"null")


def prop(obj, name):
    """Read a property of a JSON-LD object, compacted (name, edc:name) or expanded (full IRI)."""
    for key in (name, "edc:" + name, EDC + name):
        if key in obj:
            value = obj[key]
            if isinstance(value, list):
                value = value[0] if value else None
            if isinstance(value, dict):
                value = value.get("@value", value.get("@id"))
            return value
    return None


def data_address(cfg, asset_id):
    hit = _cache.get(asset_id)
    if hit and hit[0] > time.time():
        return hit[1]
    asset = http_json("GET", f"{cfg['management']}/v4/assets/{urllib.parse.quote(asset_id, safe='')}",
                      headers={"x-api-key": cfg["api_key"]})
    address = asset.get("dataAddress") or asset.get("edc:dataAddress") or asset.get(EDC + "dataAddress")
    if isinstance(address, list):
        address = address[0]
    _cache[asset_id] = (time.time() + CACHE_SECONDS, address)
    return address


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("tx-data-proxy %s\n" % (fmt % args))

    def reply(self, status, body, content_type="application/json"):
        payload = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", content_type)
        self.send_header("content-length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def handle_any(self):
        url = urllib.parse.urlsplit(self.path)
        if url.path == "/health":
            return self.reply(200, {"status": "UP"})
        parts = url.path.lstrip("/").split("/", 1)
        cfg = side_config(parts[0]) if parts and parts[0] else None
        if cfg is None:
            return self.reply(404, {"error": "unknown data endpoint"})
        rest = parts[1] if len(parts) > 1 else ""

        token = (self.headers.get("Authorization") or "").strip()
        if token.lower().startswith("bearer "):
            token = token[7:].strip()
        if not token:
            return self.reply(401, {"error": "missing access token"})

        verify = {"token": token}
        if cfg["audience"]:
            verify["audience"] = cfg["audience"]
        try:
            claims = http_json("POST", f"{cfg['siglet']}/tokens/verify", verify)
        except urllib.error.HTTPError as e:
            return self.reply(401 if e.code in (400, 401, 403) else 502, {"error": f"token rejected by siglet ({e.code})"})
        except urllib.error.URLError as e:
            return self.reply(502, {"error": f"siglet not reachable: {e.reason}"})

        asset_id = claims.get("datasetId")
        if not asset_id:
            return self.reply(403, {"error": "token names no dataset"})
        try:
            address = data_address(cfg, asset_id)
        except urllib.error.HTTPError as e:
            return self.reply(404 if e.code == 404 else 502, {"error": f"asset {asset_id} not readable ({e.code})"})
        base_url = prop(address or {}, "baseUrl")
        if not base_url:
            return self.reply(502, {"error": f"asset {asset_id} has no HttpData baseUrl"})

        def enabled(flag):
            return str(prop(address, flag)).lower() != "false"

        target = base_url.rstrip("/") + ("/" + rest if rest and enabled("proxyPath") else "")
        if url.query and enabled("proxyQueryParams"):
            target += ("&" if "?" in target else "?") + url.query
        method = self.command if enabled("proxyMethod") else "GET"
        length = int(self.headers.get("content-length") or 0)
        body = self.rfile.read(length) if length else None
        headers = {}
        if body is not None and enabled("proxyBody"):
            headers["content-type"] = self.headers.get("content-type", "application/octet-stream")
        else:
            body = None

        req = urllib.request.Request(target, data=body, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return self.reply(resp.status, resp.read(), resp.headers.get("content-type", "application/octet-stream"))
        except urllib.error.HTTPError as e:
            return self.reply(e.code, e.read(), e.headers.get("content-type", "text/plain"))
        except urllib.error.URLError as e:
            return self.reply(502, {"error": f"backend not reachable: {e.reason}"})

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = handle_any


if __name__ == "__main__":
    print(f"tx-data-proxy listening on :{PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
