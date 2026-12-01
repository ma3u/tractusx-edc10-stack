# Security: vulnerability scan of the EDC 1.0 stack

Scan date 1 Dec 2026 · `trivy` 0.76.2 (`--scanners vuln`) over every image of `docker-compose.yml` (all profiles), the
TestLab runner image, and the four jars this stack builds and runs. Rerun with `./security-scan.sh`. Raw JSON is kept
locally in `../security/edc10-stack-2026-12-01/`, outside git.

This is a **local test stack** with test credentials: API key `password`, Vault dev root token `root`, a
well-known IdentityHub super-user key. None of it is meant for production; the scan is about the software it runs.

## Result

| Target | Before: CRIT / HIGH | After: CRIT / HIGH | What changed |
|---|---:|---:|---|
| `edc-runtime-memory.jar` (fork `edc-1.0`, EDC 1.0.0-RC8) | 0 / 8 | 0 / 8 | – |
| `identity-hub.jar` (IdentityHub 1.0.0-RC8) | 0 / 5 | 0 / 5 | – |
| `issuerservice.jar` (IssuerService 1.0.0-RC8) | 0 / 5 | 0 / 5 | – |
| `bdrs-server-memory.jar` (BDRS `feat/vcdm2-presentations`, EDC 0.18.2) | 0 / 0 | 0 / 0 | – |
| `eclipse-temurin:21-jre` (all Java services) | 0 / 0 | 0 / 0 | – |
| `ghcr.io/eclipse-dataplane-core/siglet:0.1.7` | 0 / 1 | 0 / 1 | – |
| `hashicorp/vault:2.2` | 0 / 3 | 0 / 3 | – |
| PostgreSQL | **3** / 76 (`postgres:17.7-alpine`) | 0 / 9 | `postgres:17.12-alpine` without `gosu` (`images/postgres`) |
| Digital Twin Registry 0.12.0 | **3** / 43 | **2** / 43 | brotli upgraded (`images/dtr`); Spring: see below |
| Provider backend (echo) | **6** / 57 (`mendhak/http-https-echo:38`) | 0 / 3 | tag 43 |
| Submodel server | **9** / 43 (`tractusx/simple-data-backend:main`) | 0 / 7 | TestLab's stdlib `submodel_server.py` on `python:3.13-alpine` |
| TestLab helpers (`tck-submodel`, `tck-stub`) | 0 / 21 (`python:3.12-alpine`) | 0 / 7 | `python:3.13-alpine` |
| `tx-data-proxy` (`python:3.13-alpine`, stdlib only) | 0 / 7 | 0 / 7 | – |
| TestLab runner `tx-testlab-neptune:local` (test tool) | 0 / 62 | 0 / 62 | – |
| ICHub backend (`tx-edc10/ichub-backend:local`, Phase 5) | **3** / 75 | 0 / 75 | ICHub branch: anyio 4.14.2, certifi 2026.10.18, unused python-jose removed |
| ICHub frontend (`tractusx/industry-core-hub-frontend:main`) | 0 / 9 | 0 / 9 | – |
| provider-gw (`nginxinc/nginx-unprivileged:alpine`, Phase 5) | **1** / 21 | 0 / 21 | `images/gateway`: brotli upgraded |
| **Total CRITICAL** | **25** | **2** | both not exploitable here (next section) |

Rescanned after Phase 5 (Industry Core Hub). All tests pass on the fixed stack after a full reset (`./stack.sh down && ./stack.sh up`):
- `e2e.sh`: 18 of 18
- TestLab smoke suite: 17 of 17
- the 4 Tractus-X EDC E2E tests: 4 of 4
- CX-0126: 4 of 4
- Bruno data exchange: 18 of 18
- Bruno Industry Core: 38 of 38
- Industry Core Hub journey (`./ichub-journey.sh`): 9 of 9

## Critical findings and what was done

