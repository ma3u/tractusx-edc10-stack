# nginx (unprivileged) for provider-gw with the Alpine brotli library upgraded to the fixed 1.2.1
# (CVE-2026-111497, critical). See ../../SECURITY.md.
FROM nginxinc/nginx-unprivileged:alpine
USER root
RUN apk upgrade --no-cache brotli-libs
USER 101
