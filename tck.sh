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
# Runs a TestLab TCK project against the two EDC 1.0 connectors of this stack (run ./stack.sh up first).
# TestLab runs in a container on the stack's network, with the local TestLab and SDK branches
# feat/edc-1.0-management-api-v4 (SDK dialect "neptune" = Management API v4).
#
#   ./tck.sh                     the 4 Tractus-X EDC E2E tests (fork branch test/e2e-offer-carries-policy, tck/e2e)
#   ./tck.sh <path to tck dir>   another TCK project (folder with index.yaml)
#   REBUILD=1 ./tck.sh           rebuild the runner image after SDK/TestLab changes
set -euo pipefail
cd "$(dirname "$0")"

ROOT=$(cd .. && pwd)
IMAGE=tx-testlab-neptune:local
CONFIG="$ROOT/practice/edc10-run-config.yaml"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if [ -n "${REBUILD:-}" ] || ! docker --context orbstack image inspect "$IMAGE" >/dev/null 2>&1; then
  for r in tractusx-sdk tractusx-testlab; do
    rsync -a --exclude .git --exclude '.venv*' --exclude __pycache__ --exclude '.*_cache' --exclude dist --exclude build \
      "$ROOT/repos/$r/" "$WORK/image/$r/"
  done
  cat > "$WORK/image/Dockerfile" <<'EOF'
FROM python:3.13-slim
COPY tractusx-testlab /src/tractusx-testlab
COPY tractusx-sdk /src/tractusx-sdk
# TestLab pins tractusx-sdk <0.9; the local SDK branch (neptune) replaces the released one
RUN pip install -q --no-cache-dir /src/tractusx-testlab && pip install -q --no-cache-dir --no-deps /src/tractusx-sdk
WORKDIR /work
EOF
  docker --context orbstack build -q -t "$IMAGE" "$WORK/image" >/dev/null
fi

if [ $# -gt 0 ]; then
  TCK=$(cd "$1" && pwd)
else
  TCK="$WORK/tck"
  mkdir -p "$TCK"
  git -C "$ROOT/forks/tractusx-edc" archive origin/test/e2e-offer-carries-policy tck/e2e | tar -x -C "$WORK"
  TCK="$WORK/tck/e2e"
fi

docker --context orbstack run --rm --network tx-edc10_default \
  -v "$TCK":/work -v "$CONFIG":/run-config.yaml:ro "$IMAGE" \
  sh -c 'testlab validate index.yaml >/dev/null && testlab compile index.yaml -o /tmp/run.tck >/dev/null && testlab run /tmp/run.tck --config /run-config.yaml --yes'
