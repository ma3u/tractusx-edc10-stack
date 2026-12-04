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
uniqueid-inbox: the receiver's backend for Industry Core Unique ID Push notifications, for the local EDC 1.0 stack.
Standard library only.

The Industry Core KIT (Unique ID Push, API 2.0.0 / 2.1.0) has the receiver offer an EDC asset that points at an HTTP
endpoint; the sender negotiates for it and POSTs the notification through the receiver's data plane. This service is
that endpoint, one inbox per receiving business partner:

    POST /<receiver BPN>/uniqueidpush/connect-to-parent   (the customer receives it from its supplier)
    POST /<receiver BPN>/uniqueidpush/connect-to-child    (the supplier receives it from its customer)

It answers as the OpenAPI specifies:

    201  received and stored
    400  not JSON, a required field missing, a context that does not belong to this endpoint, an item without its ids
    403  the sender is not who the header says: Edc-Bpn (set by the receiver's data plane from the contract's
         counterparty, never by the client) is missing or differs from header.senderBpn
    405  a method other than POST
    409  a notification with this messageId was received already
    422  syntactically correct, but not for this receiver: header.receiverBpn is not the inbox's BPN

What it received can be read back, as the receiver's own application would, on its host port:

    GET /<receiver BPN>/uniqueidpush/received                 every notification, newest first
    GET /<receiver BPN>/uniqueidpush/received?messageId=<id>   one, with the Edc-Bpn and the agreement it came with

Local test stack only: kept in memory, no TLS, no authentication of its own (it is reachable only through the
receiver's data plane on the stack's network, and on 127.0.0.1 for the tests).
"""
import json
import os
import re
import threading
import urllib.parse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("PORT", "8080"))
KEEP = 1000
ROUTE = re.compile(r"^/(BPNL[0-9A-Z]{12})/uniqueidpush/(connect-to-parent|connect-to-child|received)/?$")
CONTEXT = {"connect-to-parent": "IndustryCore-UniqueIDPush-ConnectToParent:",
           "connect-to-child": "IndustryCore-UniqueIDPush-ConnectToChild:"}
HEADER_FIELDS = ("messageId", "context", "sentDateTime", "senderBpn", "receiverBpn", "version")
INSTANCE_IDS = ("partInstanceId", "batchId", "jisNumber")

_lock = threading.Lock()
_inbox = {}  # receiver BPN -> list of entries, oldest first


def problems(kind, note):
    """What makes a notification malformed (400), as a list of messages; empty when it is well formed."""
    if not isinstance(note, dict):
        return ["the body is not a JSON object"]
    header, content = note.get("header"), note.get("content")
    if not isinstance(header, dict) or not isinstance(content, dict):
        return ["header and content are required"]
    out = [f"header.{f} is required" for f in HEADER_FIELDS if not isinstance(header.get(f), str) or not header.get(f)]
    if isinstance(header.get("context"), str) and not header["context"].startswith(CONTEXT[kind]):
        out.append(f"header.context must start with {CONTEXT[kind]}")
    if content.get("digitalTwinType") not in ("PartType", "PartInstance"):
        out.append("content.digitalTwinType must be PartType or PartInstance")
    items = content.get("listOfItems")
    if not isinstance(items, list) or not items:
        return out + ["content.listOfItems must be a non-empty list"]
    for i, item in enumerate(items):
        if not isinstance(item, dict) or not item.get("catenaXId"):
            out.append(f"listOfItems[{i}].catenaXId is required")
            continue
        if kind == "connect-to-parent":
            out += [f"listOfItems[{i}].{f} is required" for f in ("manufacturerId", "manufacturerPartId") if not item.get(f)]
            if content.get("digitalTwinType") == "PartInstance" and not any(item.get(f) for f in INSTANCE_IDS):
                out.append(f"listOfItems[{i}] needs one of {', '.join(INSTANCE_IDS)}")
        else:
            parents = item.get("parentItems")
            if not isinstance(parents, list) or not parents:
                out.append(f"listOfItems[{i}].parentItems must be a non-empty list")
                continue
            for j, p in enumerate(parents):
                missing = [f for f in ("catenaXId", "businessPartner", "createdOn") if not isinstance(p, dict) or not p.get(f)]
                out += [f"listOfItems[{i}].parentItems[{j}].{f} is required" for f in missing]
    return out


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        print("%s %s" % (self.address_string(), fmt % args), flush=True)

    def reply(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def route(self):
        url = urllib.parse.urlsplit(self.path)
        if url.path == "/health":
            return None, None, url
        m = ROUTE.match(url.path)
        return (m.group(1), m.group(2), url) if m else (None, "", url)

    def do_GET(self):
        bpn, kind, url = self.route()
        if kind is None:
            return self.reply(200, {"status": "UP"})
        if kind != "received":
            return self.reply(405 if kind else 404, {"error": "POST only" if kind else "unknown path"})
        wanted = urllib.parse.parse_qs(url.query).get("messageId", [None])[0]
        with _lock:
            entries = list(reversed(_inbox.get(bpn, [])))
        if wanted is None:
            return self.reply(200, entries)
        hit = [e for e in entries if e["messageId"] == wanted]
        return self.reply(200, hit[0]) if hit else self.reply(404, {"error": f"no notification {wanted} for {bpn}"})

    def do_POST(self):
        bpn, kind, _ = self.route()
        if kind in (None, "") or kind == "received":
            return self.reply(405 if kind == "received" else 404, {"error": "unknown endpoint"})
        length = int(self.headers.get("content-length") or 0)
        raw = self.rfile.read(length) if length else b""
        try:
            note = json.loads(raw or b"null")
        except ValueError:
            return self.reply(400, {"error": "the body is not JSON"})
        bad = problems(kind, note)
        if bad:
            return self.reply(400, {"error": "malformed notification", "problems": bad})
        header = note["header"]
        sender = self.headers.get("Edc-Bpn")
        if not sender or sender != header["senderBpn"]:
            return self.reply(403, {"error": f"header.senderBpn {header['senderBpn']} is not the sender the data plane "
                                             f"names (Edc-Bpn: {sender or 'none'})"})
        if header["receiverBpn"] != bpn:
            return self.reply(422, {"error": f"header.receiverBpn {header['receiverBpn']} is not this inbox ({bpn})"})
        with _lock:
            box = _inbox.setdefault(bpn, [])
            if any(e["messageId"] == header["messageId"] for e in box):
                return self.reply(409, {"error": f"messageId {header['messageId']} was received already"})
            box.append({"messageId": header["messageId"], "kind": kind,
                        "receivedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                        "edcBpn": sender, "agreementId": self.headers.get("Edc-Contract-Agreement-Id"),
                        "notification": note})
            del box[:-KEEP]
        return self.reply(201, {"received": header["messageId"]})

    do_PUT = do_PATCH = do_DELETE = lambda self: self.reply(405, {"error": "POST only"})


if __name__ == "__main__":
    print(f"uniqueid-inbox on :{PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
