# Digital Twin Registry 0.12.0 (as in the umbrella) with the Alpine brotli library upgraded to the fixed 1.2.1
# (CVE-2026-111497, critical). spring-webmvc 6.2.18 (CVE-2026-47884/-47890) stays: the fix is Spring 7.0.9, which
# needs a registry on Spring Boot 4, and the registry renders no XsltView, so the RCE cannot be triggered.
# See ../../SECURITY.md.
FROM tractusx/sldt-digital-twin-registry:0.12.0
USER root
RUN apk upgrade --no-cache brotli-libs
USER spring