| Finding | Where | Decision |
|---|---|---|
| CVE-2026-31789 (OpenSSL heap overflow), CVE-2025-68121 (Go `crypto/tls` in `gosu`) | `postgres:17.7-alpine` | **Fixed.** `postgres:17.12-alpine` has the patched OpenSSL; its `gosu` still has the Go finding (also in 18.7), so `images/postgres` removes `gosu` and runs as `postgres` from the start. |
| CVE-2026-31789 (OpenSSL), CVE-2026-137199 (cross-spawn), CVE-2026-90711 (proxy-addr), CVE-2026-59873 (node-tar) | `mendhak/http-https-echo:38` | **Fixed** by tag 43. |
| CVE-2025-24813 and 7 more Tomcat CVEs (RCE, authentication bypass), CVE-2026-47884 (Spring RCE) | `tractusx/simple-data-backend:main` (Tomcat 10.1.19, Spring 6.1.4) | **Fixed** by replacing it. There is no newer release (`main`/`latest` only); TestLab's standard-library submodel server has the same API (POST stores, GET returns). |
| CVE-2026-111497 (brotli out-of-bounds write) | Digital Twin Registry 0.12.0 (Alpine `brotli-libs` 1.2.0) | **Fixed** in `images/dtr` (`apk upgrade brotli-libs` → 1.2.1). Not removable: freetype and gnutls depend on it. |
| CVE-2026-63374 (anyio TLS host name check), GHSA-6q48-6c7w-9gw2 (certifi trusts compromised eMudhra intermediates), CVE-2026-85394 (python-jose algorithm confusion, no fixed release) | ICHub backend (pins in `requirements.txt`) | **Fixed** on the ICHub branch `feat/edc-1.0-local-stack`: anyio 4.14.2, certifi 2026.10.18; python-jose removed, because no ICHub code imports it and no installed package requires it. |
| CVE-2026-111497 (brotli) | `nginxinc/nginx-unprivileged:alpine` (provider-gw) | **Fixed** in `images/gateway` (`apk upgrade brotli-libs`). |
| CVE-2026-47884 (Spring MVC `XsltView` → SSRF/RCE), CVE-2026-47890 (SSE stream corruption with view fragments) | Digital Twin Registry 0.12.0 and 0.13.0 (`spring-webmvc` 6.2.18/6.2.19) | **Not exploitable here, kept.** The registry only has generated REST delegates returning JSON (`ResponseEntity`); its code has no `XsltView`, no view rendering, no SSE and no view fragments. The fixed version is Spring 7.0.9, which needs a registry on Spring Boot 4, so the fix belongs upstream in sldt-digital-twin-registry. The stack stays on 0.12.0 like the umbrella. |

### Known EDC security issue CVE-2026-126086 (presentation validation)

Tractus-X EDC 0.12.3 fixed it by backporting four upstream EDC changes (tractusx-edc #3142): Connector #6214, #6147,
#6150 and #6109. This stack:
- **EDC 1.0.0-RC8** (connectors, IdentityHub, IssuerService) contains all four: the `v1.0.0-RC8` tag is ahead of each
  merge commit.
- **EDC 0.18.2** (BDRS) contains them through the backport Connector #6221, released with 0.18.2 on 12 Nov 2026.

No component of the stack that validates presentations is affected.

## Hardening of the stack configuration

- Every published port is bound to `127.0.0.1`. Before, Docker published the management APIs, the Vault and the
  registry on all interfaces of the machine.
- The data endpoint (`tx-data-proxy`) only forwards with a token siglet verified (signature, expiry, revocation), and
  only to the `baseUrl` of the asset named in that token, read from the provider's Management API.
- BDRS verifies presentations with the EDC 0.18.2 verifiers (VCDM 1.1 JWT and VCDM 2.0 JOSE); the format follows the
  presentation's data model version. Revocation of VCDM 2.0 credentials is checked against the issuer's status list.

## Open (HIGH), recommended follow-ups

| Finding | Where | Recommendation |
|---|---|---|
| Jackson 2.x (`jackson-core`/`jackson-databind` 2.19.2 and 2.22.1; fixed in 2.21.7 / 2.22.3) | the fork's runtime jar, IdentityHub, IssuerService | EDC 1.0 uses Jackson 3; the 2.x libraries come in through third-party libraries. Pin 2.22.3 with a Gradle constraint in the fork and in `runtimes/`, then rescan. |
| 43 HIGH, mostly Spring/Tomcat/Netty and OS packages | Digital Twin Registry 0.12.0 | Upstream: a registry release on Spring Boot 4. 0.13.0 lowers the HIGH count to 26 but keeps the Spring criticals. |
| 62 HIGH in Python packages | TestLab runner (test tool, not part of the dataspace) | Update the TestLab/SDK dependency lock files. |
| siglet 0.1.7, Vault 2.2: 1 and 3 HIGH | Go modules | Take the next patch releases. |
| Test credentials | stack configuration | Local only. Never publish the stack's ports or reuse its keys. |

## NOTICE

This work is licensed under the [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/legalcode).

- SPDX-License-Identifier: CC-BY-4.0
- SPDX-FileCopyrightText: 2026 Contributors to the Eclipse Foundation
