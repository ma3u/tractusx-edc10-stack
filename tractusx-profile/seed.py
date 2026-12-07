#!/usr/bin/env python3
"""Seed the policy half of the Tractus-X profile into an EDC 1.0 control plane, through Management API v5.

  seed.py apply   upsert every expression of policies/cx-policy.json as CEL expression "cx-<term>"
  seed.py test    run policies/cx-policy.tests.json against the expressions (POST /v5/celexpressions/test)

Environment: MGMT_URL (e.g. http://localhost:49181/api/mgmt) and MGMT_TOKEN (a JWT with scope management-api:admin).
Idempotent: an expression that exists is replaced, other expressions on the same left operands are removed. CEL expressions have no configuration loader upstream, so this runs
as a job or init step next to the runtime.
"""
import json, os, sys, urllib.error, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CTX = ["https://w3id.org/edc/connector/management/v2"]


def call(method, path, body=None):
    req = urllib.request.Request(os.environ["MGMT_URL"] + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"authorization": "Bearer " + os.environ["MGMT_TOKEN"], "content-type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, raw.decode(errors="replace")


def load_set():
    with open(os.path.join(HERE, "policies", "cx-policy.json")) as f:
        s = json.load(f)
    return s["namespace"], s["expressions"]


def body(ns, e):
    b = {"@context": CTX, "@type": "CelExpression", "@id": "cx-" + e["term"], "leftOperand": ns + e["term"],
         "expression": e["expression"], "supportedOperators": e["supportedOperators"], "description": e["description"]}
    if e.get("scopes"):
        b["scopes"] = e["scopes"]
    return b


def apply():
    ns, exprs = load_set()
    failed = 0
    for e in exprs:
        b, eid = body(ns, e), "cx-" + e["term"]
        code, res = call("GET", "/v5/celexpressions/" + eid)
        code, res = call("PUT", "/v5/celexpressions/" + eid, b) if code == 200 else call("POST", "/v5/celexpressions", b)
        ok = code in (200, 204)
        failed += not ok
        print("  %s %-34s %s" % ("✓" if ok else "✗", e["term"], "" if ok else "HTTP %s %s" % (code, str(res)[:300])))
    # the profile owns its left operands: other expressions bound to them (seeded by hand, older ids) would be
    # evaluated as well, so they go
    wanted = {ns + e["term"]: "cx-" + e["term"] for e in exprs}
    code, existing = call("POST", "/v5/celexpressions/request", {"@context": CTX, "@type": "QuerySpec", "limit": 10000})
    for x in existing if code == 200 else []:
        if x.get("leftOperand") in wanted and x.get("@id") != wanted[x["leftOperand"]]:
            code, res = call("DELETE", "/v5/celexpressions/" + x["@id"])
            print("  - removed %s (%s): HTTP %s" % (x["@id"], x["leftOperand"].rsplit("/", 1)[-1], code))
    print("%d of %d expressions seeded" % (len(exprs) - failed, len(exprs)))
    return failed == 0


def test():
    ns, exprs = load_set()
    by_term = {e["term"]: e for e in exprs}
    with open(os.path.join(HERE, "policies", "cx-policy.tests.json")) as f:
        cases = json.load(f)
    fixtures, failed = cases.get("fixtures", {}), 0

    def resolve(v):  # "$name" refers to a fixture
        if isinstance(v, str) and v.startswith("$"):
            return resolve(fixtures[v[1:]])
        if isinstance(v, dict):
            return {k: resolve(x) for k, x in v.items()}
        if isinstance(v, list):
            return [resolve(x) for x in v]
        return v

    for c in cases["cases"]:
        e = by_term[c["term"]]
        # the test endpoint's schema takes the right operand as a string only: lists go comma separated (the form
        # Tractus-X EDC also accepts), numbers as their string. The list form itself is covered by the stack's gate.
        ro = c["rightOperand"]
        ro = ",".join(ro) if isinstance(ro, list) else str(ro)
        req = {"@context": CTX, "@type": "CelExpressionTestRequest", "leftOperand": ns + c["term"], "expression": e["expression"],
               "operator": c["operator"], "rightOperand": ro, "params": resolve(c.get("ctx", {}))}
        code, res = call("POST", "/v5/celexpressions/test", req)
        result = res.get("evaluationResult") if isinstance(res, dict) else None
        ok = code == 200 and result is c["expect"]
        failed += not ok
        print("  %s %-34s %-10s %-40s expect %-5s got %s" % ("✓" if ok else "✗", c["term"], c["operator"], json.dumps(c["rightOperand"])[:40],
                                                            c["expect"], result if code == 200 else "HTTP %s %s" % (code, str(res)[:200])))
    print("%d of %d policy cases pass" % (len(cases["cases"]) - failed, len(cases["cases"])))
    return failed == 0


if __name__ == "__main__":
    sys.exit(0 if {"apply": apply, "test": test}[sys.argv[1] if len(sys.argv) > 1 else "apply"]() else 1)
