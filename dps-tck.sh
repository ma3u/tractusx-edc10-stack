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
# Runs the official Data Plane Signaling TCK (https://github.com/eclipse-dataspacetck/dps-tck, the release EDC
# 1.0.0-RC9 pins) against this stack's data planes. The TCK plays the control plane: it sends the signaling messages
# and takes the data planes' callbacks. Needs the running stack (./stack.sh up): the siglets use its vault.
#
#   siglet-provider, siglet-consumer   dataplane.pull, transfer type HttpData-PULL (the stack's siglets as they run)
#   siglet-http                        dataplane.http.pull, the HTTP pull and Token Renewal profile, against a
#                                      throwaway siglet whose endpoint type is the profile's IRI (the stack's siglets
#                                      say "HTTP")
#   tx-data-proxy                      dataplane.push, transfer type HttpData-PUSH, against a throwaway tx-data-proxy
#                                      with DPS_TCK_SENTINELS=true whose control plane is the TCK
#
# The control plane side of the TCK (CP_C, CP_P) runs in the fork: edc-tests/e2e/dps-tck-tests.
#
#   ./dps-tck.sh                     all four targets
#   TARGETS="tx-data-proxy" ./dps-tck.sh
#   KEEP=1 ./dps-tck.sh              leave the throwaway containers up
#
# Some siglet 0.1.7 cases fail for reasons outside this stack; they are listed in known() below with the reason and
# reported as KNOWN. Logs: logs/dps-tck-<timestamp>/.
# Exit code: 0 when every case passed or failed as KNOWN, 1 when any other case failed, 2 when a run never finished.
set -euo pipefail
cd "$(dirname "$0")"

DPS_TCK_VERSION="${DPS_TCK_VERSION:-1.3.3}"
IMAGE="eclipsedataspacetck/dps-tck-runtime:$DPS_TCK_VERSION"
NETWORK=tractus-x-edc-1-0_default
LOG_DIR="$(pwd)/logs/dps-tck-$(date +%Y%m%d-%H%M%S)"
read -r -a TARGETS <<<"${TARGETS:-siglet-provider siglet-consumer siglet-http tx-data-proxy}"
D=(docker --context orbstack)

# siglet 0.1.7 (also on main, 2026-12-07): cleanup_tokens ignores TokenNotFound from revoke_token, then calls
# token_store.remove_token, which fails with "Token not found" too: suspend or terminate of a flow without a token
# (a consumer flow after prepare, a terminate after suspend) answers 500.
SIGLET_TOKEN_BUG="siglet 0.1.7: suspend/terminate of a flow without a token answers 500 (cleanup_tokens)"
# The TCK cannot make a data plane go asynchronous or finish a pull by itself: it names sentinel agreements ("async",
# "complete") that a data plane under test has to honour through a test hook. siglet has none.
NO_HOOK="needs the TCK's sentinel hook (async or complete), which siglet does not have"
known() { # the reason a case is known to fail, or nothing
  case "$1" in
    DP_P_PULL:02-02|DP_C_PULL:01-02|DP_C_PULL:02-01|DP_C_PULL:02-02) echo "$SIGLET_TOKEN_BUG" ;;
    DP_P_PULL:04-01|DP_C_PULL:04-01|DP_C_PULL:03-01) echo "$NO_HOOK" ;;
  esac
}

cleanup() {
  [ -n "${KEEP:-}" ] && return
  "${D[@]}" rm -f dps-tck-siglet dps-tck-proxy >/dev/null 2>&1 || true
}
trap cleanup EXIT

"${D[@]}" network inspect "$NETWORK" >/dev/null 2>&1 || { echo "The stack is not running (./stack.sh up)" >&2; exit 2; }
mkdir -p "$LOG_DIR"
"${D[@]}" pull -q --platform linux/amd64 "$IMAGE" >/dev/null

profiles() { # transfer type, case ids...: the TCK's per case transfer type ("profile")
  local type=$1; shift
  for id in "$@"; do echo "${id}_PROFILE=$type"; done
}
PULL_CASES=(DP_P_PULL_01_01 DP_P_PULL_01_02 DP_P_PULL_02_01 DP_P_PULL_02_02 DP_P_PULL_04_01
            DP_C_PULL_01_01 DP_C_PULL_01_02 DP_C_PULL_02_01 DP_C_PULL_02_02 DP_C_PULL_03_01 DP_C_PULL_04_01)
HTTP_CASES=(DP_P_HTTP_PULL_01_01 DP_P_HTTP_PULL_02_01 DP_P_HTTP_PULL_02_02 DP_C_HTTP_PULL_01_01 DP_C_HTTP_PULL_02_01)
PUSH_CASES=(DP_P_PUSH_01_01 DP_P_PUSH_01_02 DP_P_PUSH_02_01 DP_P_PUSH_02_02 DP_P_PUSH_03_01 DP_P_PUSH_04_01
            DP_C_PUSH_01_01 DP_C_PUSH_01_02 DP_C_PUSH_02_01 DP_C_PUSH_02_02 DP_C_PUSH_03_01 DP_C_PUSH_04_01)

PASSED=0 FAILED=0 KNOWN_FAILED=0 STATUS=0

