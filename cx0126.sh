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
# Seeds Industry Core part type data on the provider (industry-core/seed_part_type.py) and runs the CX-0126
# Industry Core: Part Type TCK (repos/tractusx-testlab/docs/examples/industry-core-part-type-v2.1.1) against this stack.
# Needs ./stack.sh up first and the runner image of ./tck.sh. The TCK is "all rights reserved": run it locally only.
set -euo pipefail
cd "$(dirname "$0")"

ROOT=$(cd .. && pwd)
IMAGE=tx-testlab-neptune:local
TCK="$ROOT/repos/tractusx-testlab/docs/examples/industry-core-part-type-v2.1.1"
LOGS="$PWD/logs/cx0126-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$LOGS"

python3 industry-core/seed_part_type.py --api v4 \
  --management http://localhost:19181/management --dtr http://localhost:14243/api/v3 --dtr-internal http://dtr:4243/api/v3 \
  --data-server http://localhost:19080 --data-server-internal http://submodelserver:8080 \
  --dataplane-public http://tx-data-proxy:8080/provider --dsp http://provider:8082/api/v1/dsp/2025-1 \
  --owner-bpn BPNL000000000001 --provider-bpn BPNL000000000001 --consumer-bpn BPNL000000000002 \
  --base-config "$ROOT/practice/edc10-run-config.yaml" --out "$LOGS/run-config.yaml"

docker --context orbstack run --rm --network tx-edc10_default \
  -v "$TCK":/tck:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /tck /work/cx0126 && cd /work/cx0126 && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/cx0126.tck >/dev/null \
    && testlab run /tmp/cx0126.tck --config /logs/run-config.yaml --yes --logs-dir /logs --data-dir /logs/data"
