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
# The participant "plain" (BPNL000000000004): the upstream EDC control plane image with the Tractus-X profile
# (tractusx-profile/), next to the Tractus-X EDC 1.0 connectors of this stack. Needs the stack started (./stack.sh up).
#
#   ./plain.sh up      onboard (IdentityHub, issuer, BDRS), start database migrations and runtime, create the
#                      participant context, check the Catena-X policy set (loaded from configuration), seed the
#                      demo partners, partner groups and offers
#   ./plain.sh test    policy unit tests (POST /v5/celexpressions/test) and the gate (plain-e2e.sh)
#   ./plain.sh token   print a Management API v5 token (scope management-api:admin)
#   ./plain.sh down    stop and remove the containers of plain (keeps its database and onboarding)
#   ./plain.sh purge   down, then drop the database (the onboarding in IdentityHub stays)
#
# Local test credentials only.
set -euo pipefail
cd "$(dirname "$0")"

DC="docker --context orbstack compose -f docker-compose.yml -f compose.plain.yml --profile plain"
SU='c3VwZXItdXNlcg==.c3VwZXItc2VjcmV0LWtleQo='   # base64(super-user).secret, local only
IH=http://localhost:17081/api/identity
ISSUER_ADMIN=http://localhost:${ISSUER_ADMIN_PORT:-10013}/api/admin
BDRS_MGMT=http://localhost:18581/api/management
ISSUER_DID='did:web:issuerservice%3A10016:issuer'
CTX=plain
BPN=BPNL000000000004
DID='did:web:identityhub%3A7083:plain'
PROFILE=tractusx   # edc.dataspace.profiles.tractusx.name in tractusx-profile/profile.env
DSP="http://plain:8082/api/dsp/$CTX/$PROFILE"
export MGMT_URL=http://localhost:49181/api/mgmt
MGMT_CTX='"@context":["https://w3id.org/edc/connector/management/v2"]'
# the JSON schemas of the profile (as Tractus-X EDC) want the short Catena-X terms, no full IRIs, and an @id on the policy
POLICY_CTX='"@context":["https://w3id.org/edc/connector/management/v2","https://w3id.org/catenax/2025/9/policy/context.jsonld"]'

log() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
ok() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$*"; exit 1; }
token() { python3 tools/mgmt-token.py token; }

# v5 METHOD PATH [BODY]: prints the HTTP code, the body goes to $V5_OUT
V5_OUT=$(mktemp); trap 'rm -f "$V5_OUT"' EXIT
v5() {
  if [ $# -ge 3 ]; then
    curl -s -o "$V5_OUT" -w '%{http_code}' -X "$1" "$MGMT_URL$2" -H "authorization: Bearer $MGMT_TOKEN" -H 'content-type: application/json' -d "$3"
  else
    curl -s -o "$V5_OUT" -w '%{http_code}' -X "$1" "$MGMT_URL$2" -H "authorization: Bearer $MGMT_TOKEN"
  fi
}
# upsert PATH ID BODY: POST, or PUT on PATH/ID when it exists
upsert() {
  local code
  code=$(v5 POST "$1" "$3")
  [ "$code" = 409 ] && code=$(v5 PUT "$1/$2" "$3")
  # assets and contract definitions are updated with a PUT on the collection
  [ "$code" = 405 ] && code=$(v5 PUT "$1" "$3")
  case $code in 200|204) ok "$1/$2" ;; *) fail "$1/$2: HTTP $code $(head -c 300 "$V5_OUT")" ;; esac
}

