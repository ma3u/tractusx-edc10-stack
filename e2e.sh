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
# End-to-end data exchange between the two Tractus-X EDC 1.0 connectors of this stack (run ./stack.sh up first):
# provider offer (Catena-X policies) -> catalog (DSP 2025-1 + DCP) -> negotiation -> HttpData-PULL transfer (siglet)
# -> EDR from the consumer's /v4/edrs -> data through tx-data-proxy -> refusals.
set -euo pipefail

P=http://localhost:19181/management
C=http://localhost:29181/management
PROXY_HOST=http://localhost:19190
PROVIDER_DID='did:web:identityhub%3A7083:provider'
DSP=http://provider:8082/api/v1/dsp/2025-1
PROTOCOL=dataspace-protocol-http:2025-1
MGMT_CTX='"@context":["https://w3id.org/edc/connector/management/v2"]'
POLICY_CTX='"@context":["https://w3id.org/catenax/2025/9/policy/odrl.jsonld","https://w3id.org/catenax/2025/9/policy/context.jsonld","https://w3id.org/edc/connector/management/v2"]'
RUN=$(date +%s)
ASSET="e2e-asset-$RUN"
PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf '  \033[32m✓\033[0m %s\n' "$*"; }
ko() { FAIL=$((FAIL + 1)); printf '  \033[31m✗\033[0m %s\n' "$*"; }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
CODE_FILE=$(mktemp); trap 'rm -f "$CODE_FILE"' EXIT
api() { # METHOD URL [BODY] -> body on stdout; the HTTP code is read with code (api runs in $(...) subshells)
  local out; out=$(mktemp)
  if [ -n "${3:-}" ]; then
    curl -s -o "$out" -w '%{http_code}' -X "$1" "$2" -H 'x-api-key: password' -H 'content-type: application/json' -d "$3" > "$CODE_FILE"
  else
    curl -s -o "$out" -w '%{http_code}' -X "$1" "$2" -H 'x-api-key: password' > "$CODE_FILE"
  fi
  cat "$out"; rm -f "$out"
}
code() { cat "$CODE_FILE"; }
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

step "1. provider: asset, access policy (Membership), usage policy (FrameworkAgreement + UsagePurpose), contract definition"
api POST $P/v4/assets "{$MGMT_CTX,\"@type\":\"Asset\",\"@id\":\"$ASSET\",\"properties\":{\"description\":\"Tractus-X EDC 1.0 e2e asset\"},
  \"dataAddress\":{\"@type\":\"DataAddress\",\"type\":\"HttpData\",\"baseUrl\":\"http://backend:8080/parts\",\"proxyPath\":\"true\",\"proxyQueryParams\":\"true\"}}" >/dev/null
[ "$(code)" = 200 ] && ok "asset $ASSET" || ko "asset: HTTP $(code)"
api POST $P/v4/policydefinitions "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"access-$RUN\",\"policy\":{\"@type\":\"Set\",\"@id\":\"access-$RUN\",
  \"permission\":[{\"action\":\"access\",\"constraint\":[{\"leftOperand\":\"Membership\",\"operator\":\"eq\",\"rightOperand\":\"active\"}]}]}}" >/dev/null
