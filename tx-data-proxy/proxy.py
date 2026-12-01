"""
tx-data-proxy: the data endpoint behind siglet for pull transfers in the local Tractus-X EDC 1.0 stack.

EDC 1.0 ships no data plane. siglet answers the control plane's Data Plane Signaling and issues the access token
of a pull transfer, but it does not serve data. This proxy does, the way the Tractus-X data plane's public API did:

  1. the consumer calls  http://tx-data-proxy:8080/<side>/<path>?<query>  with the access token in Authorization
  2. the token is verified by the side's siglet (POST /tokens/verify: signature, expiry and revocation)
  3. the token's datasetId claim names the asset; its HttpData data address is read from the provider's
     Management API (v4)
  4. the request is forwarded to the asset's baseUrl, with path, query, method and body (proxyPath,
     proxyQueryParams, proxyMethod and proxyBody are honoured when the asset sets them to "false"), the asset's own
     path, queryParams, authKey/authCode and header:* / additionalHeader:* properties
  5. like the Tractus-X data plane, it adds Edc-Contract-Agreement-Id (the token's agreementId) and Edc-Bpn, the
     consumer's BPN. The Digital Twin Registry decides on that header which twins a partner may see. EDC 1.0's Data
     Plane Signaling passes no BPN to the data plane, so the proxy maps the token's counterPartyId (the consumer's
     DID) to a BPN with BPN_BY_DID ("<did>=<bpn>,<did>=<bpn>")

It also is the data plane of push transfers (HttpData-PUSH), which siglet does not move: under /signaling/<side> it
answers Data Plane Signaling. On the consumer it returns, on prepare, the destination the client named in its
transfer request; on the provider it reads the asset's source on start, posts it to the destination and reports
completed (or errored) on the control plane's signaling API.

Local test stack only: no TLS, the management API key comes from the environment.
"""
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

EDC = "https://w3id.org/edc/v0.0.1/ns/"
PORT = int(os.environ.get("PORT", "8080"))
CACHE_SECONDS = 30
_cache = {}
HEADER_PROPERTY = re.compile(r"(?:^|[:/])(?:additionalHeader|header):(.+)$")
BPN_BY_DID = dict(pair.split("=", 1) for pair in os.environ.get("BPN_BY_DID", "").split(",") if "=" in pair)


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
        "signaling": os.environ.get(f"{prefix}_SIGNALING_URL"),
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


def source_request(address, base_url, rest="", query="", method=None, body=None, content_type=None, claims=None):
    """The request to the asset's backend: the HttpData data address plus what the caller may add to it."""
    def enabled(flag):
        return str(prop(address, flag)).lower() != "false"

    target = base_url.rstrip("/")
    own_path = prop(address, "path")
    if own_path:
        target += "/" + str(own_path).lstrip("/")
    if rest and enabled("proxyPath"):
        target += "/" + rest
    own_query = prop(address, "queryParams")
    if own_query:
        target += ("&" if "?" in target else "?") + str(own_query)
    if query and enabled("proxyQueryParams"):
        target += ("&" if "?" in target else "?") + query
    method = method if method and enabled("proxyMethod") else (prop(address, "method") or "GET")
    headers = {}
    if body is not None and enabled("proxyBody"):
        headers["content-type"] = content_type or "application/octet-stream"
    else:
        body = None
    headers.update(address_headers(address))
    claims = claims or {}
    if claims.get("agreementId"):
        headers["Edc-Contract-Agreement-Id"] = claims["agreementId"]
    bpn = BPN_BY_DID.get(claims.get("counterPartyId") or "")
    if bpn:
        headers["Edc-Bpn"] = bpn
    return target, method, headers, body


def address_headers(address):
    """header:* / additionalHeader:* properties and authKey/authCode of an HttpData data address."""
    headers = {}
    for key, value in (address or {}).items():
        match = HEADER_PROPERTY.search(key)
        if match and isinstance(value, (str, int)):
            headers[match.group(1)] = str(value)
    auth_key, auth_code = prop(address or {}, "authKey"), prop(address or {}, "authCode")
    if auth_key and auth_code:
        headers[auth_key] = auth_code
    return headers


def metadata_destination(metadata):
    """The dataDestination property of a data flow's metadata (full IRI or short key; JSON text or object)."""
    for key, value in metadata.items():
        if key == "dataDestination" or key.endswith("/dataDestination") or key.endswith(":dataDestination"):
            if isinstance(value, list) and value:
                value = value[0]
            if isinstance(value, dict) and "@value" in value:
                value = value["@value"]
            if isinstance(value, str):
                try:
                    value = json.loads(value)
                except ValueError:
                    return None
            return value if isinstance(value, dict) else None
    return None


def to_dsp_address(address):
    """An EDC data address (JSON-LD, any form) as a signaling DataAddress: endpoint plus endpoint properties."""
    props = {}
    for key, value in address.items():
        if key in ("@type", "@context", "@id"):
            continue
        name = key.rsplit("/", 1)[-1]
        name = name[4:] if name.startswith("edc:") else name
        props[name] = prop(address, name) if not isinstance(value, (str, int, bool)) else value
    endpoint = props.pop("baseUrl", None) or props.pop("endpoint", None)
    endpoint_type = props.pop("type", None) or "HttpData"
    return {
        "@type": "DataAddress",
        "endpointType": endpoint_type,
        "endpoint": endpoint,
        "endpointProperties": [{"@type": "EndpointProperty", "name": k, "value": str(v)} for k, v in props.items()],
    }


