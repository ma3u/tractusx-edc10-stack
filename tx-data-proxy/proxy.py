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
completed (or errored) on the control plane's signaling API. It keeps each data flow's state, answers
GET <id>/status, and accepts the paths of the specification (<base>/dataflows/start, <base>/dataflows/<id>/terminate)
as well as the shorter ones the connectors were registered with (<base>/start).

DPS_TCK_SENTINELS=true is for the Data Plane Signaling TCK only (./dps-tck.sh runs a second instance with it): the
TCK cannot make a data plane go asynchronous or finish a transfer, so it names sentinel agreements, as the
upstream data plane SDK's TCK test does. "async" answers 202 and calls back prepared or started; "complete" calls
back completed; any other flow stays STARTED, so that suspend, resume and terminate can be tested on it. In this
mode nothing is pushed: the TCK checks the signaling, ./e2e.sh the delivery.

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
TCK_SENTINELS = os.environ.get("DPS_TCK_SENTINELS", "").lower() == "true"
FLOWS = {}  # data flow id -> {"state", "side", "address"}; push flows only, in memory
FLOWS_LOCK = threading.Lock()
EVENTS = {"suspend": "SUSPENDED", "resume": "STARTED", "terminate": "TERMINATED", "started": "STARTED",
          "completed": "COMPLETED"}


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
        "destination": os.environ.get(f"{prefix}_DEFAULT_DESTINATION"),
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
    dsp = {"@type": "DataAddress", "endpointType": endpoint_type, "endpoint": endpoint}
    if props:  # the DSP schema allows no empty endpointProperties
        dsp["endpointProperties"] = [{"@type": "EndpointProperty", "name": k, "value": str(v)} for k, v in props.items()]
    return dsp


def from_dsp_address(address):
    """A signaling DataAddress as a flat HttpData data address (baseUrl + properties)."""
    flat = {"baseUrl": address.get("endpoint")}
    for item in address.get("endpointProperties") or []:
        if isinstance(item, dict) and item.get("name"):
            flat[item["name"]] = item.get("value")
    if not flat["baseUrl"]:
        flat["baseUrl"] = flat.get("baseUrl") or flat.pop("endpoint", None)
    return flat


def flow_state(flow_id, state=None, **fields):
    """Read a data flow's state, or set it (and other fields) when state is given. None if the flow is unknown."""
    with FLOWS_LOCK:
        flow = FLOWS.get(flow_id)
        if state is not None:
            flow = FLOWS.setdefault(flow_id, {})
            flow["state"] = state
            flow.update(fields)
        return dict(flow) if flow else None


def status(flow_id, state, address=None, error=None):
    """A DataFlowStatusMessage (Data Plane Signaling): the answer to prepare and start, and the callbacks' body."""
    message = {"messageId": f"urn:uuid:{os.urandom(16).hex()}", "dataFlowId": flow_id, "state": state}
    if address:
        message["dataAddress"] = address
    if error:
        message["error"] = error
    return message


def signal(cfg, flow_id, event, body=None):
    """Call back the control plane. A small push is done before the control plane has finished starting the transfer:
    it then answers 409 (the transfer process is still leased), so a 409 is tried again for a few seconds."""
    url = f"{cfg['signaling']}/transfers/{urllib.parse.quote(flow_id, safe='')}/dataflow/{event}"
    for attempt in range(10):
        try:
            http_json("POST", url, body or status(flow_id, event.upper()))
            return
        except urllib.error.HTTPError as e:
            if e.code == 409 and attempt < 9:
                time.sleep(0.5)
                continue
            sys.stderr.write(f"tx-data-proxy push {flow_id}: {event} refused by the control plane ({e.code}: {e.read()[:300]})\n")
            return
        except urllib.error.URLError as e:
            sys.stderr.write(f"tx-data-proxy push {flow_id}: {event} not delivered ({e.reason})\n")
            return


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
        if (flow_state(flow_id) or {}).get("state") in ("SUSPENDED", "TERMINATED"):
            return  # suspended or terminated while the data was on its way: nothing to report
        flow_state(flow_id, "COMPLETED")
        signal(cfg, flow_id, "completed")
    except Exception as e:  # report every failure to the control plane, which terminates the transfer
        sys.stderr.write(f"tx-data-proxy push {flow_id} failed: {e}\n")
        flow_state(flow_id, "TERMINATED")
        signal(cfg, flow_id, "errored", status(flow_id, "TERMINATED", error=str(e)))


