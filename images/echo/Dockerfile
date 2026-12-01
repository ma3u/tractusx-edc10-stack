# Copyright (c) 2026 Contributors to the Eclipse Foundation
# SPDX-License-Identifier: Apache-2.0
#
# The provider's test backend (http-https-echo 43) with upgraded Alpine packages and body-parser 2.4.0.
FROM node:22-alpine AS deps
WORKDIR /deps
RUN npm install --omit=dev --no-audit --no-fund body-parser@2.4.0 >/dev/null
FROM mendhak/http-https-echo:43
USER root
RUN apk upgrade --no-cache
COPY --from=deps /deps/node_modules/ /app/node_modules/
USER node