def from_dsp_address(address):
    """A signaling DataAddress as a flat HttpData data address (baseUrl + properties)."""
    flat = {"baseUrl": address.get("endpoint")}
    for item in address.get("endpointProperties") or []:
        if isinstance(item, dict) and item.get("name"):
            flat[item["name"]] = item.get("value")
    if not flat["baseUrl"]:
        flat["baseUrl"] = flat.get("baseUrl") or flat.pop("endpoint", None)
    return flat


def signal(cfg, flow_id, event, body=None):
    url = f"{cfg['signaling']}/transfers/{urllib.parse.quote(flow_id, safe='')}/dataflow/{event}"
    try:
        http_json("POST", url, body or {})
    except urllib.error.HTTPError as e:
        sys.stderr.write(f"tx-data-proxy push {flow_id}: {event} refused by the control plane ({e.code}: {e.read()[:300]})\n")


def push(cfg, message):
    flow_id = message.get("dataFlowId") or message.get("processId")
    try:
        address = data_address(cfg, message["datasetId"])
        target, method, headers, _ = source_request(address, prop(address, "baseUrl"), claims=message)
        with urllib.request.urlopen(urllib.request.Request(target, method=method, headers=headers), timeout=30) as resp:
            payload, content_type = resp.read(), resp.headers.get("content-type", "application/octet-stream")
        destination = from_dsp_address(message.get("dataAddress") or {})
        out_headers = {"content-type": content_type, **address_headers(destination)}
        out_method = (prop(destination, "method") or "POST").upper()
        dest_url = destination["baseUrl"].rstrip("/") + ("/" + str(prop(destination, "path")).lstrip("/") if prop(destination, "path") else "")
        with urllib.request.urlopen(urllib.request.Request(dest_url, data=payload, method=out_method, headers=out_headers), timeout=30) as resp:
            sys.stderr.write(f"tx-data-proxy push {flow_id}: {len(payload)} bytes to {dest_url} -> {resp.status}\n")
        signal(cfg, flow_id, "completed")
    except Exception as e:  # report every failure to the control plane, which terminates the transfer
        sys.stderr.write(f"tx-data-proxy push {flow_id} failed: {e}\n")
        signal(cfg, flow_id, "errored", {"state": "TERMINATED", "error": str(e)})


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
        if url.path.startswith("/signaling/"):
            return self.handle_signaling(url.path[len("/signaling/"):])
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

        length = int(self.headers.get("content-length") or 0)
        body = self.rfile.read(length) if length else None
        target, method, headers, body = source_request(
            address, base_url, rest, url.query, self.command, body, self.headers.get("content-type"), claims)
        req = urllib.request.Request(target, data=body, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                # like the Tractus-X data plane: a backend answer in the 2xx range is delivered as 200
                return self.reply(200, resp.read(), resp.headers.get("content-type", "application/octet-stream"))
        except urllib.error.HTTPError as e:
            return self.reply(e.code, e.read(), e.headers.get("content-type", "text/plain"))
        except urllib.error.URLError as e:
            return self.reply(502, {"error": f"backend not reachable: {e.reason}"})


    # --- push transfers: a minimal data plane for HttpData-PUSH over Data Plane Signaling -------------------------
    # The control plane calls <endpoint>/prepare, <endpoint>/start and <endpoint>/<flow id>/<event>; the data plane
    # reports back on the control plane's signaling API (/transfers/<id>/dataflow/completed | errored).

    def handle_signaling(self, path):
        side, _, rest = path.partition("/")
        cfg = side_config(side)
        if cfg is None or self.command != "POST":
            return self.reply(404, {"error": "unknown signaling endpoint"})
        length = int(self.headers.get("content-length") or 0)
        raw = self.rfile.read(length) if length else b""
        message = json.loads(raw) if raw else {}
        sys.stderr.write(f"tx-data-proxy signaling {side} {rest}: flow {message.get('dataFlowId')}, "
                         f"metadata {json.dumps(message.get('metadata'))[:400]}, address {json.dumps(message.get('dataAddress'))[:400]}\n")
        if rest == "prepare":
            return self.prepare(cfg, message)
        if rest == "start":
            return self.start(side, cfg, message)
        return self.reply(200, {})

    def prepare(self, cfg, message):
        """Consumer side: deliver to the destination the client named in its transfer request.

        EDC 1.0 keeps no dataDestination of a v4 transfer request, but it hands the request's dataplaneMetadata to
        the data plane: the destination travels there as property `dataDestination` (an HttpData data address, as
        JSON text or object). As a fallback the transfer process is read from the Management API.
        """
        destination = metadata_destination(message.get("metadata") or {})
        if not destination:
            flow_id = message.get("dataFlowId") or message.get("processId")
            try:
                process = http_json("GET", f"{cfg['management']}/v4/transferprocesses/{urllib.parse.quote(flow_id, safe='')}",
                                    headers={"x-api-key": cfg["api_key"]})
                destination = process.get("dataDestination") or {}
            except urllib.error.HTTPError:
                destination = {}
        if not destination:
            return self.reply(400, {"error": "a push transfer needs a destination: dataplaneMetadata property dataDestination"})
        return self.reply(200, {"state": "PREPARED", "dataAddress": to_dsp_address(destination)})

    def start(self, side, cfg, message):
        """Provider side: accept, then read the asset's source and deliver it to the destination."""
        threading.Thread(target=push, args=(cfg, message), daemon=True).start()
        return self.reply(200, {"state": "STARTED"})

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = handle_any


if __name__ == "__main__":
    print(f"tx-data-proxy listening on :{PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
