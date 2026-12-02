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
Seeds Industry Core part type data (CX-0126) on a provider and writes the TestLab run config of the CX-0126 TCK.

On the provider it creates, with fresh ids per run:
  - a PartTypeInformation 1.0.0 submodel in the submodel server
  - two assets: the Digital Twin Registry (dct:type cx-taxo:DigitalTwinRegistry) and the submodel
  - an access policy (Membership, DataExchangeGovernance, the consumer's BPN) and two usage policies
    (cx.core.digitalTwinRegistry:1, cx.core.industrycore:1), and one contract definition per asset
  - two twins in the registry: a PartType twin with the PartTypeInformation submodel descriptor (and a customerPartId
    released to another customer only), and a PartInstance
    twin of a part of that type (TC-16 checks it never shows up in a digitalTwinType=PartType search)
Earlier registry offers of this script are withdrawn first, so the catalog holds exactly one registry offer.

Runs with the standard library only, wherever the provider's URLs resolve (on the host for the EDC 1.0 stack, in a pod
for the umbrella):

  python3 seed_part_type.py --api v4 --management http://localhost:19181/management --dtr http://localhost:14243/api/v3 \
      --dtr-internal http://dtr:4243/api/v3 --data-server http://localhost:19080 --data-server-internal http://submodelserver:8080 \
      --dsp http://provider:8082/api/v1/dsp/2025-1 --owner-bpn BPNL000000000001 --provider-bpn BPNL000000000001 \
      --consumer-bpn BPNL000000000002 --base-config ../../practice/edc10-run-config.yaml --out /tmp/cx0126.yaml

