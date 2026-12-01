# Copyright (c) 2026 Contributors to the Eclipse Foundation
# SPDX-License-Identifier: Apache-2.0
#
# PostgreSQL 17.12 with upgraded Alpine packages and without gosu (its Go runtime has CVE-2025-68121): the server
# runs as postgres from the start, so the entrypoint needs no privilege drop.
FROM postgres:17.12-alpine
RUN apk upgrade --no-cache && rm -f /usr/local/bin/gosu
USER postgres
