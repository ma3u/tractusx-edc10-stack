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
Generates the BPMN 2.0 collaborations of the EDC 1.0 stack (with diagram interchange, so bpmn.io and Camunda Modeler
render them): onboarding.bpmn and ichub-data-exchange.bpmn. Each system is a pool; the steps run left to right in the
order they happen; a sequence flow links the consecutive steps of one pool, a message flow is a call between systems.

    python3 generate_bpmn.py        (writes both files next to this script)
"""
import os
from xml.sax.saxutils import escape

COL, TASK_W, TASK_H, POOL_H, LABEL_W, EVENT = 165, 130, 70, 120, 30, 36


def build(name, title, pools, steps, messages):
    """pools: [(id, label)]; steps: [(id, pool, label)] in time order; messages: [(from step, to step, label)]."""
    col = {sid: i for i, (sid, _, _) in enumerate(steps)}
    pool_of = {sid: p for sid, p, _ in steps}
    pool_y = {pid: 40 + i * (POOL_H + 30) for i, (pid, _) in enumerate(pools)}
    width = LABEL_W + 90 + len(steps) * COL + 90

    def task_box(sid):
        x = LABEL_W + 90 + col[sid] * COL + (COL - TASK_W) // 2
        y = pool_y[pool_of[sid]] + (POOL_H - TASK_H) // 2
        return x, y

    procs, shapes, edges = [], [], []
    for pid, label in pools:
        own = [s for s in steps if s[1] == pid]
        if not own:
            continue
        nodes, flows = [], []
        start, end = f"{pid}_start", f"{pid}_end"
        nodes.append(f'<bpmn:startEvent id="{start}" />')
        prev = start
        for sid, _, slabel in own:
            nodes.append(f'<bpmn:task id="{sid}" name="{escape(slabel)}" />')
            flows.append((prev, sid))
            prev = sid
        nodes.append(f'<bpmn:endEvent id="{end}" />')
        flows.append((prev, end))
        flow_xml = [f'<bpmn:sequenceFlow id="{pid}_f{i}" sourceRef="{a}" targetRef="{b}" />' for i, (a, b) in enumerate(flows)]
        procs.append(f'<bpmn:process id="{pid}_process" isExecutable="false">' + "".join(nodes + flow_xml) + "</bpmn:process>")

        y0 = pool_y[pid]
        shapes.append(f'<bpmndi:BPMNShape id="{pid}_di" bpmnElement="{pid}" isHorizontal="true">'
                      f'<dc:Bounds x="0" y="{y0}" width="{width}" height="{POOL_H}" /></bpmndi:BPMNShape>')
        ex_start = LABEL_W + 30
        first_x, _ = task_box(own[0][0])
        last_x, _ = task_box(own[-1][0])
        ex_end = last_x + TASK_W + 30
        ey = y0 + (POOL_H - EVENT) // 2
        shapes.append(f'<bpmndi:BPMNShape id="{start}_di" bpmnElement="{start}"><dc:Bounds x="{ex_start}" y="{ey}" width="{EVENT}" height="{EVENT}" /></bpmndi:BPMNShape>')
        shapes.append(f'<bpmndi:BPMNShape id="{end}_di" bpmnElement="{end}"><dc:Bounds x="{ex_end}" y="{ey}" width="{EVENT}" height="{EVENT}" /></bpmndi:BPMNShape>')
        for sid, _, _ in own:
            x, y = task_box(sid)
            shapes.append(f'<bpmndi:BPMNShape id="{sid}_di" bpmnElement="{sid}"><dc:Bounds x="{x}" y="{y}" width="{TASK_W}" height="{TASK_H}" /></bpmndi:BPMNShape>')
        mid = y0 + POOL_H // 2

        def right(node):
            return (ex_start + EVENT, mid) if node == start else (task_box(node)[0] + TASK_W, mid)

        def left(node):
            return (ex_end, mid) if node == end else (task_box(node)[0], mid)

        for i, (a, b) in enumerate(flows):
            (x1, y1), (x2, y2) = right(a), left(b)
            edges.append(f'<bpmndi:BPMNEdge id="{pid}_f{i}_di" bpmnElement="{pid}_f{i}"><di:waypoint x="{x1}" y="{y1}" /><di:waypoint x="{x2}" y="{y2}" /></bpmndi:BPMNEdge>')

    participants = [f'<bpmn:participant id="{pid}" name="{escape(label)}" processRef="{pid}_process" />'
                    for pid, label in pools if any(s[1] == pid for s in steps)]
    message_xml = []
    for i, (a, b, mlabel) in enumerate(messages):
        mid_ = f"{name}_m{i}"
        message_xml.append(f'<bpmn:messageFlow id="{mid_}" name="{escape(mlabel)}" sourceRef="{a}" targetRef="{b}" />')
        (ax, ay), (bx, by) = task_box(a), task_box(b)
        offset = 12 + (i % 4) * 9
        sx = ax + TASK_W // 2 + (offset if bx >= ax else -offset)
        tx = bx + TASK_W // 2 - (offset if bx >= ax else -offset)
        if by > ay:
            sy, ty = ay + TASK_H, by
        else:
            sy, ty = ay, by + TASK_H
        ymid = (sy + ty) // 2 if abs(bx - ax) > 5 else None
        points = [(sx, sy), (sx, ymid), (tx, ymid), (tx, ty)] if ymid is not None else [(sx, sy), (sx, ty)]
        wp = "".join(f'<di:waypoint x="{x}" y="{y}" />' for x, y in points)
        lx = min(sx, tx) + 4
        ly = (ymid if ymid is not None else (sy + ty) // 2) - 16
        edges.append(f'<bpmndi:BPMNEdge id="{mid_}_di" bpmnElement="{mid_}">{wp}'
                     f'<bpmndi:BPMNLabel><dc:Bounds x="{lx}" y="{ly}" width="150" height="14" /></bpmndi:BPMNLabel></bpmndi:BPMNEdge>')

    xml = ('<?xml version="1.0" encoding="UTF-8"?>\n'
           '<bpmn:definitions xmlns:bpmn="http://www.omg.org/spec/BPMN/20100524/MODEL" '
           'xmlns:bpmndi="http://www.omg.org/spec/BPMN/20100524/DI" xmlns:dc="http://www.omg.org/spec/DD/20100524/DC" '
           'xmlns:di="http://www.omg.org/spec/DD/20100524/DI" id="' + name + '_definitions" '
           'targetNamespace="https://github.com/ma3u/tractusx-edc/edc-1.0-stack" exporter="generate_bpmn.py">\n'
           f'<!-- {escape(title)} -->\n'
           f'<bpmn:collaboration id="{name}_collaboration">' + "".join(participants + message_xml) + "</bpmn:collaboration>\n"
           + "\n".join(procs) + "\n"
           f'<bpmndi:BPMNDiagram id="{name}_diagram"><bpmndi:BPMNPlane id="{name}_plane" bpmnElement="{name}_collaboration">'
           + "".join(shapes + edges) + "</bpmndi:BPMNPlane></bpmndi:BPMNDiagram>\n</bpmn:definitions>\n")
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f"{name}.bpmn"), "w") as f:
        f.write(xml)


# --- 1. Onboarding of the participants (stack.sh up) -----------------------------------------------------------------
build(
    "onboarding", "Onboarding of the participants on the EDC 1.0 stack (stack.sh up)",
    pools=[("op", "Operator (stack.sh)"), ("iss", "IssuerService 1.0"), ("ih", "IdentityHub 1.0 (wallets, DIDs, STS)"),
           ("bdrs", "BDRS (BPN directory)"), ("edc", "Provider and consumer connector (EDC 1.0)"), ("dp", "siglet / tx-data-proxy")],
    steps=[
        ("o1", "op", "Create issuer participant context"),
        ("i1", "iss", "Issuer context, DID (published automatically)"),
        ("o2", "op", "Attestation + 3 credential definitions"),
        ("i2", "iss", "Store database attestation, definitions"),
        ("o3", "op", "Create participant (provider, consumer)"),
        ("h1", "ih", "Participant context, EC key, STS account, DID document"),
        ("o4", "op", "Create holder + attestation claims (BPN, membership)"),
        ("i3", "iss", "Store holder"),
        ("o5", "op", "Request credentials (VC2_0_JOSE)"),
        ("h2", "ih", "DCP credential request to the issuer"),
        ("i4", "iss", "Issue Membership, BPN, DataExchangeGovernance credentials"),
        ("h3", "ih", "Store the credentials in the wallet"),
        ("o6", "op", "Register BPN -> DID"),
        ("b1", "bdrs", "Store directory entry"),
        ("o7", "op", "Write connector config, start connectors"),
        ("e1", "edc", "Start (STS client, trusted issuer, BDRS)"),
        ("o8", "op", "Register data planes"),
        ("e2", "edc", "PUT /v4/dataplanes (HttpData-PULL: siglet, HttpData-PUSH: tx-data-proxy)"),
        ("d1", "dp", "Ready for Data Plane Signaling"),
    ],
    messages=[
        ("o1", "i1", "POST /participants (issuer admin API)"),
        ("o2", "i2", "POST /attestations, /credentialdefinitions"),
        ("o3", "h1", "POST /v1/participants (identity API)"),
        ("o4", "i3", "POST /holders + SQL claims"),
        ("o5", "h2", "POST /credentials/request"),
        ("h2", "i4", "DCP CredentialRequestMessage"),
        ("i4", "h3", "DCP CredentialMessage (VCDM 2.0 JOSE)"),
        ("o6", "b1", "POST /bpn-directory"),
        ("o7", "e1", "docker compose up"),
        ("o8", "e2", "Management API v4"),
        ("e2", "d1", "data plane registration"),
    ],
)

# --- 2. Industry Core data exchange through the Industry Core Hub (ichub-journey.sh) ---------------------------------
build(
    "ichub-data-exchange", "Industry Core data exchange through the Industry Core Hub on EDC 1.0 (ichub-journey.sh)",
    pools=[("bob", "Bob: Industry Core Hub (provider side)"), ("pedc", "Bob's connector (EDC 1.0) + siglet/tx-data-proxy"),
           ("dtr", "Bob's Digital Twin Registry"), ("alice", "Alice: Industry Core Hub (consumer side)"),
           ("disc", "Discovery (IdP, Discovery Finder, EDC Discovery)"), ("cedc", "Alice's connector (EDC 1.0)"),
           ("wallet", "IdentityHub / BDRS")],
    steps=[
        ("b1", "bob", "Create catalog part, share with Alice"),
        ("b2", "bob", "Generate PartTypeInformation, BoM, usage aspects"),
        ("p1", "pedc", "Assets, policies, contract definitions (registry + 3 aspects)"),
        ("t1", "dtr", "Shell + 3 submodel descriptors (ids for Alice's BPN)"),
        ("a1", "alice", "Discover registries of BPNL...01"),
        ("x1", "disc", "Token, Discovery Finder, EDC Discovery: DSP base URL"),
        ("c1", "cedc", "Connector discovery: DSP 2025-1 params, DID"),
        ("c2", "cedc", "Catalog request (dct:type DigitalTwinRegistry)"),
        ("w1", "wallet", "STS token, presentation (VCDM 2.0)"),
        ("p2", "pedc", "Verify presentation, filter catalog by access policy"),
        ("c3", "cedc", "EDR negotiation + transfer for the registry"),
        ("p3", "pedc", "Agreement; siglet issues the access token"),
        ("a2", "alice", "Look up twin by part number, read shell"),
        ("p4", "pedc", "tx-data-proxy: verify token, add Edc-Bpn"),
        ("t2", "dtr", "Twin as Alice may see it"),
        ("a3", "alice", "For each aspect: negotiate asset from subprotocolBody"),
        ("c4", "cedc", "Catalog + EDR negotiation per submodel asset"),
        ("p5", "pedc", "Agreements, tokens"),
        ("a4", "alice", "Fetch submodels (href + token)"),
        ("p6", "pedc", "tx-data-proxy forwards to the submodel dispatcher"),
        ("b3", "bob", "Submodel dispatcher returns the aspect document"),
    ],
    messages=[
        ("b2", "p1", "Management API v4 (SDK neptune)"),
        ("b2", "t1", "POST /shell-descriptors"),
        ("a1", "x1", "OAuth2 + discovery search"),
        ("a1", "c1", "POST /v4/connectordiscovery/dspversionparams"),
        ("a1", "c2", "POST /v4/catalog/request"),
        ("c2", "w1", "DCP: self-issued token, presentation query"),
        ("c2", "p2", "DSP catalog request"),
        ("p2", "w1", "BDRS lookup, revocation check"),
        ("c3", "p3", "DSP negotiation + transfer"),
        ("a2", "p4", "AAS API via data plane (EDR token)"),
        ("p4", "t2", "GET /lookup/shells, /shell-descriptors"),
        ("a3", "c4", "POST /v4/edrs"),
        ("c4", "p5", "DSP"),
        ("a4", "p6", "GET <href> with token"),
        ("p6", "b3", "GET /v1/submodel-dispatcher/..."),
    ],
)
print("written onboarding.bpmn and ichub-data-exchange.bpmn")
