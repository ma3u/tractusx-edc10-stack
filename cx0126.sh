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
# Then runs industry-core/cx0126-partner, TC-17 from the side of the partner (Charlie) that the registry admits but
# no part id is released to: the published TCK leaves it out, since it needs a second engine connector.
# And industry-core/cx0126-planned: SingleLevelBomAsPlanned 3.0.0 and SingleLevelUsageAsPlanned 2.0.0, which the TCK
# names but does not test.
# And industry-core/cx0127-built: serialized parts (CX-0127 Part Instance), for which there is no published TCK yet.
# And industry-core/cx0126-uniqueid: Unique ID Push connect-to-parent through the provider's data plane, to its inbox
# (industry-core/uniqueid-inbox); the published TCK carries the inputs (TC-24–32) but no test.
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
  --uniqueid-inbox-internal http://uniqueid-inbox:8080 \
  --owner-bpn BPNL000000000001 --provider-bpn BPNL000000000001 --consumer-bpn BPNL000000000002 --partner-bpn BPNL000000000003 \
  --base-config "${TESTLAB_CONFIG:-$PWD/config/testlab-run-config.yaml}" --out "$LOGS/run-config.yaml"

docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --network tractus-x-edc-1-0_default \
  -v "$TCK":/tck:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /tck /work/cx0126 && cd /work/cx0126 && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/cx0126.tck >/dev/null \
    && testlab run /tmp/cx0126.tck --config /logs/run-config.yaml --yes --logs-dir /logs --data-dir /logs/data"

# TC-17 as the partner: the engine connector is the partner's, the SUT stays the provider
mkdir -p "$LOGS/partner"
docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --network tractus-x-edc-1-0_default \
  -v "$PWD/industry-core/cx0126-partner":/suite:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /suite /work/partner && cd /work/partner && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/partner.tck >/dev/null \
    && testlab run /tmp/partner.tck --config /logs/run-config.yaml --yes --logs-dir /logs/partner --data-dir /logs/partner/data \
       --var infrastructure.engine.connector.management_url=http://partner:8081/management \
       --var infrastructure.engine.connector.dsp_url=http://partner:8082/api/v1/dsp/2025-1 \
       --var infrastructure.engine.connector.participant_id=did:web:identityhub%3A7083:partner"

# bill of material as planned, as the consumer
mkdir -p "$LOGS/planned"
docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --network tractus-x-edc-1-0_default \
  -v "$PWD/industry-core/cx0126-planned":/suite:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /suite /work/planned && cd /work/planned && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/planned.tck >/dev/null \
    && testlab run /tmp/planned.tck --config /logs/run-config.yaml --yes --logs-dir /logs/planned --data-dir /logs/planned/data"

# serialized parts as built (CX-0127), as the consumer
mkdir -p "$LOGS/built"
docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --network tractus-x-edc-1-0_default \
  -v "$PWD/industry-core/cx0127-built":/suite:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /suite /work/built && cd /work/built && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/built.tck >/dev/null \
    && testlab run /tmp/built.tck --config /logs/run-config.yaml --yes --logs-dir /logs/built --data-dir /logs/built/data"

# Unique ID Push: the consumer (engine) pushes connect-to-parent to the provider's (SUT's) inbox
mkdir -p "$LOGS/uniqueid"
docker --context orbstack run --rm -e FORCE_COLOR -e COLUMNS --network tractus-x-edc-1-0_default \
  -v "$PWD/industry-core/cx0126-uniqueid":/suite:ro -v "$LOGS":/logs "$IMAGE" \
  sh -c "cp -r /suite /work/uniqueid && cd /work/uniqueid && testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/uniqueid.tck >/dev/null \
    && testlab run /tmp/uniqueid.tck --config /logs/run-config.yaml --yes --logs-dir /logs/uniqueid --data-dir /logs/uniqueid/data"