onboard() {
  log "onboarding $CTX ($BPN) in IdentityHub, issuer and BDRS"
  if [ -s ".secrets/$CTX" ] && curl -sf "$IH/v1/participants/$CTX" -H "x-api-key: $SU" >/dev/null; then
    ok "already onboarded (STS secret in .secrets/$CTX)"
    dsp_endpoint
    return
  fi
  # without the STS client secret the participant is recreated: new keys, new DID document
  curl -s -o /dev/null -X DELETE "$IH/v1/participants/$CTX" -H "x-api-key: $SU" || true
  local resp
  resp=$(curl -sf -X POST "$IH/v1/participants" -H "x-api-key: $SU" -H 'content-type: application/json' -d '{
   "participantContextId":"'$CTX'","did":"'$DID'","active":true,"provisionStsAccount":true,
   "keys":[{"keyId":"'$DID'#key-1","privateKeyAlias":"'$CTX'-private-key","keyGeneratorParams":{"algorithm":"EC","curve":"secp256r1"},"active":true}],
   "serviceEndpoints":[{"id":"'$DID'#credential-service","type":"CredentialService","serviceEndpoint":"http://identityhub:7082/api/credentials/v1/participants/'$CTX'"},
                       {"id":"'$DID'#dsp","type":"DataService","serviceEndpoint":"'$DSP'"}]}') || fail "IdentityHub participant"
  mkdir -p .secrets && chmod 700 .secrets
  printf '%s' "$resp" | python3 -c 'import json,sys; print(json.load(sys.stdin)["clientSecret"], end="")' > ".secrets/$CTX"
  chmod 600 ".secrets/$CTX"
  curl -sf -X POST "$IH/v1/participants/$CTX/dids/publish" -H "x-api-key: $SU" -H 'content-type: application/json' -d '{"did":"'$DID'"}' >/dev/null
  ok "IdentityHub: participant context, keys, STS account, DID $DID published"

  curl -s -o /dev/null -X POST "$ISSUER_ADMIN/v1/participants/issuer/holders" -H "x-api-key: $SU" -H 'content-type: application/json' \
    -d '{"holderId":"'$DID'","did":"'$DID'","name":"'$CTX'","properties":{}}'
  docker --context orbstack compose exec -T postgres psql -q -U issuer -d issuer -c "INSERT INTO custom_attestation_claims VALUES
    ('$DID','$BPN','Catena-X','$BPN','UseCaseFramework','DataExchangeGovernance','https://example.org/temp-1','1.0')
    ON CONFLICT (holder_id) DO NOTHING" >/dev/null
  ok "issuer: holder, attestation claims for $BPN"

  curl -sf -X POST "$IH/v1/participants/$CTX/credentials/request" -H "x-api-key: $SU" -H 'content-type: application/json' -d '{
    "issuerDid":"'$ISSUER_DID'","credentials":[
     {"format":"VC2_0_JOSE","type":"MembershipCredential","id":"membership-credential"},
     {"format":"VC2_0_JOSE","type":"BpnCredential","id":"bpn-credential"},
     {"format":"VC2_0_JOSE","type":"DataExchangeGovernanceCredential","id":"dataexchangegovernance-credential"}]}' >/dev/null
  local n=0
  for _ in $(seq 1 30); do
    n=$(curl -sf "$IH/v1/participants/$CTX/credentials" -H "x-api-key: $SU" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')
    [ "$n" -ge 3 ] && break; sleep 2
  done
  [ "$n" -ge 3 ] && ok "IdentityHub: $n credentials issued and stored" || fail "credentials not issued"

  curl -s -o /dev/null -X POST "$BDRS_MGMT/bpn-directory" -H 'x-api-key: password' -H 'content-type: application/json' -d '{"bpn":"'$BPN'","did":"'$DID'"}'
  ok "BDRS: $BPN -> $DID (for the Tractus-X connectors)"
}

# the DataService entry of the DID document follows the DSP address (e.g. after a profile rename)
dsp_endpoint() {
  local did64 cur
  did64=$(printf '%s' "$DID" | base64 | tr '+/' '-_' | tr -d '=')
  cur=$(curl -sf -X POST "$IH/v1/participants/$CTX/dids/query" -H "x-api-key: $SU" -H 'content-type: application/json' -d '{}' |
    python3 -c 'import json,sys; print(next((s["serviceEndpoint"] for d in json.load(sys.stdin) for s in d.get("service",[]) if s["type"]=="DataService"),""))')
  [ "$cur" = "$DSP" ] && { ok "DID document: DataService $DSP"; return; }
  curl -sf -X PATCH "$IH/v1/participants/$CTX/dids/$did64/endpoints?autoPublish=true" -H "x-api-key: $SU" -H 'content-type: application/json' \
    -d '{"id":"'$DID'#dsp","type":"DataService","serviceEndpoint":"'$DSP'"}' >/dev/null || fail "DID document: DataService endpoint"
  ok "DID document: DataService now $DSP (was ${cur:-none})"
}

start() {
  log "runtime: upstream EDC image, Tractus-X profile, PostgreSQL with versioned migrations"
  [ -s .secrets/plain-mgmt-key.pem ] || python3 tools/mgmt-token.py init
  ok "Management API issuer: .secrets/plain-mgmt-key.pem, JWKS in .secrets/plain-jwks"
  docker --context orbstack exec -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN=root "$($DC ps -q vault)" \
    vault kv put secret/plain-sts-client-secret content="$(cat ".secrets/$CTX")" >/dev/null
  ok "vault: plain-sts-client-secret"
  $DC up -d plain >/dev/null 2>&1 || { $DC logs --tail 30 plain-migrations plain 2>&1 | tail -30; fail "compose up"; }
  ok "migrations: $($DC logs plain-migrations 2>&1 | grep -oE 'Successfully applied [0-9]+ migrations?[^"]*|Schema .* is up to date[^"]*' | tail -1)"
  # readiness, not /api/check/health: that one answers 404 with the PostgreSQL feature (see compose.plain.yml)
  for _ in $(seq 1 60); do curl -sf http://localhost:49180/api/check/readiness >/dev/null && break; sleep 2; done
  curl -sf http://localhost:49180/api/check/readiness >/dev/null || fail "plain not ready"
  ok "plain ready"
}

