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
# Local Tractus-X EDC 1.0 stack: start, onboard and stop.
#
#   ./stack.sh up       start the infrastructure, onboard provider, consumer and partner, start the three connectors
#   ./stack.sh status   what is running, credentials held, data planes registered
#   ./stack.sh partner  onboard and start the partner on a stack started without it
#   ./stack.sh dataplanes  register the data planes again (only needed with CONNECTOR_JAR=edc-runtime-memory.jar)
#   ./stack.sh down     stop and remove everything, databases and Vault included
#
# The connectors run the fork's control plane with PostgreSQL and HashiCorp Vault
# (jars/edc-controlplane-postgresql-hashicorp-vault.jar); CONNECTOR_JAR=edc-runtime-memory.jar runs the in-memory one.
#
# Local test credentials only.
set -euo pipefail
cd "$(dirname "$0")"

DC="docker --context orbstack compose"
SU='c3VwZXItdXNlcg==.c3VwZXItc2VjcmV0LWtleQo='   # base64(super-user).secret, local only
IH=http://localhost:17081/api/identity
ISSUER_ID_API=http://localhost:10015/api/identity
ISSUER_ADMIN=http://localhost:${ISSUER_ADMIN_PORT:-10013}/api/admin
BDRS_MGMT=http://localhost:18581/api/management
ISSUER_CTX=issuer
ISSUER_DID='did:web:issuerservice%3A10016:issuer'
CX_CONTEXT='https://w3id.org/catenax/credentials/v1.0.0'

bpn() { case $1 in provider) echo BPNL000000000001 ;; consumer) echo BPNL000000000002 ;; partner) echo BPNL000000000003 ;; esac; }
mgmt() { case $1 in provider) echo http://localhost:19181/management ;; consumer) echo http://localhost:29181/management ;; partner) echo http://localhost:39181/management ;; esac; }
# provider (Bob), consumer (Alice), and partner (Charlie): a third participant nothing is released to (CX-0126 TC-17)
PARTICIPANTS="provider consumer partner"
export CONNECTOR_JAR=${CONNECTOR_JAR:-edc-controlplane-postgresql-hashicorp-vault.jar}
memory_runtime() { [ "$CONNECTOR_JAR" = edc-runtime-memory.jar ]; }

did() { echo "did:web:identityhub%3A7083:$1"; }
log() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
ok() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$*"; exit 1; }

# call METHOD URL [BODY] [extra curl args...]: prints the body, fails on HTTP >= 400 unless ALLOW is set
call() {
  local method=$1 url=$2 body=${3:-} out code
  shift 3 || shift $#
  out=$(mktemp)
  if [ -n "$body" ]; then
    code=$(curl -s -o "$out" -w '%{http_code}' -X "$method" "$url" -H 'content-type: application/json' "$@" -d "$body")
  else
    code=$(curl -s -o "$out" -w '%{http_code}' -X "$method" "$url" "$@")
  fi
  if [ "$code" -ge 400 ] && [ -z "${ALLOW:-}" ]; then
    echo "HTTP $code from $method $url: $(head -c 600 "$out")" >&2; rm -f "$out"; return 1
  fi
  cat "$out"; rm -f "$out"
}

wait_healthy() {
  local svc
  for svc in "$@"; do
    for _ in $(seq 1 90); do
      [ "$($DC ps --format '{{.Service}} {{.Health}}' | awk -v s="$svc" '$1==s{print $2}')" = healthy ] && break
      sleep 2
    done
    [ "$($DC ps --format '{{.Service}} {{.Health}}' | awk -v s="$svc" '$1==s{print $2}')" = healthy ] || fail "$svc not healthy"
    ok "$svc healthy"
  done
}

manifest() { # ctx did serviceEndpointsJson
  cat <<EOF
{"participantContextId":"$1","did":"$2","active":true,"provisionStsAccount":true,
 "keys":[{"keyId":"$2#key-1","privateKeyAlias":"$1-private-key","keyGeneratorParams":{"algorithm":"EC","curve":"secp256r1"},"active":true}],
 "serviceEndpoints":$3}
EOF
}