[ "$(code)" = 200 ] && ok "access policy access-$RUN" || ko "access policy: HTTP $(code)"
api POST $P/v4/policydefinitions "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"usage-$RUN\",\"policy\":{\"@type\":\"Set\",\"@id\":\"usage-$RUN\",
  \"permission\":[{\"action\":\"use\",\"constraint\":[{\"and\":[
    {\"leftOperand\":\"FrameworkAgreement\",\"operator\":\"eq\",\"rightOperand\":\"DataExchangeGovernance:1.0\"},
    {\"leftOperand\":\"UsagePurpose\",\"operator\":\"isAnyOf\",\"rightOperand\":[\"cx.core.industrycore:1\"]}]}]}]}}" >/dev/null
[ "$(code)" = 200 ] && ok "usage policy usage-$RUN" || ko "usage policy: HTTP $(code)"
api POST $P/v4/contractdefinitions "{$MGMT_CTX,\"@type\":\"ContractDefinition\",\"@id\":\"cd-$RUN\",\"accessPolicyId\":\"access-$RUN\",\"contractPolicyId\":\"usage-$RUN\",
  \"assetsSelector\":[{\"@type\":\"Criterion\",\"operandLeft\":\"https://w3id.org/edc/v0.0.1/ns/id\",\"operator\":\"=\",\"operandRight\":\"$ASSET\"}]}" >/dev/null
[ "$(code)" = 200 ] && ok "contract definition cd-$RUN" || ko "contract definition: HTTP $(code)"

step "2. consumer: catalog over DSP 2025-1 (DCP presentation of the consumer's Catena-X credentials)"
DATASET=$(api POST $C/v4/catalog/dataset/request "{$MGMT_CTX,\"@type\":\"DatasetRequest\",\"@id\":\"$ASSET\",\"counterPartyAddress\":\"$DSP\",
  \"counterPartyId\":\"$PROVIDER_DID\",\"protocol\":\"$PROTOCOL\"}")
if [ "$(code)" = 200 ]; then ok "dataset $ASSET is offered to the consumer"; else ko "dataset request: HTTP $(code) $(echo "$DATASET" | head -c 300)"; exit 1; fi
OFFER=$(echo "$DATASET" | python3 -c "
import json,sys
d=json.load(sys.stdin); p=d['hasPolicy']; p=p[0] if isinstance(p,list) else p
for perm in p['permission']:
    for c in perm.get('constraint',[]):
        for leaf in c.get('and',[c]):
            if leaf.get('leftOperand')=='UsagePurpose' and isinstance(leaf.get('rightOperand'),str): leaf['rightOperand']=[leaf['rightOperand']]
p['assigner']='$PROVIDER_DID'; p['target']='$ASSET'; print(json.dumps(p))")

step "3. consumer: contract negotiation"
CN=$(api POST $C/v4/contractnegotiations "{$POLICY_CTX,\"@type\":\"ContractRequest\",\"counterPartyAddress\":\"$DSP\",\"protocol\":\"$PROTOCOL\",\"policy\":$OFFER}" | json 'd["@id"]')
for _ in $(seq 1 30); do
  STATE=$(api GET $C/v4/contractnegotiations/$CN | json 'd.get("state","")+" "+d.get("contractAgreementId","")')
  case $STATE in FINALIZED*|TERMINATED*) break ;; esac; sleep 1
done
AGREEMENT=$(echo "$STATE" | awk '{print $2}')
[ "${STATE%% *}" = FINALIZED ] && ok "negotiation $CN FINALIZED, agreement $AGREEMENT" || { ko "negotiation: $STATE"; exit 1; }

step "4. consumer: HttpData-PULL transfer (provider side: Data Plane Signaling to siglet)"
TP=$(api POST $C/v4/transferprocesses "{$MGMT_CTX,\"@type\":\"TransferRequest\",\"contractId\":\"$AGREEMENT\",\"counterPartyAddress\":\"$DSP\",
  \"protocol\":\"$PROTOCOL\",\"transferType\":\"HttpData-PULL\"}" | json 'd["@id"]')
for _ in $(seq 1 30); do
  STATE=$(api GET $C/v4/transferprocesses/$TP | json 'd.get("state","")+" "+str(d.get("errorDetail",""))')
  case $STATE in STARTED*|TERMINATED*) break ;; esac; sleep 1
done
[ "${STATE%% *}" = STARTED ] && ok "transfer $TP STARTED" || { ko "transfer: $STATE"; exit 1; }

step "5. consumer: EDR (/v4/edrs)"
for _ in $(seq 1 15); do
  EDR=$(api GET "$C/v4/edrs/$TP/dataaddress?auto_refresh=true"); [ "$(code)" = 200 ] && break; sleep 1
done
if [ "$(code)" = 200 ]; then ok "EDR of $TP"; else ko "EDR: HTTP $(code) $(echo "$EDR" | head -c 300)"; exit 1; fi
ENDPOINT=$(echo "$EDR" | json 'd.get("endpoint") or d.get("https://w3id.org/edc/v0.0.1/ns/endpoint")')
TOKEN=$(echo "$EDR" | json 'd.get("authorization") or d.get("https://w3id.org/edc/v0.0.1/ns/authorization")')
echo "    endpoint $ENDPOINT, token ${TOKEN:0:12}…"
if [ "$TOKEN" = None ] || [ -z "$TOKEN" ]; then
  ko "EDR carries no access token: on EDC 1.0 the consumer's data plane (siglet) caches it, the Tractus-X EDR API does not fetch it yet"
  TOKEN=$(curl -s "http://localhost:29280/tokens/consumer/$TP" | json 'd["token"]')
  echo "    using the token from siglet-consumer's token API instead"
else
  ok "EDR carries the access token"
fi
# a high limit: the default page (50) misses new entries on a long-running stack
api POST $C/v4/edrs/request "{$MGMT_CTX,\"@type\":\"QuerySpec\",\"limit\":10000}" | grep -q "$TP" && ok "EDR listed in /v4/edrs/request" || ko "EDR not listed"

step "6. data through siglet's token and tx-data-proxy"
URL="${ENDPOINT/http:\/\/tx-data-proxy:8080/$PROXY_HOST}"
BODY=$(curl -s -w '\n%{http_code}' -H "Authorization: $TOKEN" "$URL/serial/4711?bpn=BPNL000000000002")
CODE=${BODY##*$'\n'}; BODY=${BODY%$'\n'*}
if [ "$CODE" = 200 ] && echo "$BODY" | grep -q '"/parts/serial/4711"'; then
  ok "GET $URL/serial/4711 -> backend saw path /parts/serial/4711 and query bpn=$(echo "$BODY" | json 'd["query"].get("bpn")')"
else ko "data request: HTTP $CODE $(echo "$BODY" | head -c 300)"; fi

step "7. refusals"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$URL/serial/4711"); [ "$CODE" = 401 ] && ok "no token -> 401" || ko "no token -> $CODE"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: ${TOKEN}x" "$URL"); [ "$CODE" = 401 ] && ok "tampered token -> 401" || ko "tampered token -> $CODE"
api POST $C/v4/transferprocesses/$TP/terminate "{$MGMT_CTX,\"@type\":\"TerminateTransfer\",\"reason\":\"e2e done\"}" >/dev/null
for _ in $(seq 1 15); do
  CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: $TOKEN" "$URL"); [ "$CODE" = 401 ] && break; sleep 1
done
[ "$CODE" = 401 ] && ok "token of the terminated transfer -> 401 (revoked by siglet)" || ko "token after terminate -> $CODE"

step "8. consumer: EDR negotiation in one call (POST /v4/edrs: negotiation + transfer), then data"
EDRNEG=$(api POST $C/v4/edrs "{$POLICY_CTX,\"@type\":\"ContractRequest\",\"counterPartyAddress\":\"$DSP\",\"protocol\":\"$PROTOCOL\",\"policy\":$OFFER}")
if [ "$(code)" = 200 ]; then ok "POST /v4/edrs accepted, negotiation $(echo "$EDRNEG" | json 'd["@id"]')"; else ko "POST /v4/edrs: HTTP $(code) $(echo "$EDRNEG" | head -c 300)"; fi
CN2=$(echo "$EDRNEG" | json 'd.get("@id","")' 2>/dev/null || true)
TP2=""
for _ in $(seq 1 30); do
  TP2=$(api POST $C/v4/edrs/request "{$MGMT_CTX,\"@type\":\"QuerySpec\",\"filterExpression\":[{\"@type\":\"Criterion\",\"operandLeft\":\"contractNegotiationId\",\"operator\":\"=\",\"operandRight\":\"$CN2\"}]}" \
    | json '(d[0].get("transferProcessId") or d[0].get("@id")) if d else ""')
  [ -n "$TP2" ] && break; sleep 1
done
if [ -n "$TP2" ]; then
  ok "EDR entry for negotiation $CN2: transfer $TP2"
  for _ in $(seq 1 15); do EDR2=$(api GET "$C/v4/edrs/$TP2/dataaddress"); [ "$(code)" = 200 ] && break; sleep 1; done
  TOKEN2=$(echo "$EDR2" | json 'd.get("authorization") or ""'); ENDPOINT2=$(echo "$EDR2" | json 'd.get("endpoint") or ""')
  [ -n "$TOKEN2" ] && ok "EDR of $TP2 carries the access token" || ko "EDR of $TP2 has no token: $(echo "$EDR2" | head -c 200)"
  CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: $TOKEN2" "${ENDPOINT2/http:\/\/tx-data-proxy:8080/$PROXY_HOST}/serial/4712")
  [ "$CODE" = 200 ] && ok "data with the EDR of /v4/edrs -> 200" || ko "data with the EDR of /v4/edrs -> $CODE"
else
  ko "no EDR entry for negotiation $CN2"
fi

printf '\n%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
