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
# Runs the official Eclipse DCP TCK (https://github.com/eclipse-dataspacetck/dcp-tck) as a protocol peer against this
# stack's IdentityHub and IssuerService (EDC 1.0.0-RC9), in memory, with the hooks IdentityHub's own TCK tests install
# (runtimes/identity-hub-tck, runtimes/issuerservice-tck). See docker-compose.dcp-tck.yml. Independent of the running
# tractus-x-edc-1-0 stack: its own compose project (tractus-x-edc-1-0-dcp-tck) and network.
#
# Three of the TCK's test packages, each one run of the TCK container:
#   presentation.cs   Credential Service, Verifiable Presentation Protocol (the TCK queries), against identityhub-tck
#   issuance.cs       Credential Service, Credential Issuance Protocol (the TCK issues), against identityhub-tck
#   issuance.issuer   Issuer Service, Credential Issuance Protocol (the TCK is the holder), against issuerservice-tck
#
#   ./dcp-tck.sh                          build the two jars, run all three packages, clean up
#   PACKAGES=presentation.cs ./dcp-tck.sh
#   DCP_TCK_VERSION=1.2.1 ./dcp-tck.sh
#   KEEP=1 ./dcp-tck.sh                   leave the compose project up to look at it
#
# Logs: logs/dcp-tck-<timestamp>/ (one per package, plus both runtimes).
# Exit code: 0 when every test passed, 1 when any failed, 2 when a run never finished (its log has no
# "Test run complete") or a runtime did not come up.
set -euo pipefail
cd "$(dirname "$0")"

ROOT=$(pwd)
LOG_DIR="$ROOT/logs/dcp-tck-$(date +%Y%m%d-%H%M%S)"
read -r -a PACKAGES <<<"${PACKAGES:-presentation.cs issuance.cs issuance.issuer}"
# The release pinned in docker-compose.dcp-tck.yml, unless overridden.
DCP_TCK_VERSION="${DCP_TCK_VERSION:-$(sed -n 's/.*dcp-tck-runtime:${DCP_TCK_VERSION:-\([^}]*\)}.*/\1/p' docker-compose.dcp-tck.yml)}"
[ -n "$DCP_TCK_VERSION" ] || { echo "No dcp-tck version in docker-compose.dcp-tck.yml" >&2; exit 2; }
export DCP_TCK_VERSION
export DCP_TCK_CORRELATION_ID="${DCP_TCK_CORRELATION_ID:-tractus-x-edc-1-0-dcp-tck}"
COMPOSE=(docker --context orbstack compose -f "$ROOT/docker-compose.dcp-tck.yml")
RUNTIMES=(identityhub-tck issuerservice-tck)

mkdir -p "$LOG_DIR"

save_runtime_logs() {
  for runtime in "${RUNTIMES[@]}"; do
    "${COMPOSE[@]}" logs --no-color "$runtime" >"$LOG_DIR/$runtime.log" 2>&1 || true
  done
}
cleanup() {
  save_runtime_logs
  if [ "${KEEP:-0}" != "1" ]; then
    "${COMPOSE[@]}" --profile tck down -v --remove-orphans >/dev/null 2>&1 || true
  fi
}

echo "Building the identity-hub-tck and issuerservice-tck jars ..."
(cd runtimes && ./gradlew -q :identity-hub-tck:shadowJar :issuerservice-tck:shadowJar)

trap cleanup EXIT
echo "Starting ${RUNTIMES[*]} ..."
# a fresh start: the hooks create their participant contexts, and write their STS clients, when the runtime starts
"${COMPOSE[@]}" --profile tck down -v --remove-orphans >/dev/null 2>&1 || true
if ! "${COMPOSE[@]}" up -d --wait "${RUNTIMES[@]}"; then
  echo "A runtime did not become healthy; see $LOG_DIR" >&2
  exit 2
fi