participant() {
  log "participant context $CTX (Management API v5)"
  MGMT_TOKEN=$(token)
  # bodies go through variables: bash 3.2 (macOS) brace-expands a JSON literal inside "$(...)"
  local body code
  if [ "$(v5 GET /v5/participants/$CTX)" = 404 ]; then
    body="{$MGMT_CTX,\"@type\":\"ParticipantContext\",\"@id\":\"$CTX\",\"identity\":\"$DID\",\"properties\":{}}"
    code=$(v5 POST /v5/participants "$body")
    [ "$code" = 200 ] || fail "create participant context: HTTP $code $(head -c 300 "$V5_OUT")"
    ok "created"
  else
    ok "exists (persisted)"
  fi
  body="{$MGMT_CTX,\"@type\":\"ParticipantContextConfig\",\"entries\":{
    \"edc.participant.id\":\"$DID\",\"edc.iam.issuer.id\":\"$DID\",
    \"edc.iam.sts.oauth.token.url\":\"http://identityhub:7084/api/sts/token\",\"edc.iam.sts.oauth.client.id\":\"$DID\",
    \"edc.iam.sts.oauth.client.secret.alias\":\"plain-sts-client-secret\"},\"privateEntries\":{}}"
  code=$(v5 PUT /v5/participants/$CTX/config "$body")
  [ "$code" = 204 ] && ok "config: participant id, STS client" || fail "config: HTTP $code $(head -c 300 "$V5_OUT")"
  body="{$MGMT_CTX,\"@type\":\"AssociateDataspaceProfile\",\"profiles\":[\"$PROFILE\"]}"
  code=$(v5 PUT /v5/participants/$CTX/profiles "$body")
  [ "$code" = 204 ] && ok "dataspace profile $PROFILE (Tractus-X profile) associated" || fail "profiles: HTTP $code $(head -c 300 "$V5_OUT")"
  body="{$MGMT_CTX,\"dataplaneId\":\"siglet-plain\",\"endpoint\":\"http://siglet-plain:8081/api/v1/$CTX/dataflows\",\"profiles\":[\"HttpData-PULL\"]}"
  code=$(v5 PUT /v5/participants/$CTX/dataplanes "$body")
  [ "$code" = 200 ] && ok "data plane siglet-plain (HttpData-PULL)" || fail "dataplanes: HTTP $code $(head -c 300 "$V5_OUT")"
}