def later(seconds, action, *args):
    timer = threading.Timer(seconds, action, args)
    timer.daemon = True
    timer.start()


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
    # The control plane calls <base>/dataflows/prepare, <base>/dataflows/start, <base>/dataflows/<id>/<event> and
    # GET <base>/dataflows/<id>/status (the connectors were registered with <base> = /signaling/<side>/dataflows
    # left out, so /signaling/<side>/start works too); the data plane reports back on the control plane's signaling
    # API (/transfers/<id>/dataflow/prepared | started | completed | errored).

    def handle_signaling(self, path):
        side, _, rest = path.partition("/")
        cfg = side_config(side)
        if cfg is None:
            return self.reply(404, {"error": "unknown signaling endpoint"})
        rest = rest[len("dataflows/"):] if rest.startswith("dataflows/") else rest
        flow_id, _, event = rest.rpartition("/")
        if self.command == "GET" and event == "status" and flow_id:
            flow = flow_state(flow_id)
            if flow is None:
                return self.reply(404, {"error": f"unknown data flow {flow_id}"})
            return self.reply(200, {"dataFlowId": flow_id, "state": flow["state"]})
        if self.command != "POST":
            return self.reply(404, {"error": "unknown signaling endpoint"})
        length = int(self.headers.get("content-length") or 0)
        raw = self.rfile.read(length) if length else b""
        message = json.loads(raw) if raw else {}
        sys.stderr.write(f"tx-data-proxy signaling {side} {rest}: flow {message.get('dataFlowId')}, "
                         f"metadata {json.dumps(message.get('metadata'))[:400]}, address {json.dumps(message.get('dataAddress'))[:400]}\n")
        if rest == "prepare":
            return self.prepare(cfg, message)
        if rest == "start":
            return self.start(cfg, message)
        if flow_id and event in EVENTS:
            return self.event(flow_id, event)
        return self.reply(404, {"error": "unknown signaling endpoint"})

    def event(self, flow_id, event):
        """suspend, resume, terminate and the started and completed notifications of the control plane."""
        flow = flow_state(flow_id)
        if flow is None:
            # a flow this proxy does not know (it restarted, or only siglet served it): nothing to stop
            return self.reply(200, status(flow_id, EVENTS[event]))
        if flow["state"] in ("COMPLETED", "TERMINATED") and event != "terminate":
            return self.reply(409, {"error": f"data flow {flow_id} is {flow['state']}"})
        flow_state(flow_id, EVENTS[event])
        return self.reply(200, status(flow_id, EVENTS[event]))

    def prepare(self, cfg, message):
        """Consumer side: deliver to the destination the client named in its transfer request.

        EDC 1.0 keeps no dataDestination of a v4 transfer request, but it hands the request's dataplaneMetadata to
        the data plane: the destination travels there as property `dataDestination` (an HttpData data address, as
        JSON text or object). As a fallback the transfer process is read from the Management API, and then the
        side's <SIDE>_DEFAULT_DESTINATION.
        """
        flow_id = message.get("dataFlowId") or message.get("processId")
        destination = metadata_destination(message.get("metadata") or {})
        if not destination and cfg["management"]:
            try:
                process = http_json("GET", f"{cfg['management']}/v4/transferprocesses/{urllib.parse.quote(flow_id, safe='')}",
                                    headers={"x-api-key": cfg["api_key"]})
                destination = process.get("dataDestination") or {}
            except urllib.error.URLError:
                destination = {}
        if not destination and cfg["destination"]:
            destination = {"baseUrl": cfg["destination"]}
        if not destination:
            return self.reply(400, {"error": "a push transfer needs a destination: dataplaneMetadata property dataDestination"})
        address = to_dsp_address(destination)
        if TCK_SENTINELS and message.get("agreementId") == "async":
            flow_state(flow_id, "PREPARING")
            later(0.1, self.prepared, cfg, flow_id, address)
            return self.reply(202, status(flow_id, "PREPARING"))
        flow_state(flow_id, "PREPARED", address=address)
        return self.reply(200, status(flow_id, "PREPARED", address))

    @staticmethod
    def prepared(cfg, flow_id, address):
        flow_state(flow_id, "PREPARED", address=address)
        signal(cfg, flow_id, "prepared", status(flow_id, "PREPARED", address))

    def start(self, cfg, message):
        """Provider side: accept, then read the asset's source and deliver it to the destination."""
        flow_id = message.get("dataFlowId") or message.get("processId")
        agreement = message.get("agreementId")
        if TCK_SENTINELS and agreement == "async":
            flow_state(flow_id, "STARTING")
            later(0.1, self.started_async, cfg, flow_id)
            return self.reply(202, status(flow_id, "STARTING"))
        flow_state(flow_id, "STARTED")
        if not TCK_SENTINELS:
            threading.Thread(target=push, args=(cfg, message), daemon=True).start()
        elif agreement == "complete":
            later(0.25, self.completed, cfg, flow_id)
        return self.reply(200, status(flow_id, "STARTED"))

    @staticmethod
    def completed(cfg, flow_id):
        flow_state(flow_id, "COMPLETED")
        signal(cfg, flow_id, "completed")

    @staticmethod
    def started_async(cfg, flow_id):
        flow_state(flow_id, "STARTED")
        signal(cfg, flow_id, "started", status(flow_id, "STARTED"))

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = handle_any


if __name__ == "__main__":
    print(f"tx-data-proxy listening on :{PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
