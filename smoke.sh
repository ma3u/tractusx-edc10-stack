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
# Runs TestLab's connector-dtr-smoke suite (repos/tractusx-testlab/tests/e2e/connector-dtr-smoke, 18 tests: connector,
# Digital Twin Registry, Industry Core journey, notifications, push, BPN discovery) against this stack.
# Needs ./stack.sh up first and the runner image of ./tck.sh. The runner container is called `testlab`, because
# the provider's data plane calls back into TestLab's mock server (mock_server_external_url).
#
#   ./smoke.sh                       all tests but offer_guard.yaml (that one must fail; TestLab's CI runs it alone)
#   SKIP=a.yaml,b.yaml ./smoke.sh    skip more tests
set -euo pipefail
cd "$(dirname "$0")"

ROOT=$(cd .. && pwd)
IMAGE=tx-testlab-neptune:local
SUITE="$ROOT/repos/tractusx-testlab/tests/e2e/connector-dtr-smoke"
CONFIG=${TESTLAB_CONFIG:-$PWD/config/testlab-run-config.yaml}
LOGS="$PWD/logs/smoke-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$LOGS"

docker --context orbstack image inspect "$IMAGE" >/dev/null 2>&1 || { echo "runner image missing: run ./tck.sh once (or REBUILD=1 ./tck.sh)"; exit 1; }
docker --context orbstack compose -p tractus-x-edc-1-0 --profile tck up -d --no-deps tck-submodel tck-stub tck-echo >/dev/null

docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --name testlab --network tractus-x-edc-1-0_default \
  -v "$SUITE":/suite:ro -v "$CONFIG":/run-config.yaml:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /suite /work/smoke && cd /work/smoke && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/smoke.tck >/dev/null \
    && testlab run /tmp/smoke.tck --config /run-config.yaml --yes --var skip_tests=offer_guard.yaml${SKIP:+,$SKIP} --logs-dir /logs --data-dir /logs/data"
