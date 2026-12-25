#!/usr/bin/env bash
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
#
# Gate of the participant "plain" (upstream EDC image + Tractus-X profile) against the Tractus-X EDC 1.0 connectors.
# Needs ./stack.sh up and ./plain.sh up. Exit code 0 only if every check passes.
set -uo pipefail
cd "$(dirname "$0")"

CONSUMER=http://localhost:29181/management
PARTNER=http://localhost:39181/management
PLAIN_DSP=http://plain:8082/api/dsp/plain/tractusx   # the profile name, see tractusx-profile/profile.env
PLAIN_DID='did:web:identityhub%3A7083:plain'
PROVIDER_DSP=http://provider:8082/api/v1/dsp/2025-1
PROVIDER_DID='did:web:identityhub%3A7083:provider'
PROTOCOL=dataspace-protocol-http:2025-1
MGMT_CTX='"@context":["https://w3id.org/edc/connector/management/v2"]'
POLICY_CTX='"@context":["https://w3id.org/catenax/2025/9/policy/odrl.jsonld","https://w3id.org/catenax/2025/9/policy/context.jsonld","https://w3id.org/edc/connector/management/v2"]'
PLAIN_MGMT=http://localhost:49181/api/mgmt
PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf '  \033[32m✓\033[0m %s\n' "$*"; }
ko() { FAIL=$((FAIL + 1)); printf '  \033[31m✗\033[0m %s\n' "$*"; }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
# tx METHOD URL [BODY]: Tractus-X Management API v4 (API key); plain METHOD PATH [BODY]: plain's v5 (OAuth2)
tx() { if [ $# -ge 3 ]; then curl -s -X "$1" "$2" -H 'x-api-key: password' -H 'content-type: application/json' -d "$3"; else curl -s -X "$1" "$2" -H 'x-api-key: password'; fi; }
plain() {
  local t; t=$(python3 tools/mgmt-token.py token)
  if [ $# -ge 3 ]; then curl -s -X "$1" "$PLAIN_MGMT$2" -H "authorization: Bearer $t" -H 'content-type: application/json' -d "$3"
  else curl -s -X "$1" "$PLAIN_MGMT$2" -H "authorization: Bearer $t"; fi
}
datasets() { json "' '.join(sorted(x['@id'] for x in (d.get('dataset') if isinstance(d.get('dataset'),list) else ([d['dataset']] if d.get('dataset') else []))))" 2>/dev/null; }

catalog() { # mgmt -> dataset ids offered by plain
  local body="{$MGMT_CTX,\"@type\":\"CatalogRequest\",\"counterPartyAddress\":\"$PLAIN_DSP\",\"counterPartyId\":\"$PLAIN_DID\",\"protocol\":\"$PROTOCOL\"}"
  tx POST "$1/v4/catalog/request" "$body" | datasets
}

negotiate() { # mgmt asset -> "STATE agreementId"
  local body offer cn state
  body="{$MGMT_CTX,\"@type\":\"DatasetRequest\",\"@id\":\"$2\",\"counterPartyAddress\":\"$PLAIN_DSP\",\"counterPartyId\":\"$PLAIN_DID\",\"protocol\":\"$PROTOCOL\"}"
  offer=$(tx POST "$1/v4/catalog/dataset/request" "$body" | python3 -c "
import json,sys
d=json.load(sys.stdin); p=d['hasPolicy']; p=p[0] if isinstance(p,list) else p
p['assigner']='$PLAIN_DID'; p['target']='$2'; print(json.dumps(p))") || { echo "NO-OFFER"; return; }
  body="{$POLICY_CTX,\"@type\":\"ContractRequest\",\"counterPartyAddress\":\"$PLAIN_DSP\",\"protocol\":\"$PROTOCOL\",\"policy\":$offer}"
  cn=$(tx POST "$1/v4/contractnegotiations" "$body" | json 'd["@id"]')
  for _ in $(seq 1 30); do
    state=$(tx GET "$1/v4/contractnegotiations/$cn" | json 'd.get("state","")+" "+d.get("contractAgreementId","")')
    case $state in FINALIZED*|TERMINATED*) break ;; esac; sleep 1
  done
  echo "$state"
}

step "1. Catena-X policy set: loaded from configuration, unit tests on the CEL engine of the running image"
out=$(MGMT_URL=$PLAIN_MGMT MGMT_TOKEN=$(python3 tools/mgmt-token.py token) tractusx-profile/seed.py check)
summary=$(echo "$out" | tail -1)
if echo "$out" | grep -q '✗'; then ko "$summary"; echo "$out" | grep '✗'; else ok "$summary"; fi
out=$(MGMT_URL=$PLAIN_MGMT MGMT_TOKEN=$(python3 tools/mgmt-token.py token) tractusx-profile/seed.py test)
summary=$(echo "$out" | tail -1)
if echo "$out" | grep -q '✗'; then ko "$summary"; echo "$out" | grep '✗'; else ok "$summary"; fi

# the Catena-X action "access" is bound (edc.policy.cel.expressions.<alias>.actions), with every term Tractus-X EDC allows
# in an access policy and without a constraint; an action nobody bound is still refused
POLICY_CTX='"@context":["https://w3id.org/edc/connector/management/v2","https://w3id.org/catenax/2025/9/policy/context.jsonld"]'
policy_code() { # rules of the policy -> HTTP code (and error type) of creating it; a created policy is deleted again
  local t id=gate-policy-$$ out code
  t=$(python3 tools/mgmt-token.py token)
  out=$(curl -s -w '\n%{http_code}' -X POST "$PLAIN_MGMT/v5/participants/plain/policydefinitions" -H "authorization: Bearer $t" -H 'content-type: application/json' \
    -d "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"$id\",\"policy\":{\"@type\":\"Set\",\"@id\":\"$id-policy\",$1}}")
  code=${out##*$'\n'}
  if [ "$code" = 200 ]; then
    curl -s -o /dev/null -X DELETE "$PLAIN_MGMT/v5/participants/plain/policydefinitions/$id" -H "authorization: Bearer $t"; echo 200
  else
    echo "$code $(echo "$out" | grep -o '"type":"[A-Za-z]*"' | head -1 | cut -d'"' -f4)"
  fi
}
rule() { printf '"%s":[{"action":"%s"%s}]' "$1" "$2" "${3:+,\"constraint\":[$3]}"; }
term() { printf '{"leftOperand":"%s","operator":"%s","rightOperand":%s}' "$1" "$2" "$3"; }
member=$(term Membership eq '"active"')
bad=""
accept() { local c; c=$(policy_code "$2"); [ "$c" = 200 ] || bad="$bad $1:$c"; }
refuse() { local c; c=$(policy_code "$2"); [ "$c" = "400 ValidationFailure" ] || bad="$bad $1:$c"; }
accept no-constraint "$(rule permission access)"
accept Membership "$(rule permission access "$member")"
accept FrameworkAgreement "$(rule permission access "$(term FrameworkAgreement eq '"DataExchangeGovernance:1.0"')")"
accept BusinessPartnerNumber "$(rule permission access "$(term BusinessPartnerNumber isAnyOf '["BPNL000000000002"]')")"
accept BusinessPartnerGroup "$(rule permission access "$(term BusinessPartnerGroup isAnyOf '["tier1"]')")"
[ -z "$bad" ] && ok "access policies with the Catena-X action access are accepted" || ko "access policies refused:$bad"
# the policy rules of Tractus-X EDC (JSON schemas, tractusx-profile/schemas)
bad=""
refuse unknown-action "$(rule permission not-an-action "$member")"
refuse access-with-prohibition "$(rule permission access "$member"),$(rule prohibition use "$(term UsageRestriction isAllOf '["cx.manipulation.forbidden:1"]')")"
refuse usage-term-in-access-policy "$(rule permission access "$(term UsagePurpose isAnyOf '["cx.core.industrycore:1"]')")"
refuse usage-without-constraint "$(rule permission use)"
end_date=$(term DataUsageEndDate eq '"2099-12-31T23:59:59Z"')
end_days=$(term DataUsageEndDurationDays eq '"10"')
two_ends='{"and":['$end_date','$end_days']}'
refuse two-usage-ends "$(rule permission use "$two_ends")"
refuse full-iri "$(rule permission access "$(term https://w3id.org/catenax/2025/9/policy/Membership eq '"active"')")"
[ -z "$bad" ] && ok "policies against the Catena-X rules are refused (6 cases, ValidationFailure)" || ko "not refused as expected:$bad"

step "2. catalog of plain: BPN list and partner group decide what is offered"
got=$(catalog $CONSUMER)
[ "$got" = "plain-asset-1 plain-asset-tier1" ] && ok "consumer (BPNL…002, tier1) sees both offers: $got" || ko "consumer sees '$got'"
got=$(catalog $PARTNER)
[ -z "$got" ] && ok "partner (BPNL…003, tier2) sees none" || ko "partner sees '$got'"

step "3. consumer: negotiation with plain under the Catena-X usage policy (FrameworkAgreement, UsagePurpose, ContractReference, DataUsageEndDate)"
state=$(negotiate $CONSUMER plain-asset-1)
[ "${state%% *}" = FINALIZED ] && ok "plain-asset-1 FINALIZED" || ko "plain-asset-1: $state"
AGREEMENT=$(echo "$state" | awk '{print $2}')
state=$(negotiate $CONSUMER plain-asset-tier1)
[ "${state%% *}" = FINALIZED ] && ok "plain-asset-tier1 FINALIZED (partner group tier1)" || ko "plain-asset-tier1: $state"

step "4. consumer: HttpData-PULL transfer from plain (Data Plane Signaling to siglet-plain)"
if [ -n "$AGREEMENT" ]; then
  body="{$MGMT_CTX,\"@type\":\"TransferRequest\",\"contractId\":\"$AGREEMENT\",\"counterPartyAddress\":\"$PLAIN_DSP\",\"protocol\":\"$PROTOCOL\",\"transferType\":\"HttpData-PULL\"}"
  TP=$(tx POST $CONSUMER/v4/transferprocesses "$body" | json 'd["@id"]')
  for _ in $(seq 1 30); do
    state=$(tx GET $CONSUMER/v4/transferprocesses/$TP | json 'd.get("state","")+" "+str(d.get("errorDetail",""))')
    case $state in STARTED*|TERMINATED*) break ;; esac; sleep 1
  done
  [ "${state%% *}" = STARTED ] && ok "transfer $TP STARTED" || ko "transfer: $state"
  edr=""
  for _ in $(seq 1 10); do edr=$(curl -sf "http://localhost:29280/tokens/consumer/$TP") && break; sleep 1; done
  iss=$(echo "$edr" | python3 -c 'import json,sys,base64; t=json.load(sys.stdin)["token"].split(".")[1]; print(json.loads(base64.urlsafe_b64decode(t+"=="))["iss"])' 2>/dev/null)
  [ "$iss" = siglet-plain ] && ok "consumer holds the access token, issued by siglet-plain" || ko "no access token from siglet-plain ($iss)"
else
  ko "no agreement, no transfer"
fi

step "5. plain as consumer: catalog and negotiation with the Tractus-X provider (Management API v5)"
body="{$MGMT_CTX,\"@type\":\"CatalogRequest\",\"counterPartyAddress\":\"$PROVIDER_DSP\",\"counterPartyId\":\"$PROVIDER_DID\",\"profile\":\"tractusx\"}"
cat=$(plain POST /v5/participants/plain/catalog/request "$body")
n=$(echo "$cat" | datasets | wc -w | tr -d ' ')
[ "${n:-0}" -ge 1 ] && ok "provider catalog: $n datasets" || ko "provider catalog: $(echo "$cat" | head -c 400)"
if [ "${n:-0}" -ge 1 ]; then
  offer=$(echo "$cat" | python3 -c "
import json,sys
d=json.load(sys.stdin); ds=d['dataset'] if isinstance(d['dataset'],list) else [d['dataset']]
ds=[x for x in ds if x['@id'].startswith('e2e-asset-')] or ds
x=ds[-1]; p=x['hasPolicy']; p=p[0] if isinstance(p,list) else p
p['assigner']='$PROVIDER_DID'; p['target']=x['@id']; print(json.dumps(p))")
  body="{$POLICY_CTX,\"@type\":\"ContractRequest\",\"counterPartyAddress\":\"$PROVIDER_DSP\",\"counterPartyId\":\"$PROVIDER_DID\",\"profile\":\"tractusx\",\"policy\":$offer}"
  cn=$(plain POST /v5/participants/plain/contractnegotiations "$body" | json 'd.get("@id","")' 2>/dev/null)
  state=""
  for _ in $(seq 1 30); do
    [ -n "$cn" ] || break
    state=$(plain GET /v5/participants/plain/contractnegotiations/$cn | json 'd.get("state","")+" "+str(d.get("errorDetail",""))')
    case $state in FINALIZED*|TERMINATED*) break ;; esac; sleep 1
  done
  [ "${state%% *}" = FINALIZED ] && ok "negotiation with the Tractus-X provider FINALIZED" || ko "negotiation with the provider: ${state:-not created} $(echo "$offer" | head -c 200)"
fi

step "6. persistence: restart plain, state survives (PostgreSQL)"
docker --context orbstack compose -f docker-compose.yml -f compose.plain.yml --profile plain restart plain >/dev/null 2>&1
for _ in $(seq 1 60); do curl -sf http://localhost:49180/api/check/readiness >/dev/null && break; sleep 2; done
n=$(plain POST /v5/celexpressions/request "{$MGMT_CTX,\"@type\":\"QuerySpec\",\"limit\":1000}" | json 'len([x for x in d if x["@id"].startswith("cx-")])' 2>/dev/null)
[ "$n" = 28 ] && ok "28 Catena-X CEL expressions after restart" || ko "CEL expressions after restart: $n"
got=$(catalog $CONSUMER)
[ "$got" = "plain-asset-1 plain-asset-tier1" ] && ok "consumer catalog after restart: $got" || ko "consumer catalog after restart: '$got'"

printf '\n\033[1m%d passed, %d failed\033[0m\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
