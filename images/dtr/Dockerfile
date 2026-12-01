# Copyright (c) 2026 Contributors to the Eclipse Foundation
# SPDX-License-Identifier: Apache-2.0
#
# Digital Twin Registry 0.12.0 with upgraded Alpine packages (brotli, OpenSSL, expat, musl, sqlite, zlib, p11-kit) and
# its Java libraries raised to the fixed patch release of the same line (patch_libs.py: Spring 6.2.19, Spring Data
# 3.5.13, Jetty 12.0.41, Micrometer 1.15.12, PostgreSQL 42.7.15, Jackson 2.21.9, Guava 33.8.0). The Spring MVC
# criticals CVE-2026-47884/-47890 are fixed only in Spring 7.0.9 (Spring Boot 4): see ../../SECURITY.md.
FROM tractusx/sldt-digital-twin-registry:0.12.0 AS registry
FROM python:3.13-alpine AS patch
COPY --from=registry /service/app.jar /work/app.jar
COPY patch_libs.py /work/
RUN python /work/patch_libs.py /work/app.jar /work/patched.jar
FROM tractusx/sldt-digital-twin-registry:0.12.0
USER root
RUN apk upgrade --no-cache
COPY --from=patch --chown=spring /work/patched.jar /service/app.jar
USER spring
