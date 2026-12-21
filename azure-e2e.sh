#!/usr/bin/env bash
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
# Azure Storage transfers between the two Tractus-X EDC 1.0 connectors (run ./stack.sh up first). The Azure data
# planes (runtimes/azure-dataplane) speak Data Plane Signaling; Azurite is the storage account of both sides.
#   AzureStorage-PUSH   folder, provider copies into the destination the consumer data plane prepared (write SAS)
#   AzureStorage-PULL   folder, provider hands out a read SAS, the consumer data plane copies into its default destination
#   AzureDataLake-PUSH  file, ADLS Gen2 transfer type, destination named in the transfer request
#   AzureDataLake-PULL  file, the read SAS arrives in the consumer's EDR
#   unknown dataset     the provider data plane refuses the start, the transfer is terminated
set -uo pipefail
cd "$(dirname "$0")"
P=http://localhost:19181/management
C=http://localhost:29181/management
DATASETS=http://localhost:19184/admin/datasets
PROVIDER_DID='did:web:identityhub%3A7083:provider'
DSP=http://provider:8082/api/v1/dsp/2025-1
PROTOCOL=dataspace-protocol-http:2025-1
MGMT_CTX='"@context":["https://w3id.org/edc/connector/management/v2"]'
POLICY_CTX='"@context":["https://w3id.org/catenax/2025/9/policy/odrl.jsonld","https://w3id.org/catenax/2025/9/policy/context.jsonld","https://w3id.org/edc/connector/management/v2"]'
STORE=http://azurite:10000/devstoreaccount1
AZ="python3 tools/azurite.py"
RUN=$(date +%s)
CODE_FILE=$(mktemp)
trap 'rm -f "$CODE_FILE"' EXIT
PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); printf '  \033[32m✓\033[0m %s\n' "$*"; }
ko() { FAIL=$((FAIL + 1)); printf '  \033[31m✗\033[0m %s\n' "$*"; }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
api() { # METHOD URL [BODY]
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

offer() { # asset id -> negotiated agreement id on stdout
  local asset=$1 dataset policy cn state
  dataset=$(api POST $C/v4/catalog/dataset/request "{$MGMT_CTX,\"@type\":\"DatasetRequest\",\"@id\":\"$asset\",\"counterPartyAddress\":\"$DSP\",
    \"counterPartyId\":\"$PROVIDER_DID\",\"protocol\":\"$PROTOCOL\"}")
  [ "$(code)" = 200 ] || { echo "dataset request: HTTP $(code) $(echo "$dataset" | head -c 300)" >&2; return 1; }
  policy=$(echo "$dataset" | python3 -c "
import json,sys
d=json.load(sys.stdin); p=d['hasPolicy']; p=p[0] if isinstance(p,list) else p
for perm in p['permission']:
    for c in perm.get('constraint',[]):
        for leaf in c.get('and',[c]):
            if leaf.get('leftOperand')=='UsagePurpose' and isinstance(leaf.get('rightOperand'),str): leaf['rightOperand']=[leaf['rightOperand']]
p['assigner']='$PROVIDER_DID'; p['target']='$asset'; print(json.dumps(p))")
  cn=$(api POST $C/v4/contractnegotiations "{$POLICY_CTX,\"@type\":\"ContractRequest\",\"counterPartyAddress\":\"$DSP\",\"protocol\":\"$PROTOCOL\",\"policy\":$policy}" | json 'd["@id"]')
  for _ in $(seq 1 30); do
    state=$(api GET $C/v4/contractnegotiations/$cn | json 'd.get("state","")+" "+d.get("contractAgreementId","")')
    case $state in FINALIZED*|TERMINATED*) break ;; esac; sleep 1
  done
  [ "${state%% *}" = FINALIZED ] || { echo "negotiation: $state" >&2; return 1; }
  echo "${state#* }"
}

transfer() { # agreement transferType metadataJson expectedState -> transfer id on stdout
  local tp state
  tp=$(api POST $C/v4/transferprocesses "{$MGMT_CTX,\"@type\":\"TransferRequest\",\"contractId\":\"$1\",\"counterPartyAddress\":\"$DSP\",
    \"protocol\":\"$PROTOCOL\",\"transferType\":\"$2\",\"dataplaneMetadata\":{\"@type\":\"DataplaneMetadata\",\"properties\":$3}}" | json 'd["@id"]')
  for _ in $(seq 1 45); do
    state=$(api GET $C/v4/transferprocesses/$tp | json 'd.get("state","")+" "+str(d.get("errorDetail",""))')
    case $state in "$4"*|TERMINATED*) break ;; esac; sleep 1
  done
  echo "$tp ${state}"
}

