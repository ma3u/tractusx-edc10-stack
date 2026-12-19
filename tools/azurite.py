#!/usr/bin/env python3
#
#  Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/
#  Copyright (c) 2026 Contributors to the Eclipse Foundation
#  Author: Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>
#
#  See the NOTICE file(s) distributed with this work for additional
#  information regarding copyright ownership.
#
#  This program and the accompanying materials are made available under the
#  terms of the Apache License, Version 2.0 which is available at
#  https://www.apache.org/licenses/LICENSE-2.0.
#
#  SPDX-License-Identifier: Apache-2.0
#
"""Minimal Blob client for the Azurite of the local stack (stdlib only, Shared Key auth with the published development
key of devstoreaccount1, not a secret).

    azurite.py mkcontainer <container>
    azurite.py put <container> <blob> <text> [content-type]
    azurite.py list <container> [prefix]          one blob name per line
    azurite.py get <container> <blob>             the content on stdout
"""
import base64, datetime, hashlib, hmac, os, sys, urllib.error, urllib.parse, urllib.request, xml.etree.ElementTree as ET

ACCOUNT = "devstoreaccount1"
KEY = "Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw=="
BASE = os.environ.get("AZURITE_URL", "http://127.0.0.1:10000") + "/" + ACCOUNT
VERSION = "2025-01-05"


def request(method, path, query=None, body=b"", headers=None):
    query = query or {}
    headers = dict(headers or {})
    headers["x-ms-date"] = datetime.datetime.now(datetime.timezone.utc).strftime("%a, %d %b %Y %H:%M:%S GMT")
    headers["x-ms-version"] = VERSION
    if method == "PUT":
        headers.setdefault("Content-Type", "application/octet-stream")  # urllib would add one that is not signed
    length = str(len(body)) if body else ""
    canonical_headers = "".join(f"{k}:{v}\n" for k, v in sorted((k.lower(), v) for k, v in headers.items() if k.lower().startswith("x-ms-")))
    # path-style (emulator) endpoints name the account in the path, so the canonical resource names it twice
    resource = f"/{ACCOUNT}/{ACCOUNT}{path}" + "".join(f"\n{k.lower()}:{v}" for k, v in sorted(query.items()))
    to_sign = "\n".join([method, "", "", length, "", headers.get("Content-Type", ""), "", "", "", "", "", ""]) + "\n" + canonical_headers + resource
    signature = base64.b64encode(hmac.new(base64.b64decode(KEY), to_sign.encode(), hashlib.sha256).digest()).decode()
    headers["Authorization"] = f"SharedKey {ACCOUNT}:{signature}"
    url = BASE + urllib.parse.quote(path) + ("?" + urllib.parse.urlencode(query) if query else "")
    req = urllib.request.Request(url, data=body if method in ("PUT", "POST") else None, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def main(argv):
    if len(argv) < 2:
        sys.exit(__doc__)
    cmd, container = argv[0], argv[1]
    if cmd == "mkcontainer":
        status, body = request("PUT", f"/{container}", {"restype": "container"})
        if status not in (201, 409):
            sys.exit(f"mkcontainer: HTTP {status} {body[:200]}")
    elif cmd == "put":
        blob, text = argv[2], argv[3]
        headers = {"x-ms-blob-type": "BlockBlob", "Content-Type": argv[4] if len(argv) > 4 else "application/octet-stream"}
        status, body = request("PUT", f"/{container}/{blob}", body=text.encode(), headers=headers)
        if status != 201:
            sys.exit(f"put: HTTP {status} {body[:200]}")
    elif cmd == "list":
        query = {"restype": "container", "comp": "list"}
        if len(argv) > 2:
            query["prefix"] = argv[2]
        status, body = request("GET", f"/{container}", query)
        if status == 404:
            return
        if status != 200:
            sys.exit(f"list: HTTP {status} {body[:200]}")
        for name in ET.fromstring(body).iter("Name"):
            print(name.text)
    elif cmd == "get":
        status, body = request("GET", f"/{container}/{argv[2]}")
        if status != 200:
            sys.exit(f"get: HTTP {status}")
        sys.stdout.write(body.decode())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
