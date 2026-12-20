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
# The Industry Core Hub on the EDC 1.0 stack (profile "ichub"): backend built from repos/industry-core-hub with the
# local SDK branch feat/edc-1.0-neptune-0.8.x (SDK 0.8.5 + dialect "neptune"), the frontend built from the same checkout
# (its committed state, with the fork's MCP page), and discovery-mock for the central discovery services.
# Needs ./stack.sh up first.
#
#   ./ichub.sh up        build backend and frontend, write the config, start backend, frontend and discovery-mock
#   ./ichub.sh down      stop them (the stack keeps running)
#   ./ichub.sh edrs-reset  forget ICHub's cached EDRs (in Alice's connector and ICHub's table): after some hours
#                        siglet cannot renew their tokens and lookups at Bob fail with "not possible to get the edr"
#
# Backend API: http://localhost:19800/docs · Frontend: http://localhost:19300
set -euo pipefail
cd "$(dirname "$0")"
ROOT=$(cd .. && pwd)
DC="docker --context orbstack compose -p tractus-x-edc-1-0 --profile ichub"
SDK_BRANCH=${SDK_BRANCH:-feat/edc-1.0-neptune-0.8.x}

up() {
  local work; work=$(mktemp -d)
  trap 'rm -rf "$work"' RETURN
  rsync -a --exclude .git --exclude '.venv*' --exclude __pycache__ --exclude '.*_cache' --exclude tests \
    "$ROOT/repos/industry-core-hub/ichub-backend" "$work/"
  # the SDK of ICHub's line (0.8.x) with the neptune dialect, not the working tree (TestLab uses the 0.9 branch)
  mkdir -p "$work/tractusx-sdk"
  git -C "$ROOT/repos/tractusx-sdk" archive "$SDK_BRANCH" | tar -x -C "$work/tractusx-sdk"
  docker --context orbstack build -q -f industry-core/ichub/Dockerfile.backend -t tx-edc10/ichub-backend:local "$work" >/dev/null
  # the frontend as committed in the checkout (not uncommitted edits), with the fork's own Dockerfile (about 1.5 minutes
  # the first time, then cached)
  git -C "$ROOT/repos/industry-core-hub" archive HEAD ichub-frontend | tar -x -C "$work"
  docker --context orbstack build -q -t tx-edc10/ichub-frontend:local "$work/ichub-frontend" >/dev/null
  mkdir -p config
  docker --context orbstack run --rm -v "$PWD/industry-core/ichub:/tool:ro" -v "$ROOT/repos/industry-core-hub/ichub-backend/config:/src:ro" \
    -v "$PWD/config:/out" python:3.13-alpine sh -c "pip install -q --root-user-action=ignore pyyaml && python /tool/make_config.py /src/configuration.yml /out/ichub-configuration.yml"
  # read psql's whole answer first: "| grep -q" can end the pipe early, and with pipefail that counts as "no database"
  local db
  db=$(docker --context orbstack compose -p tractus-x-edc-1-0 exec -T postgres psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='ichub'")
  [ "$db" = 1 ] \
    || docker --context orbstack compose -p tractus-x-edc-1-0 exec -T postgres psql -U postgres -c "CREATE USER ichub WITH PASSWORD 'ichub'" -c "CREATE DATABASE ichub OWNER ichub" >/dev/null
  $DC up -d --no-deps --force-recreate discovery-mock provider-gw ichub-backend ichub-frontend
  # the backend answers a few seconds after its container starts: wait, so that ichub-journey.sh can run right after
  local i
  for i in $(seq 60); do
    curl -sf http://localhost:19800/v1/partner-management/business-partner >/dev/null && return 0
    sleep 3
  done
  echo "ICHub backend did not answer on http://localhost:19800 within 3 minutes" >&2
  return 1
}

edrs_reset() {
  local psql="docker --context orbstack compose -p tractus-x-edc-1-0 exec -T postgres psql -U postgres -d ichub -tA"
  local ids id
  ids=$($psql -c "SELECT transfer_id FROM edr_connections")
  for id in $ids; do
    curl -s -o /dev/null -X DELETE "http://localhost:29181/management/v4/edrs/$id" -H 'x-api-key: password'
  done
  $psql -c "DELETE FROM edr_connections" >/dev/null
  # the backend keeps them in memory too
  $DC restart ichub-backend >/dev/null 2>&1
  echo "forgot $(echo "$ids" | grep -c .) EDR(s); ICHub negotiates new ones on the next lookup"
}

case "${1:-}" in
  up) up ;;
  edrs-reset) edrs_reset ;;
  down) $DC stop discovery-mock provider-gw ichub-backend ichub-frontend ;;
  *) echo "usage: $0 up|down|edrs-reset"; exit 2 ;;
esac
