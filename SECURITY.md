# Security: vulnerability scan of the EDC 1.0 stack

Scans of 1 and 2 Dec 2026 · `trivy` 0.76.2 (`--scanners vuln`) over every image of `docker-compose.yml` (all profiles), the
TestLab runner image, and the four jars this stack builds and runs. Rerun with `./security-scan.sh`. Raw JSON is kept
locally in `../security/edc10-stack-<date>/`, outside git.

This is a **local test stack** with test credentials: API key `password`, Vault dev root token `root`, a
well-known IdentityHub super-user key. None of it is meant for production; the scan is about the software it runs.

## Result

Two rounds: on 1 Dec 2026 the critical findings, on 2 Dec 2026 the HIGH findings that have a fixed version.

| Target | Start: CRIT / HIGH | 1 Dec: CRIT / HIGH | 2 Dec: CRIT / HIGH | What changed |
|---|---:|---:|---:|---|
| `edc-runtime-memory.jar` (fork `edc-1.0`, EDC 1.0.0-RC8) | 0 / 8 | 0 / 8 | 0 / 0 | Jackson 2 (only through swagger-core) raised to 2.23.0 by a Gradle constraint |
| `identity-hub.jar`, `issuerservice.jar` (1.0.0-RC8) | 0 / 5 each | 0 / 5 each | 0 / 0 | same constraint in `runtimes/build.gradle.kts` |
| `bdrs-server-memory.jar` (BDRS `feat/vcdm2-presentations`, EDC 0.18.2) | 0 / 0 | 0 / 0 | 0 / 0 | – |
| `eclipse-temurin:21-jre` (all Java services) | 0 / 0 | 0 / 0 | 0 / 0 | – |
| siglet 0.1.7 | 0 / 1 | 0 / 1 | 0 / 0 | `images/siglet`: distroless with libssl3 from bookworm-security, non-root |
| Vault 2.2 | 0 / 3 | 0 / 3 | 0 / 1 | `images/vault`: Alpine upgraded (OpenSSL); go-jose v3 has no fix |
| PostgreSQL | **3** / 76 | 0 / 9 | 0 / 0 | `images/postgres`: 17.12-alpine, upgraded, without `gosu` |
| Digital Twin Registry 0.12.0 | **3** / 43 | **2** / 43 | **2** / 0 | `images/dtr`: Alpine upgraded; 52 libraries in the jar raised to fixed patch releases (`patch_libs.py`) |
| Provider backend (echo) | **6** / 57 | 0 / 3 | 0 / 0 | `images/echo`: tag 43, Alpine upgraded, body-parser 2.4.0 |
| Python helpers (tx-data-proxy, submodel servers, stub caller, discovery mock) | **9** / 43 (`simple-data-backend`), 0 / 21 and 0 / 7 (`python` 3.12/3.13) | 0 / 7 | 0 / 0 | 1 Dec: TestLab's standard-library submodel server instead of `simple-data-backend`; 2 Dec: `images/python`, one image for all, Alpine upgraded, pip removed (it vendors msgpack, urllib3, setuptools), user 65534 |
| TestLab runner `tx-testlab-neptune:local` (test tool) | 0 / 62 | 0 / 62 | 0 / 53 | Debian upgraded, FastAPI/Starlette 1.x, filelock 4, pip removed; the rest are Debian packages without a fix |
| ICHub backend | **3** / 75 | 0 / 75 | 0 / 53 | ICHub branch: cryptography 50.0.2, dnspython 2.9.2, FastAPI 0.165 / Starlette 1.10, python-multipart 0.0.34, pyasn1 0.6.5, urllib3 2.8.0, unused ecdsa removed; Debian upgraded. The 53 are Debian packages without a fix |
| ICHub frontend | 0 / 9 | 0 / 9 | 0 / 0 | was `tractusx/industry-core-hub-frontend:main`, Alpine upgraded. Now built from the fork (`ichub.sh`): 0 HIGH/CRITICAL (trivy, 3 December 2026) |
| provider-gw (nginx unprivileged) | **1** / 21 | 0 / 21 | 0 / 0 | `images/gateway`: Alpine upgraded |
| **Total** | **25** CRITICAL | **2** | **2** | HIGH 436 → 265 → **107**, none of them with a fixed version |

All suites pass on the stack with every fix of 2 Dec, after a full reset (`./stack.sh down && ./stack.sh up && ./ichub.sh up`):
`e2e.sh` 18/18, Tractus-X EDC E2E TCK 4/4, TestLab smoke 17/17, CX-0126 4/4, Bruno data exchange 18/18 requests
(41 tests), Bruno Industry Core 38/38 requests (73 tests), ICHub journey 9/9. The HIGH counts are per image; the same
CVE in two images counts twice.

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

## Open findings

| Finding | Where | Why it stays |
|---|---|---|
| CVE-2026-47884, CVE-2026-47890 (CRITICAL, Spring MVC) | Digital Twin Registry | Not exploitable here (section above); fixed only in Spring 7.0.9, which needs a registry release on Spring Boot 4 (upstream `sldt-digital-twin-registry`) |
| Debian packages without a fixed version (util-linux, ncurses, systemd libraries, OpenSSL 3.5.7/3.5.9 `deb13`, perl-base, sqlite) | ICHub backend, TestLab runner (`python:3.1x-slim`) | Debian has not released fixes; `apt-get upgrade` runs at build, so a rebuild picks them up. A distroless or Alpine Python base would remove most of them |
| go-jose v3 (HIGH, no fixed v3 release) | Vault 2.2 | Wait for a Vault release that moves to go-jose v4 |
| Test credentials | stack configuration | Local only. Never publish the stack's ports or reuse its keys |

How the HIGH fixes were made, so that they can go upstream:
- **Jackson 2**: EDC 1.0 itself uses Jackson 3. Jackson 2 comes in only through swagger-core (OpenAPI annotations);
  a Gradle constraint raises `jackson-core`/`jackson-databind` to 2.23.0 (tractusx-edc fork, `runtimes/`).
- **Registry libraries**: `images/dtr/patch_libs.py` replaces libraries inside the registry's Spring Boot jar with
  the fixed patch release of the same line, verified against Maven Central's checksums. The registry passes the smoke
  suite, CX-0126 and the ICHub journey with them; upstream this is a dependency bump in `sldt-digital-twin-registry`.
- **siglet**: the release image and the newest distroless base still carry libssl3 3.0.20; the fixed package from
  bookworm-security is unpacked into distroless. Upstream: rebuild siglet when distroless picks it up.
- **ICHub, TestLab**: see the branch commits; the released SDK 0.8.x caps FastAPI at 0.120 (and so Starlette below
  0.50), the SDK's 0.9 line and its `neptune` branches already allow FastAPI 0.143+.

## NOTICE

This work is licensed under the [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/legalcode).

- SPDX-License-Identifier: CC-BY-4.0
- SPDX-FileCopyrightText: 2026 Contributors to the Eclipse Foundation