# The STS client a runtime made for its participant when it started; the TCK asks it for the ID tokens it sends to
# that runtime.
STS_CLIENT_ID=""
STS_CLIENT_SECRET=""
read_sts() {
  local env
  env="$("${COMPOSE[@]}" exec -T "$1" cat /tmp/dcp-tck-sts.properties 2>/dev/null || true)"
  STS_CLIENT_ID="$(printf '%s\n' "$env" | sed -n 's/^DCP_TCK_STS_CLIENT_ID=//p')"
  STS_CLIENT_SECRET="$(printf '%s\n' "$env" | sed -n 's/^DCP_TCK_STS_CLIENT_SECRET=//p')"
  if [ -z "$STS_CLIENT_ID" ] || [ -z "$STS_CLIENT_SECRET" ]; then
    echo "$1 wrote no STS client; see $LOG_DIR/$1.log" >&2
    exit 2
  fi
}

status=0
for pkg in "${PACKAGES[@]}"; do
  log="$LOG_DIR/$pkg.log"
  # Settings as IdentityHub's own TCK tests (DcpPresentationFlowWithDockerTest and DcpIssuerIssuanceFlowWithDockerTest
  # at v1.0.0-RC8), with compose hostnames. The TCK answers on 8080 under the name dcp-tck.
  case "$pkg" in
    presentation.cs | issuance.cs)
      read_sts identityhub-tck
      sut=(
        -e "dataspacetck.did.holder=did:web:identityhub-tck%3A7083:holder"
        -e "dataspacetck.did.issuer=did:web:dcp-tck%3A8080:issuer"
        -e "dataspacetck.sts.url=http://identityhub-tck:9292/api/sts"
        -e "dataspacetck.vc.scope.membershipcredential=org.eclipse.dspace.dcp.vc.type:MembershipCredential:read"
        -e "dataspacetck.vc.scope.sensitivedatacredential=org.eclipse.dspace.dcp.vc.type:SensitiveDataCredential:read"
        -e "dataspacetck.vc.scope.someothercredential=org.eclipse.dspace.dcp.vc.type:SomeOtherCredential:read"
      ) ;;
    issuance.issuer)
      read_sts issuerservice-tck
      sut=(
        -e "dataspacetck.did.issuer=did:web:issuerservice-tck%3A7083:issuer"
        -e "dataspacetck.sts.url=http://issuerservice-tck:9292/api/sts"
      ) ;;
    *)
      echo "unknown package $pkg (presentation.cs, issuance.cs or issuance.issuer)" >&2
      exit 2 ;;
  esac
  echo "Running dcp-tck $DCP_TCK_VERSION, package $pkg ..."
  "${COMPOSE[@]}" --profile tck run --rm --name dcp-tck \
    -e "dataspacetck.callback.address=http://dcp-tck:8080" \
    -e "dataspacetck.host=0.0.0.0" \
    -e "dataspacetck.port=8080" \
    -e "dataspacetck.launcher=org.eclipse.dataspacetck.dcp.system.DcpSystemLauncher" \
    -e "dataspacetck.sts.client.id=$STS_CLIENT_ID" \
    -e "dataspacetck.sts.client.secret=$STS_CLIENT_SECRET" \
    -e "dataspacetck.credentials.correlation.id=$DCP_TCK_CORRELATION_ID" \
    -e "dataspacetck.test.package=org.eclipse.dataspacetck.dcp.verification.$pkg" \
    "${sut[@]}" \
    dcp-tck >"$log" 2>&1 || true

  if ! grep -qi "test run complete" "$log"; then
    echo "  $pkg: the TCK did not finish; see $log" >&2
    status=2
    continue
  fi
  # The TCK logs "Started:" and then "SUCCESSFUL:" or another outcome for each test; a test that started and did not
  # succeed is a failure.
  started="$(grep -c 'Started: ' "$log" || true)"
  passed="$(grep -c 'SUCCESSFUL: ' "$log" || true)"
  echo "  $pkg: $passed of $started passed"
  if [ "$started" -eq 0 ] || [ "$passed" -ne "$started" ] || grep -qi "there were failing tests" "$log"; then
    grep -E '\] [A-Z]+: ' "$log" | grep -vE 'Started: |SUCCESSFUL: ' | sed 's/^/    /' || true
    [ "$status" -eq 0 ] && status=1
  fi
done

echo "Logs: $LOG_DIR"
exit "$status"
