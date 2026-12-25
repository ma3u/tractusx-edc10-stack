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
# Builds the thin Tractus-X control plane image tx-edc10/controlplane:1.0.0 (local only, nothing is pushed).
# Use it for the participant "plain": PLAIN_IMAGE=tx-edc10/controlplane:1.0.0 ./plain.sh up
set -euo pipefail
cd "$(dirname "$0")/../runtimes"
./gradlew -q :contract-definition-policies:test :contract-definition-policies:jar
docker --context orbstack build -q -t tx-edc10/controlplane:1.0.0 -f ../tractusx-image/Dockerfile contract-definition-policies/build/libs
