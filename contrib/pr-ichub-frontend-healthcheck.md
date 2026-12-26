# fix(frontend): health check on 127.0.0.1

## WHAT

The `HEALTHCHECK` of the frontend image calls `http://127.0.0.1:8080` instead of `http://localhost:8080`.

## WHY

In the Alpine base image `localhost` resolves to `::1` first, and `nginx.conf` listens on IPv4 only (`listen 8080;`).
The check fails although the frontend works, so Docker reports the container as unhealthy.

Checked in `nginxinc/nginx-unprivileged:alpine3.22` with the `nginx.conf` of current `main` (`5e59a98b`):

| Command in the container | Result |
|---|---|
| `wget --spider -q http://localhost:8080` | exit 1, `Connecting to localhost:8080 ([::1]:8080)`, connection refused |
| `wget --spider -q http://127.0.0.1:8080` | exit 0 |

## FURTHER NOTES

- This concerns Docker and Docker Compose. Kubernetes ignores the `HEALTHCHECK` of an image.
- The alternative is to let nginx listen on IPv6 as well (`listen [::]:8080;`). I chose the smaller change.

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit, changes 1 file, and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