run_tck() { # name, data plane base url (the TCK appends /dataflows), package, extra properties (lines)
  local name=$1 url=$2 package=$3 extra=$4 tck="dps-tck-$1" props="$LOG_DIR/$1.properties" log="$LOG_DIR/$1.log"
  cat >"$props" <<EOF
dataspacetck.test.package=org.eclipse.dataspacetck.dps.verification.$package
dataspacetck.dps.dataplane.url=$url
dataspacetck.callback.address=http://$tck:8083
dataspacetck.port=8083
dataspacetck.dps.default.wait=15
dataspacetck.debug=true
DP_C_PULL_03_01_AGREEMENTID=complete
DP_P_PULL_04_01_AGREEMENTID=async
DP_C_PULL_04_01_AGREEMENTID=async
DP_P_PUSH_03_01_AGREEMENTID=complete
DP_P_PUSH_04_01_AGREEMENTID=async
DP_C_PUSH_04_01_AGREEMENTID=async
$extra
EOF
  "${D[@]}" run --rm --platform linux/amd64 --name "$tck" --network "$NETWORK" \
    -v "$props:/etc/tck/config.properties:ro" "$IMAGE" >"$log" 2>&1 || true
  if ! grep -q "Test run complete" "$log"; then
    echo "  $name: the TCK did not finish, see $log"; STATUS=2; return
  fi
  local plain; plain=$(sed 's/\x1b\[[0-9;]*m//g' "$log")
  local ok=0 bad=0 known=0
  while read -r result id; do
    [ -z "$id" ] && continue
    if [ "$result" = SUCCESSFUL ]; then ok=$((ok + 1)); echo "    PASS    $name $id"; continue; fi
    reason=$(known "$id")
    if [ -n "$reason" ]; then
      known=$((known + 1)); echo "    KNOWN   $name $id: $reason"
    else
      bad=$((bad + 1)); echo "    FAILED  $name $id: $(grep -m1 "^- $id" <<<"$plain" | sed 's/^[^(]*(//; s/)$//' | cut -c1-200)"
    fi
  done < <(grep -oE '(SUCCESSFUL|FAILED): (DP|CP)_[A-Z_]+:[0-9]{2}-[0-9]{2}' <<<"$plain" | sed 's/: / /')
  printf '  %-16s %2d passed, %d failed, %d known  (%s)\n' "$name" "$ok" "$bad" "$known" "$package"
  PASSED=$((PASSED + ok)); FAILED=$((FAILED + bad)); KNOWN_FAILED=$((KNOWN_FAILED + known))
  [ "$bad" -eq 0 ] || STATUS=$((STATUS > 1 ? STATUS : 1))
}

start_siglet() { # a siglet like the stack's provider siglet, with the HTTP pull profile's endpoint type
  sed 's#^endpoint_type = .*#endpoint_type = "https://w3id.org/dspace-sig/profile/http-pull"#' config/siglet-provider.toml \
    >"$LOG_DIR/siglet-http.toml"
  "${D[@]}" rm -f dps-tck-siglet >/dev/null 2>&1 || true
  "${D[@]}" run -d --name dps-tck-siglet --network "$NETWORK" -v "$LOG_DIR/siglet-http.toml:/config/siglet.toml:ro" \
    -e SIGLET_CONFIG_FILE=/config/siglet.toml -e SIGLET__STORAGE_BACKEND__TYPE=memory \
    -e SIGLET__VAULT__URL=http://vault:8200 -e SIGLET__VAULT__TOKEN=root -e SIGLET__VAULT__USE_HTTP_RESOLUTION=true \
    -e SIGLET__TOKEN__ISSUER=dps-tck-siglet -e SIGLET__TOKEN__REFRESH_ENDPOINT=http://dps-tck-siglet:8082/token \
    -e SIGLET__SIGNALING_AUTH__MODE=disabled -e SIGLET__TOKEN_API_AUTH__MODE=disabled \
    -e SIGLET__MANAGEMENT_API_AUTH__MODE=disabled tx-edc10/siglet:0.1.7 >/dev/null
  sleep 3
}

start_proxy() { # tx-data-proxy for the TCK: one side "tck", whose control plane is the TCK container
  "${D[@]}" rm -f dps-tck-proxy >/dev/null 2>&1 || true
  "${D[@]}" run -d --name dps-tck-proxy --network "$NETWORK" -v "$(pwd)/tx-data-proxy/proxy.py:/app/proxy.py:ro" \
    -e TCK_SIGLET_URL=http://siglet-provider:8080 -e TCK_MANAGEMENT_URL=http://provider:8081/management \
    -e TCK_API_KEY=password -e TCK_SIGNALING_URL=http://dps-tck-tx-data-proxy:8083 \
    -e TCK_DEFAULT_DESTINATION=http://dps-tck-proxy:8080/health -e DPS_TCK_SENTINELS=true \
    tx-edc10/python:3.13-alpine python -u /app/proxy.py >/dev/null
  sleep 2
}

echo "Data Plane Signaling TCK $DPS_TCK_VERSION, logs in $LOG_DIR"
for target in "${TARGETS[@]}"; do
  case "$target" in
    siglet-provider|siglet-consumer)
      ctx=${target#siglet-}
      run_tck "$target" "http://$target:8081/api/v1/$ctx" dataplane.pull "$(profiles HttpData-PULL "${PULL_CASES[@]}")" ;;
    siglet-http)
      start_siglet
      # the TCK signs its token renewal requests as did:web:<its callback host>: the flows must name it the counterparty
      run_tck siglet-http http://dps-tck-siglet:8081/api/v1/tck dataplane.http.pull \
        "$(profiles HttpData-PULL "${HTTP_CASES[@]}")
dataspacetck.dps.dataplane.counterparty.id=did:web:dps-tck-siglet-http%3A8083" ;;
    tx-data-proxy)
      start_proxy
      run_tck tx-data-proxy http://dps-tck-proxy:8080/signaling/tck dataplane.push "$(profiles HttpData-PUSH "${PUSH_CASES[@]}")" ;;
    *) echo "unknown target $target" >&2; exit 2 ;;
  esac
done
echo "In all: $PASSED passed, $FAILED failed, $KNOWN_FAILED known"
exit "$STATUS"
