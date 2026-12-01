# PostgreSQL of the stack without gosu: the image's gosu is built with a Go standard library that has a critical
# crypto/tls finding (CVE-2025-68121). gosu only drops root rights at start; running as the postgres user from the
# start makes it unnecessary (docker-entrypoint.sh calls it only as root). See ../../SECURITY.md.
FROM postgres:17.12-alpine
RUN rm -f /usr/local/bin/gosu
USER postgres
