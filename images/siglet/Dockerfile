# Copyright (c) 2026 Contributors to the Eclipse Foundation
# SPDX-License-Identifier: Apache-2.0
#
# siglet 0.1.7 on distroless cc-debian12 with libssl3 from bookworm-security. The release image and the current
# distroless base carry libssl3 3.0.20 (CVE-2026-84782); a full Debian base would add ~30 unfixed findings, so only
# the fixed libssl3 package is unpacked into distroless, with its dpkg record (status.d) updated to match.
FROM debian:bookworm-slim AS libssl
RUN apt-get update -q && cd /tmp && apt-get download -q libssl3 \
 && mkdir -p /out/var/lib/dpkg/status.d && dpkg-deb -x libssl3_*.deb /out \
 && { dpkg-deb -f libssl3_*.deb; echo; } > /out/var/lib/dpkg/status.d/libssl3 \
 && dpkg-deb --ctrl-tarfile libssl3_*.deb | tar -xO ./md5sums > /out/var/lib/dpkg/status.d/libssl3.md5sums \
 && rm -rf /out/usr/share
FROM ghcr.io/eclipse-dataplane-core/siglet:0.1.7 AS siglet
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=libssl /out/ /
COPY --from=siglet /siglet /siglet
ENV RUST_LOG=info
EXPOSE 8080 8081 8082
CMD ["/siglet"]