Local test data only.
"""
import argparse
import base64
import json
import sys
import time
import urllib.error
import urllib.request
import uuid

PTI = "urn:samm:io.catenax.part_type_information:1.0.0#PartTypeInformation"
EDC = "https://w3id.org/edc/v0.0.1/ns/"
POLICY_CONTEXT = ["https://w3id.org/catenax/2025/9/policy/odrl.jsonld", "https://w3id.org/catenax/2025/9/policy/context.jsonld"]
PREFIX = "cx0126-"


def b64url(text):
    return base64.urlsafe_b64encode(text.encode()).decode().rstrip("=")


def call(method, url, body=None, headers=None, ok=(200, 201, 204)):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json", **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw and raw[:1] in b"[{" else raw.decode())
    except urllib.error.HTTPError as e:
        if e.code in ok:
            return e.code, None
        raise SystemExit(f"{method} {url} -> {e.code}: {e.read()[:500].decode(errors='replace')}")


class Provider:
    def __init__(self, args):
        self.args = args
        self.base = f"{args.management.rstrip('/')}/{args.api}"
        self.key = {"X-Api-Key": args.api_key}

    def context(self, policy=False):
        # v4 (EDC 1.0) speaks the management v2 context, v3 (saturn) the EDC vocabulary
        tail = ["https://w3id.org/edc/connector/management/v2"] if self.args.api == "v4" else [{"@vocab": EDC}]
        return (POLICY_CONTEXT if policy else []) + tail

    def post(self, path, body):
        return call("POST", f"{self.base}/{path}", body, self.key)

    def withdraw_earlier_registry_offers(self):
        query = {"@context": self.context(), "@type": "QuerySpec", "limit": 500}
        _, rows = self.post("contractdefinitions/request", query)
        for row in rows or []:
            cid = row.get("@id", "")
            if cid.startswith(PREFIX):
                call("DELETE", f"{self.base}/contractdefinitions/{cid}", headers=self.key, ok=(204, 404))

    def asset(self, aid, properties, address):
        self.post("assets", {"@context": self.context(), "@type": "Asset", "@id": aid, "properties": properties,
                             "dataAddress": {"@type": "DataAddress", "type": "HttpData", **address}})

    def policy(self, pid, action, constraints):
        self.post("policydefinitions", {
            "@context": self.context(policy=True), "@type": "PolicyDefinition", "@id": pid,
            "policy": {"@type": "Set", "@id": pid,
                       "permission": [{"action": action, "constraint": [{"and": constraints}]}]}})

    def contract(self, cid, access, usage, asset_id):
        self.post("contractdefinitions", {
            "@context": self.context(), "@type": "ContractDefinition", "@id": cid,
            "accessPolicyId": access, "contractPolicyId": usage,
            "assetsSelector": [{"@type": "Criterion", "operandLeft": EDC + "id", "operator": "=", "operandRight": asset_id}]})


def external_subject(value):
    return {"type": "ExternalReference", "keys": [{"type": "GlobalReference", "value": value}]}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--api", choices=["v3", "v4"], required=True, help="Management API version of the provider")
    p.add_argument("--management", required=True, help="the provider's Management API root (…/management)")
    p.add_argument("--api-key", default="password")
    p.add_argument("--dtr", required=True, help="registry AAS API as this script reaches it (…/api/v3)")
    p.add_argument("--dtr-internal", required=True, help="registry AAS API as the provider's data plane reaches it")
    p.add_argument("--data-server", required=True, help="submodel server as this script reaches it")
    p.add_argument("--data-server-internal", required=True, help="submodel server as the provider's data plane reaches it")
    p.add_argument("--dataplane-public", default="", help="the provider's data plane public URL, for the submodel href")
    p.add_argument("--dsp", required=True, help="the provider's DSP endpoint, for the submodel descriptor")
    p.add_argument("--owner-bpn", required=True, help="the registry's owning tenant (sent as Edc-Bpn when writing)")
    p.add_argument("--provider-bpn", required=True)
    p.add_argument("--consumer-bpn", required=True)
    p.add_argument("--other-bpn", default="BPNL000000000099", help="a customer other than the consumer (TC-17)")
    p.add_argument("--partner-bpn", default="", help="a partner that may use the registry but has no twin ids released "
                   "(TC-17 from the unreleased side); without it the registry is offered to the consumer only")
    p.add_argument("--base-config", required=True, help="TestLab run config to extend")
    p.add_argument("--out", required=True, help="where to write the CX-0126 run config")
    args = p.parse_args()

    run = format(int(time.time()), "x")
    twin, instance, submodel = (f"urn:uuid:{uuid.uuid4()}" for _ in range(3))
    part = f"CX0126-PART-{run.upper()}"
    ids = {k: f"{PREFIX}{k}-{run}" for k in ("dtr", "pti", "access", "dtr-access", "dtr-usage", "pti-usage", "dtr-contract", "pti-contract")}
    owner = {"Edc-Bpn": args.owner_bpn}

    provider = Provider(args)
    provider.withdraw_earlier_registry_offers()

    call("POST", f"{args.data_server.rstrip('/')}/{submodel}", {
        "catenaXId": twin,
        "partTypeInformation": {"manufacturerPartId": part, "nameAtManufacturer": "Sensor housing",
                                "partClassification": [{"classificationStandard": "IEC", "classificationID": "61360-2:2012",
                                                        "classificationDescription": "Generic part classification"}]},
        "partSitesInformationAsPlanned": [{"catenaXsiteId": "BPNS000000000001", "function": "production"}]})

    provider.asset(ids["dtr"], {"description": "Digital Twin Registry (CX-0126 seed)",
                                "http://purl.org/dc/terms/type": {"@id": "https://w3id.org/catenax/taxonomy#DigitalTwinRegistry"},
                                "https://w3id.org/catenax/ontology/common#version": "3.0"},
                   {"baseUrl": args.dtr_internal, "proxyPath": "true", "proxyQueryParams": "true", "proxyMethod": "true", "proxyBody": "true"})
    provider.asset(ids["pti"], {"description": f"PartTypeInformation of {part}",
                                "http://purl.org/dc/terms/type": {"@id": "https://w3id.org/catenax/taxonomy#Submodel"},
                                "https://admin-shell.io/aas/3/0/HasSemantics/semanticId": {"@id": PTI}},
                   {"baseUrl": f"{args.data_server_internal.rstrip('/')}/{submodel}", "proxyPath": "false",
                    "proxyQueryParams": "false", "proxyMethod": "false", "proxyBody": "false"})
    membership = {"leftOperand": "Membership", "operator": "eq", "rightOperand": "active"}
    framework = {"leftOperand": "FrameworkAgreement", "operator": "eq", "rightOperand": "DataExchangeGovernance:1.0"}
    provider.policy(ids["access"], "access", [membership, framework,
                                              {"leftOperand": "BusinessPartnerNumber", "operator": "isAnyOf", "rightOperand": [args.consumer_bpn]}])
    provider.policy(ids["dtr-usage"], "use", [{"leftOperand": "UsagePurpose", "operator": "isAnyOf", "rightOperand": ["cx.core.digitalTwinRegistry:1"]},
                                              membership, framework])
    provider.policy(ids["pti-usage"], "use", [membership, framework,
                                              {"leftOperand": "UsagePurpose", "operator": "isAnyOf", "rightOperand": ["cx.core.industrycore:1"]}])
    # the registry is open to every partner named here; which twin ids a partner sees is the registry's decision
    provider.policy(ids["dtr-access"], "access", [membership, framework,
                                                  {"leftOperand": "BusinessPartnerNumber", "operator": "isAnyOf",
                                                   "rightOperand": [b for b in (args.consumer_bpn, args.partner_bpn) if b]}])
    provider.contract(ids["dtr-contract"], ids["dtr-access"], ids["dtr-usage"], ids["dtr"])
    provider.contract(ids["pti-contract"], ids["access"], ids["pti-usage"], ids["pti"])

    public = external_subject("PUBLIC_READABLE")
    href_base = (args.dataplane_public or args.dsp).rstrip("/")
    call("POST", f"{args.dtr.rstrip('/')}/shell-descriptors", {
        "id": twin, "idShort": f"sensor-housing-{run}", "globalAssetId": twin,
        "specificAssetIds": [
            # released to the consumer: the registry's wildcard (PUBLIC_READABLE) covers only the id types in
            # REGISTRY_EXTERNAL_SUBJECT_ID_WILDCARD_ALLOWED_TYPES (manufacturerPartId, digitalTwinType in both stacks)
            {"name": "manufacturerId", "value": args.provider_bpn, "externalSubjectId": external_subject(args.consumer_bpn)},
            {"name": "manufacturerPartId", "value": part, "externalSubjectId": external_subject(args.consumer_bpn)},
            {"name": "digitalTwinType", "value": "PartType", "externalSubjectId": public},
            # released to another customer only: TC-17 checks the consumer does not see it
            {"name": "customerPartId", "value": f"OTHER-{run.upper()}", "externalSubjectId": external_subject(args.other_bpn)}],
        "submodelDescriptors": [{
            "id": submodel, "idShort": "PartTypeInformation",
            "semanticId": {"type": "ExternalReference", "keys": [{"type": "GlobalReference", "value": PTI}]},
            "endpoints": [{"interface": "SUBMODEL-3.0", "protocolInformation": {
                "href": f"{href_base}/{submodel}/submodel", "endpointProtocol": "HTTP", "endpointProtocolVersion": ["1.1"],
                "subprotocol": "DSP", "subprotocolBody": f"id={ids['pti']};dspEndpoint={args.dsp}",
                "subprotocolBodyEncoding": "plain", "securityAttributes": [{"type": "NONE", "key": "NONE", "value": "NONE"}]}}]}]},
        owner)
    call("POST", f"{args.dtr.rstrip('/')}/shell-descriptors", {
        "id": instance, "idShort": f"sensor-housing-{run}-sn1", "globalAssetId": instance,
        "specificAssetIds": [
            {"name": "manufacturerId", "value": args.provider_bpn, "externalSubjectId": public},
            {"name": "manufacturerPartId", "value": part, "externalSubjectId": external_subject(args.consumer_bpn)},
            {"name": "partInstanceId", "value": f"SN-{run.upper()}-1", "externalSubjectId": external_subject(args.consumer_bpn)},
            {"name": "digitalTwinType", "value": "PartInstance", "externalSubjectId": public}],
        "submodelDescriptors": []}, owner)

    with open(args.base_config) as f:
        base = f.read().rstrip("\n")
    with open(args.out, "w") as f:
        f.write(base + f"""
  # --- CX-0126 Part Type TCK: data seeded by edc-1.0-stack/industry-core/seed_part_type.py (run {run}) ---
  valid_bpn: {args.consumer_bpn}
  unauthorized_bpn: {args.partner_bpn or 'BPNL00000000NONE'}
  shell_descriptor_id: {twin}
  shell_descriptor_id_part_instance: {instance}
  digital_twin_type_filter:
    - name: digitalTwinType
      value: PartType
  # inputs of the Unique ID Push cases, which the published TCK does not contain yet
  unique_id_push_receiver_bpn: {args.consumer_bpn}
  unique_id_push_sender_bpn: {args.provider_bpn}
  unique_id_push_catena_x_id: {twin}
  unique_id_push_manufacturer_id: {args.provider_bpn}
  unique_id_push_manufacturer_part_id: {part}
  unique_id_push_part_instance_id: SN-{run.upper()}-1
""")
    print(json.dumps({"run": run, "part_type_twin": twin, "part_instance_twin": instance, "part": part,
                      "registry_asset": ids["dtr"], "submodel_asset": ids["pti"], "config": args.out}))


if __name__ == "__main__":
    sys.exit(main())
