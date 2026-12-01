# Copyright (c) 2026 Contributors to the Eclipse Foundation
# SPDX-License-Identifier: Apache-2.0
#
# Python for the stack's standard-library helpers (tx-data-proxy, submodel servers, stub caller, discovery mock).
# Alpine packages upgraded; pip removed (the helpers need none, and pip vendors msgpack, urllib3 and setuptools);
# runs unprivileged: the helpers only read their scripts.
FROM python:3.13-alpine
RUN apk upgrade --no-cache && python -m pip uninstall -y -q --root-user-action=ignore pip \
 && rm -rf /usr/local/lib/python3.13/ensurepip
USER 65534