onboard_participant() { # ctx -> writes the STS client secret to .secrets/<ctx>
  local ctx=$1 d resp
  d=$(did "$ctx")
  local eps body
  # IdentityHub 1.0: service endpoint ids are URIs (DID URL with a fragment)
  eps='[{"id":"'"$d"'#credential-service","type":"CredentialService","serviceEndpoint":"http://identityhub:7082/api/credentials/v1/participants/'"$ctx"'"},'
  eps+='{"id":"'"$d"'#dsp","type":"DataService","serviceEndpoint":"http://'"$ctx"':8082/api/v1/dsp"}]'
  body=$(manifest "$ctx" "$d" "$eps")
  resp=$(call POST "$IH/v1/participants" "$body" -H "x-api-key: $SU")
  mkdir -p .secrets && chmod 700 .secrets
  printf '%s' "$resp" | python3 -c 'import json,sys; print(json.load(sys.stdin)["clientSecret"], end="")' > ".secrets/$ctx"
  chmod 600 ".secrets/$ctx"
  call POST "$IH/v1/participants/$ctx/dids/publish" "{\"did\":\"$d\"}" -H "x-api-key: $SU" >/dev/null
  ok "$ctx: participant context, keys, STS account, DID $d published"
}

onboard_issuer() {
  local eps body
  eps='[{"id":"'"$ISSUER_DID"'#issuer-service","type":"IssuerService","serviceEndpoint":"http://issuerservice:10012/api/issuance/v1/participants/'"$ISSUER_CTX"'"}]'
  body=$(manifest "$ISSUER_CTX" "$ISSUER_DID" "$eps")
  call POST "$ISSUER_ID_API/v1/participants" "$body" -H "x-api-key: $SU" >/dev/null
  # the IssuerService publishes the issuer's DID itself (it has no DID management API)
  ok "issuer: participant context, DID $ISSUER_DID published"

  call POST "$ISSUER_ADMIN/v1/participants/$ISSUER_CTX/attestations" \
    '{"id":"cx-attestation","attestationType":"database","configuration":{"dataSourceName":"customattestations","tableName":"custom_attestation_claims","columns":["holder_id","holder_identifier","member_of","bpn","group_name","use_case","contract_template","contract_version"]}}' \
    -H "x-api-key: $SU" >/dev/null
  ok "issuer: database attestation over custom_attestation_claims"

  creddef() { # id type mappingsJson
    call POST "$ISSUER_ADMIN/v1/participants/$ISSUER_CTX/credentialdefinitions" "{
      \"id\":\"$1\",\"credentialType\":\"$2\",\"attestations\":[\"cx-attestation\"],
      \"jsonSchema\":\"{}\",\"jsonSchemaUrl\":\"https://w3id.org/catenax/credentials/v1.0.0\",\"validity\":31536000,
      \"additionalContext\":[\"$CX_CONTEXT\"],\"rules\":[],\"mappings\":$3}" -H "x-api-key: $SU" >/dev/null
    ok "issuer: credential definition $2"
  }
  local subject='{"input":"holder_id","output":"credentialSubject.id","required":true},{"input":"holder_identifier","output":"credentialSubject.holderIdentifier","required":true}'
  creddef membership-credential MembershipCredential "[$subject,{\"input\":\"member_of\",\"output\":\"credentialSubject.memberOf\",\"required\":true}]"
  creddef bpn-credential BpnCredential "[$subject,{\"input\":\"bpn\",\"output\":\"credentialSubject.bpn\",\"required\":true}]"
  creddef dataexchangegovernance-credential DataExchangeGovernanceCredential "[$subject,
      {\"input\":\"group_name\",\"output\":\"credentialSubject.group\",\"required\":true},
      {\"input\":\"use_case\",\"output\":\"credentialSubject.useCase\",\"required\":true},
      {\"input\":\"contract_template\",\"output\":\"credentialSubject.contractTemplate\",\"required\":true},
      {\"input\":\"contract_version\",\"output\":\"credentialSubject.contractVersion\",\"required\":true}]"
}

register_holder() { # ctx
  local ctx=$1 d
  d=$(did "$ctx")
  call POST "$ISSUER_ADMIN/v1/participants/$ISSUER_CTX/holders" \
    "{\"holderId\":\"$d\",\"did\":\"$d\",\"name\":\"$ctx\",\"properties\":{}}" -H "x-api-key: $SU" >/dev/null
  $DC exec -T postgres psql -q -U issuer -d issuer -c "INSERT INTO custom_attestation_claims VALUES
      ('$d','$(bpn "$ctx")','Catena-X','$(bpn "$ctx")','UseCaseFramework','DataExchangeGovernance','https://example.org/temp-1','1.0')
      ON CONFLICT (holder_id) DO NOTHING" >/dev/null
  ok "$ctx: holder at the issuer, attestation claims for $(bpn "$ctx")"
}

request_credentials() { # ctx
  local ctx=$1
  call POST "$IH/v1/participants/$ctx/credentials/request" "{
    \"issuerDid\":\"$ISSUER_DID\",
    \"credentials\":[
      {\"format\":\"VC2_0_JOSE\",\"type\":\"MembershipCredential\",\"id\":\"membership-credential\"},
      {\"format\":\"VC2_0_JOSE\",\"type\":\"BpnCredential\",\"id\":\"bpn-credential\"},
      {\"format\":\"VC2_0_JOSE\",\"type\":\"DataExchangeGovernanceCredential\",\"id\":\"dataexchangegovernance-credential\"}]}" \
    -H "x-api-key: $SU" >/dev/null
  for _ in $(seq 1 30); do
    local n
    n=$(call GET "$IH/v1/participants/$ctx/credentials" "" -H "x-api-key: $SU" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))')
    [ "$n" -ge 3 ] && { ok "$ctx: $n credentials issued and stored"; return; }
    sleep 2
  done
  $DC logs --tail 40 identityhub issuerservice 2>&1 | grep -iE "warn|severe|error|issu" | tail -15 >&2 || true
  fail "$ctx: credentials not issued"
}

register_bpn() { # ctx
  ALLOW=1 call POST "$BDRS_MGMT/bpn-directory" "{\"bpn\":\"$(bpn "$1")\",\"did\":\"$(did "$1")\"}" -H 'x-api-key: password' >/dev/null
  ok "$1: BDRS $(bpn "$1") -> $(did "$1")"
}

# database of a connector in the stack's PostgreSQL (idempotent); the runtime migrates the schema itself (Flyway)
connector_db() { # ctx
  local ctx=$1 psql="$DC exec -T postgres psql -U postgres -q -tA"
  $psql -c "SELECT 1 FROM pg_roles WHERE rolname='$ctx'" | grep -q 1 || $psql -c "CREATE USER $ctx WITH PASSWORD '$ctx'"
  $psql -c "SELECT 1 FROM pg_database WHERE datname='$ctx'" | grep -q 1 || $psql -c "CREATE DATABASE $ctx OWNER $ctx"
  ok "$ctx: database $ctx"
}

# STS client secret of a connector into Vault (secret/<ctx>/sts-client-secret), read from stdin: never on a command line
connector_secret() { # ctx
  local ctx=$1
  $DC exec -T -e VAULT_ADDR=http://127.0.0.1:8200 -e VAULT_TOKEN=root vault \
    vault kv put "secret/$ctx/sts-client-secret" content=- < ".secrets/$ctx" >/dev/null
  ok "$ctx: STS client secret in Vault (secret/$ctx/sts-client-secret)"
}

write_connector_config() { # ctx
  local ctx=$1
  if ! memory_runtime; then connector_db "$ctx"; connector_secret "$ctx"; fi
  cat > "config/$ctx.properties" <<EOF
# generated by stack.sh: Tractus-X EDC 1.0 control plane of the $ctx (single participant runtime)
edc.participant.id=$(did "$ctx")
edc.participant.context.id=$ctx
tractusx.edc.participant.bpn=$(bpn "$ctx")
edc.iam.issuer.id=$(did "$ctx")
edc.hostname=$ctx
web.http.port=8080
web.http.path=/api
web.http.management.port=8081
web.http.management.path=/management
web.http.management.auth.type=tokenbased
web.http.management.auth.key=password
web.http.protocol.port=8082
web.http.protocol.path=/api/v1/dsp
web.http.control.port=8083
web.http.control.path=/control
web.http.version.port=8084
web.http.version.path=/version
web.http.signaling.port=8085
web.http.signaling.path=/api/signaling
edc.dsp.callback.address=http://$ctx:8082/api/v1/dsp
edc.iam.did.web.use.https=false
edc.iam.accesstoken.jti.validation=false
edc.iam.credential.revocation.mimetype=application/json
edc.iam.sts.oauth.token.url=http://identityhub:7084/api/sts/token
edc.iam.sts.oauth.client.id=$(did "$ctx")
edc.iam.sts.oauth.client.secret.alias=sts-client-secret
edc.iam.trustedissuer.issuer.id=$ISSUER_DID
tx.edc.iam.dcp.bdrs.server.url=http://bdrs:8082/api/directory
# the EDR API reads the access token of pull transfers from the data plane (siglet caches and renews it)
tx.edc.edr.dataplane.token.url=http://siglet-$ctx:8080
EOF
  if memory_runtime; then
    echo "tx.edc.vault.secrets=sts-client-secret:$(cat ".secrets/$ctx")" >> "config/$ctx.properties"
  else
    cat >> "config/$ctx.properties" <<EOF
edc.datasource.default.url=jdbc:postgresql://postgres:5432/$ctx
edc.datasource.default.user=$ctx
edc.datasource.default.password=$ctx
edc.vault.hashicorp.url=http://vault:8200
edc.vault.hashicorp.token=root
edc.vault.hashicorp.folder=$ctx
edc.vault.hashicorp.health.check.enabled=false
EOF
  fi
  chmod 600 "config/$ctx.properties"
}

register_dataplane() { # ctx
  local ctx=$1
  call PUT "$(mgmt "$ctx")/v4/dataplanes" "{
    \"@context\":[\"https://w3id.org/edc/connector/management/v2\"],
    \"dataplaneId\":\"siglet-$ctx\",\"endpoint\":\"http://siglet-$ctx:8081/api/v1/$ctx/dataflows\",
    \"profiles\":[\"HttpData-PULL\"]}" -H 'x-api-key: password' >/dev/null
  ok "$ctx: siglet-$ctx registered as data plane"
  # push transfers: siglet moves no data, tx-data-proxy does (see tx-data-proxy/proxy.py); the partner only pulls
  [ "$ctx" = partner ] && return 0
  call PUT "$(mgmt "$ctx")/v4/dataplanes" "{
    \"@context\":[\"https://w3id.org/edc/connector/management/v2\"],
    \"dataplaneId\":\"tx-pusher-$ctx\",\"endpoint\":\"http://tx-data-proxy:8080/signaling/$ctx\",
    \"profiles\":[\"HttpData-PUSH\"]}" -H 'x-api-key: password' >/dev/null
  ok "$ctx: tx-data-proxy registered as push data plane"
  # Azure Blob Storage and ADLS Gen2 (runtimes/azure-dataplane, Azurite as the storage account)
  call PUT "$(mgmt "$ctx")/v4/dataplanes" "{
    \"@context\":[\"https://w3id.org/edc/connector/management/v2\"],
    \"dataplaneId\":\"azure-dataplane-$ctx\",\"endpoint\":\"http://azure-dataplane-$ctx:8083/api/signaling/v1/dataflows\",
    \"profiles\":[\"AzureStorage-PUSH\",\"AzureStorage-PULL\",\"AzureDataLake-PUSH\",\"AzureDataLake-PULL\"]}" -H 'x-api-key: password' >/dev/null
  ok "$ctx: azure-dataplane-$ctx registered as Azure Storage data plane"
}

up() {
  [ -f runtimes/identity-hub/build/libs/identity-hub.jar ] || (cd runtimes && ./gradlew -q shadowJar)
  [ -f "jars/$CONNECTOR_JAR" ] || fail "copy $CONNECTOR_JAR of the edc-1.0.0 branch to jars/ (./gradlew :edc-controlplane:${CONNECTOR_JAR%.jar}:shadowJar)"
  log "infrastructure"
  $DC up -d >/dev/null
  wait_healthy postgres identityhub issuerservice bdrs
  log "issuer"
  onboard_issuer
  log "participants"
  for ctx in $PARTICIPANTS; do onboard_participant "$ctx"; register_holder "$ctx"; done
  log "credentials (DCP issuance; the 1.0 IssuerService signs VCDM 2.0 JOSE)"
  for ctx in $PARTICIPANTS; do request_credentials "$ctx"; done
  log "BPN directory"
  for ctx in $PARTICIPANTS; do register_bpn "$ctx"; done
  log "connectors"
  for ctx in $PARTICIPANTS; do write_connector_config "$ctx"; done
  # --no-deps: postgres and vault run and are healthy already. Without it, Compose on the GitHub runner recreated both
  # as dependencies of the connectors, and the dev-mode Vault lost the STS client secrets written above.
  $DC --profile connectors up -d --no-deps $PARTICIPANTS azurite azure-dataplane-provider azure-dataplane-consumer >/dev/null
  # shellcheck disable=SC2086
  wait_healthy $PARTICIPANTS azure-dataplane-provider azure-dataplane-consumer
  for ctx in $PARTICIPANTS; do register_dataplane "$ctx"; done
  log "ready"
  echo "  provider management  http://localhost:19181/management  (x-api-key: password)"
  echo "  consumer management  http://localhost:29181/management  (x-api-key: password)"
  echo "  partner management   http://localhost:39181/management  (x-api-key: password)"
  echo "  data proxy           http://localhost:19190/provider/..."
}

status() {
  $DC --profile connectors ps --format 'table {{.Service}}\t{{.State}}\t{{.Health}}'
  for ctx in $PARTICIPANTS; do
    echo "$ctx credentials: $(ALLOW=1 call GET "$IH/v1/participants/$ctx/credentials" "" -H "x-api-key: $SU" \
      | python3 -c 'import json,sys
try: print(", ".join(sorted(t for c in json.load(sys.stdin) for t in c["verifiableCredential"]["credential"]["type"] if t != "VerifiableCredential")))
except Exception as e: print("-")')"
    echo "$ctx data planes: $(ALLOW=1 call GET "$(mgmt "$ctx")/v4/dataplanes" "" -H 'x-api-key: password' | head -c 300)"
  done
}

down() {
  $DC --profile connectors --profile tck --profile ichub down -v --remove-orphans
  rm -rf .secrets config/provider.properties config/consumer.properties config/partner.properties
}

case "${1:-}" in
  up) up ;;
  status) status ;;
  down) down ;;
  # after in-memory connectors were recreated (they forget their data planes; with PostgreSQL they keep them)
  dataplanes) for ctx in $PARTICIPANTS; do register_dataplane "$ctx"; done ;;
  # after BDRS was recreated (the memory runtime forgets its BPN entries)
  bdrs) for ctx in $PARTICIPANTS; do register_bpn "$ctx"; done ;;
  # onboard the partner on a stack that was started before it existed
  partner)
    log "partner"
    onboard_participant partner; register_holder partner; request_credentials partner; register_bpn partner
    write_connector_config partner
    $DC up -d siglet-partner tx-data-proxy >/dev/null
    $DC --profile connectors up -d partner >/dev/null
    wait_healthy partner
    register_dataplane partner ;;
  *) echo "usage: $0 up|status|partner|dataplanes|bdrs|down"; exit 2 ;;
esac