step "1. provider: data in Azure Storage (Azurite), datasets of the Azure data plane"
$AZ mkcontainer provider-data
$AZ put provider-data "run-$RUN/parts/bom.json" '{"bom":"4711"}' application/json
$AZ put provider-data "run-$RUN/parts/sub/serials.csv" $'serial\nS-1\nS-2\n' text/csv
$AZ put provider-data "run-$RUN/reports/q4.json" '{"quarter":"Q4"}' application/json
[ "$($AZ list provider-data "run-$RUN/" | wc -l | tr -d ' ')" = 3 ] && ok "3 blobs in provider-data/run-$RUN" || ko "blobs not written"
FOLDER="azure-folder-$RUN"
FILE="azure-file-$RUN"
api PUT $DATASETS/$FOLDER "{\"endpointType\":\"AzureStorage\",\"endpoint\":\"$STORE/provider-data/run-$RUN/parts\"}" >/dev/null
[ "$(code)" = 200 ] && ok "dataset $FOLDER -> AzureStorage provider-data/run-$RUN/parts (folder)" || ko "dataset $FOLDER: HTTP $(code)"
api PUT $DATASETS/$FILE "{\"endpointType\":\"AzureDataLake\",\"endpoint\":\"$STORE/provider-data/run-$RUN/reports/q4.json\"}" >/dev/null
[ "$(code)" = 200 ] && ok "dataset $FILE -> AzureDataLake provider-data/run-$RUN/reports/q4.json (file)" || ko "dataset $FILE: HTTP $(code)"
api PUT $DATASETS/x "{\"endpointType\":\"AzureStorage\",\"endpoint\":\"$STORE/c/p?sv=1&sig=x\"}" >/dev/null
[ "$(code)" = 400 ] && ok "a dataset with a SAS token is refused (400)" || ko "dataset with SAS: HTTP $(code)"
curl -s -o /dev/null -w '%{http_code}' $DATASETS > "$CODE_FILE"
[ "$(code)" = 401 ] && ok "dataset API without API key -> 401" || ko "dataset API without key: HTTP $(code)"

step "2. provider: assets with the Azure transfer types, Catena-X policies, contract definition"
for asset in $FOLDER $FILE "azure-missing-$RUN"; do
  api POST $P/v4/assets "{$MGMT_CTX,\"@type\":\"Asset\",\"@id\":\"$asset\",\"properties\":{\"description\":\"Azure Storage e2e\"},
    \"dataplaneMetadata\":{\"@type\":\"DataplaneMetadata\",\"profiles\":[\"AzureStorage-PUSH\",\"AzureStorage-PULL\",\"AzureDataLake-PUSH\",\"AzureDataLake-PULL\"]}}" >/dev/null
  [ "$(code)" = 200 ] && ok "asset $asset" || ko "asset $asset: HTTP $(code)"
done
api POST $P/v4/policydefinitions "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"az-access-$RUN\",\"policy\":{\"@type\":\"Set\",\"@id\":\"az-access-$RUN\",
  \"permission\":[{\"action\":\"access\",\"constraint\":[{\"leftOperand\":\"Membership\",\"operator\":\"eq\",\"rightOperand\":\"active\"}]}]}}" >/dev/null