seed() {
  log "Catena-X policy set: loaded from configuration (tractusx-profile/policies/cx-policy.properties)"
  MGMT_TOKEN=$(token) tractusx-profile/seed.py check | sed 's/^/  /' || fail "CEL expressions not as configured"

  log "demo data: partner groups, partners, offers"
  MGMT_TOKEN=$(token)
  local p=/v5/participants/$CTX
  upsert $p/partnergroups tier1 "{$MGMT_CTX,\"@type\":\"PartnerGroup\",\"@id\":\"tier1\",\"name\":\"tier1\",\"description\":\"Tier-1 suppliers\"}"
  upsert $p/partnergroups tier2 "{$MGMT_CTX,\"@type\":\"PartnerGroup\",\"@id\":\"tier2\",\"name\":\"tier2\",\"description\":\"Tier-2 suppliers\"}"
  upsert $p/partners consumer "{$MGMT_CTX,\"@type\":\"Partner\",\"@id\":\"consumer\",\"identity\":\"did:web:identityhub%3A7083:consumer\",\"name\":\"Consumer (Alice)\",\"properties\":{\"bpn\":\"BPNL000000000002\"},\"groupIds\":[\"tier1\"]}"
  upsert $p/partners partner "{$MGMT_CTX,\"@type\":\"Partner\",\"@id\":\"partner\",\"identity\":\"did:web:identityhub%3A7083:partner\",\"name\":\"Partner (Charlie)\",\"properties\":{\"bpn\":\"BPNL000000000003\"},\"groupIds\":[\"tier2\"]}"

  # access policies use the Catena-X action "access", usage policies the ODRL action "use" (as Tractus-X EDC requires)
  # offer 1: Membership and a BPN list (two entries: the list form, not the compacted string)
  upsert $p/assets plain-asset-1 "{$MGMT_CTX,\"@type\":\"Asset\",\"@id\":\"plain-asset-1\",\"properties\":{\"description\":\"plain: Membership and BPN list\"},
    \"dataAddress\":{\"@type\":\"DataAddress\",\"type\":\"HttpData\",\"baseUrl\":\"http://backend:8080/plain\"}}"
  upsert $p/policydefinitions cx-access-bpn "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"cx-access-bpn\",\"policy\":{\"@type\":\"Set\",\"@id\":\"cx-access-bpn-policy\",\"permission\":[{\"action\":\"access\",
    \"constraint\":[{\"@type\":\"LogicalConstraint\",\"and\":[{\"leftOperand\":\"Membership\",\"operator\":\"eq\",\"rightOperand\":\"active\"},
    {\"leftOperand\":\"BusinessPartnerNumber\",\"operator\":\"isAnyOf\",\"rightOperand\":[\"BPNL000000000001\",\"BPNL000000000002\"]}]}]}]}}"
  # offer 2: partner group tier1
  upsert $p/assets plain-asset-tier1 "{$MGMT_CTX,\"@type\":\"Asset\",\"@id\":\"plain-asset-tier1\",\"properties\":{\"description\":\"plain: partner group tier1\"},
    \"dataAddress\":{\"@type\":\"DataAddress\",\"type\":\"HttpData\",\"baseUrl\":\"http://backend:8080/plain/tier1\"}}"
  upsert $p/policydefinitions cx-access-tier1 "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"cx-access-tier1\",\"policy\":{\"@type\":\"Set\",\"@id\":\"cx-access-tier1-policy\",\"permission\":[{\"action\":\"access\",
    \"constraint\":[{\"@type\":\"LogicalConstraint\",\"and\":[{\"leftOperand\":\"Membership\",\"operator\":\"eq\",\"rightOperand\":\"active\"},
    {\"leftOperand\":\"BusinessPartnerGroup\",\"operator\":\"isAnyOf\",\"rightOperand\":[\"tier1\"]}]}]}]}}"
  # usage policy of both: Catena-X framework agreement, purpose, usage end, contract terms
  upsert $p/policydefinitions cx-usage "{$POLICY_CTX,\"@type\":\"PolicyDefinition\",\"@id\":\"cx-usage\",\"policy\":{\"@type\":\"Set\",\"@id\":\"cx-usage-policy\",\"permission\":[{\"action\":\"use\",
    \"constraint\":[{\"@type\":\"LogicalConstraint\",\"and\":[
      {\"leftOperand\":\"FrameworkAgreement\",\"operator\":\"eq\",\"rightOperand\":\"DataExchangeGovernance:1.0\"},
      {\"leftOperand\":\"UsagePurpose\",\"operator\":\"isAnyOf\",\"rightOperand\":[\"cx.core.industrycore:1\"]},
      {\"leftOperand\":\"ContractReference\",\"operator\":\"isAllOf\",\"rightOperand\":[\"x12345\"]},
      {\"leftOperand\":\"DataUsageEndDate\",\"operator\":\"eq\",\"rightOperand\":\"2099-12-31T23:59:59Z\"}]}]}]}}"
  upsert $p/contractdefinitions cx-def-bpn "{$MGMT_CTX,\"@type\":\"ContractDefinition\",\"@id\":\"cx-def-bpn\",\"accessPolicyId\":\"cx-access-bpn\",\"contractPolicyId\":\"cx-usage\",
    \"assetsSelector\":[{\"@type\":\"Criterion\",\"operandLeft\":\"https://w3id.org/edc/v0.0.1/ns/id\",\"operator\":\"=\",\"operandRight\":\"plain-asset-1\"}]}"
  upsert $p/contractdefinitions cx-def-tier1 "{$MGMT_CTX,\"@type\":\"ContractDefinition\",\"@id\":\"cx-def-tier1\",\"accessPolicyId\":\"cx-access-tier1\",\"contractPolicyId\":\"cx-usage\",
    \"assetsSelector\":[{\"@type\":\"Criterion\",\"operandLeft\":\"https://w3id.org/edc/v0.0.1/ns/id\",\"operator\":\"=\",\"operandRight\":\"plain-asset-tier1\"}]}"
}

case "${1:-}" in
  up) onboard; start; participant; seed; log "plain is up: Management API v5 on $MGMT_URL (./plain.sh token), DSP $DSP" ;;
  test)
    log "policy unit tests (CEL engine of the running image)"
    MGMT_TOKEN=$(token) tractusx-profile/seed.py test | grep -E '✗|cases pass' | sed 's/^/  /'
    ./plain-e2e.sh ;;
  token) token ;;
  down) $DC rm -sf plain plain-jwks siglet-plain plain-migrations plain-db >/dev/null 2>&1; ok "plain stopped and removed" ;;
  purge)
    $DC rm -sf plain plain-jwks siglet-plain plain-migrations plain-db >/dev/null 2>&1
    docker --context orbstack compose exec -T postgres psql -q -U postgres -c "DROP DATABASE IF EXISTS plain" >/dev/null
    ok "plain removed, database dropped" ;;
  *) sed -n '13,24p' "$0"; exit 1 ;;
esac