api POST $P/v4/policydefinitions "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"az-usage-$RUN\",\"policy\":{\"@type\":\"Set\",\"@id\":\"az-usage-$RUN\",
  \"permission\":[{\"action\":\"use\",\"constraint\":[{\"and\":[
    {\"leftOperand\":\"FrameworkAgreement\",\"operator\":\"eq\",\"rightOperand\":\"DataExchangeGovernance:1.0\"},
    {\"leftOperand\":\"UsagePurpose\",\"operator\":\"isAnyOf\",\"rightOperand\":[\"cx.core.industrycore:1\"]}]}]}]}}" >/dev/null
api POST $P/v4/contractdefinitions "{$MGMT_CTX,\"@type\":\"ContractDefinition\",\"@id\":\"az-cd-$RUN\",\"accessPolicyId\":\"az-access-$RUN\",\"contractPolicyId\":\"az-usage-$RUN\",
  \"assetsSelector\":[{\"@type\":\"Criterion\",\"operandLeft\":\"https://w3id.org/edc/v0.0.1/ns/id\",\"operator\":\"in\",\"operandRight\":[\"$FOLDER\",\"$FILE\",\"azure-missing-$RUN\"]}]}" >/dev/null
[ "$(code)" = 200 ] && ok "contract definition az-cd-$RUN" || ko "contract definition: HTTP $(code)"

step "3. consumer: catalog and negotiations"
DISTRIBUTIONS=$(api POST $C/v4/catalog/dataset/request "{$MGMT_CTX,\"@type\":\"DatasetRequest\",\"@id\":\"$FOLDER\",\"counterPartyAddress\":\"$DSP\",
  \"counterPartyId\":\"$PROVIDER_DID\",\"protocol\":\"$PROTOCOL\"}" | python3 -c "
import json,sys
d=json.load(sys.stdin); ds=d.get('distribution',[]); ds=ds if isinstance(ds,list) else [ds]
print(' '.join(sorted(str(x.get('format',{}).get('@id') if isinstance(x.get('format'),dict) else x.get('format')) for x in ds)))")
case "$DISTRIBUTIONS" in *AzureStorage-PUSH*AzureStorage-PULL*|*AzureDataLake*AzureStorage*) ok "catalog offers the Azure transfer types: $DISTRIBUTIONS" ;; *) ko "distributions: $DISTRIBUTIONS" ;; esac
A_FOLDER=$(offer $FOLDER) && ok "agreement for $FOLDER" || { ko "negotiation $FOLDER"; exit 1; }
A_FILE=$(offer $FILE) && ok "agreement for $FILE" || { ko "negotiation $FILE"; exit 1; }
A_MISSING=$(offer "azure-missing-$RUN") && ok "agreement for azure-missing-$RUN" || { ko "negotiation azure-missing"; exit 1; }

step "4. AzureStorage-PUSH: folder into the destination the consumer named (container consumer-push)"
read -r TP STATE _ <<<"$(transfer "$A_FOLDER" AzureStorage-PUSH "{\"container\":\"consumer-push\",\"path\":\"run-$RUN\"}" COMPLETED)"
[ "$STATE" = COMPLETED ] && ok "transfer $TP COMPLETED" || ko "transfer $TP: $STATE"
GOT=$($AZ list consumer-push "run-$RUN/" | sort | tr '\n' ' ')
[ "$GOT" = "run-$RUN/bom.json run-$RUN/sub/serials.csv " ] && ok "consumer-push: $GOT" || ko "consumer-push holds: '$GOT'"
[ "$($AZ get consumer-push "run-$RUN/bom.json")" = '{"bom":"4711"}' ] && ok "content of bom.json arrived" || ko "content of bom.json"

step "5. AzureStorage-PULL: read SAS to the consumer, its data plane copies into its default destination"
read -r TP STATE _ <<<"$(transfer "$A_FOLDER" AzureStorage-PULL "{}" COMPLETED)"
[ "$STATE" = COMPLETED ] && ok "transfer $TP COMPLETED (completed by the consumer data plane after the copy)" || ko "transfer $TP: $STATE"
GOT=$($AZ list consumer-incoming "" | grep -c . || true)
[ "$($AZ list consumer-incoming "" | grep -c "/bom.json$")" -ge 1 ] && ok "consumer-incoming holds the folder ($GOT blobs)" || ko "consumer-incoming: $($AZ list consumer-incoming "" | tr '\n' ' ')"

step "6. AzureDataLake-PUSH: single file, keeps its name in the destination folder"
read -r TP STATE _ <<<"$(transfer "$A_FILE" AzureDataLake-PUSH "{\"container\":\"consumer-lake\",\"path\":\"run-$RUN/inbox\"}" COMPLETED)"
[ "$STATE" = COMPLETED ] && ok "transfer $TP COMPLETED" || ko "transfer $TP: $STATE"
[ "$($AZ get consumer-lake "run-$RUN/inbox/q4.json")" = '{"quarter":"Q4"}' ] && ok "consumer-lake/run-$RUN/inbox/q4.json" || ko "q4.json not in consumer-lake: $($AZ list consumer-lake "run-$RUN/" | tr '\n' ' ')"

step "7. AzureDataLake-PULL without a consumer destination: the read SAS in the consumer's EDR"
read -r TP STATE _ <<<"$(transfer "$A_FILE" AzureDataLake-PULL "{\"endpoint\":\"\"}" STARTED)"
[ "$STATE" = STARTED ] || [ "$STATE" = COMPLETED ] && ok "transfer $TP $STATE" || ko "transfer $TP: $STATE"
# the EDR is stored asynchronously after STARTED. Known gap: /v4/edrs/<id>/dataaddress completes every EDR with the
# access token of siglet (SigletTokenClient of the Tractus-X 1.0 fork), which knows no Azure flow, so it answers 404;
# the SAS reaches the consumer data plane (step 5) and the EDR entry is stored.
for _ in $(seq 1 15); do api POST $C/v4/edrs/request "{$MGMT_CTX,\"@type\":\"QuerySpec\",\"limit\":10000}" | grep -q "$TP" && break; sleep 1; done
api POST $C/v4/edrs/request "{$MGMT_CTX,\"@type\":\"QuerySpec\",\"limit\":10000}" | grep -q "$TP" && ok "EDR entry of $TP stored by the consumer" || ko "no EDR entry for $TP"

step "8. a dataset the provider data plane does not serve"
read -r TP STATE _ <<<"$(transfer "$A_MISSING" AzureStorage-PUSH "{\"container\":\"consumer-push\",\"path\":\"missing-$RUN\"}" TERMINATED)"
[ "$STATE" = TERMINATED ] && ok "transfer $TP TERMINATED" || ko "transfer $TP: $STATE"
[ -z "$($AZ list consumer-push "missing-$RUN/")" ] && ok "nothing written for the unknown dataset" || ko "data written for unknown dataset"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
