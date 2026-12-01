# The Industry Core on Tractus-X EDC 1.0

This document describes how the Industry Core runs on a local Tractus-X EDC 1.0 stack (EDC 1.0.0-RC8, Management API
v4), how participants are onboarded, which calls the Industry Core Hub makes, and how the stack was tested: the
Dataspace Protocol and DCP TCKs, the Tractus-X TCKs, the Bruno collections and a vulnerability scan.

It complements:
- [`../README.md`](../README.md): how to start the stack and what `stack.sh up` does;
- [`../INDUSTRY-CORE-PLAN.md`](../INDUSTRY-CORE-PLAN.md): the plan with its phases and progress;
- [`../SECURITY.md`](../SECURITY.md): the vulnerability scan in detail.

## Components

| Component | Version / branch | Role |
|---|---|---|
| Tractus-X EDC | fork `ma3u/tractusx-edc`, branch `edc-1.0` (EDC 1.0.0-RC8) | provider and consumer connectors, classic single participant runtimes, Management API v4 |
| IdentityHub, IssuerService | EDC 1.0.0-RC8 (`runtimes/`) | wallets, DIDs, STS; issues Membership, BPN and DataExchangeGovernance credentials (VCDM 2.0 JOSE) |
| BDRS | `feat/vcdm2-presentations` (EDC 0.18.2) | BPN to DID directory; verifies VCDM 2.0 presentations |
| siglet, tx-data-proxy | siglet 0.1.7, stack's `tx-data-proxy` | data plane: siglet issues and checks EDR tokens, the proxy forwards PULL requests and pushes PUSH transfers |
| Digital Twin Registry | 0.12.0 | Bob's registry, behind his connector |
| Industry Core Hub | backend `feat/edc-1.0-local-stack`, frontend `main` | Bob's provider UI/API and Alice's consumer side |
| Tractus-X SDK | `feat/edc-1.0-neptune-0.8.x` (ICHub), `feat/edc-1.0-management-api-v4` (TestLab) | Management API v4 client ("neptune") |

## Onboarding of the participants

`./stack.sh up` onboards the provider (Bob, `BPNL000000000001`) and the consumer (Alice, `BPNL000000000002`): it
creates the issuer, both participant contexts with keys, DIDs and STS accounts, issues the three credentials over
DCP, registers each BPN in BDRS, starts the connectors and registers their data planes.

![Onboarding of the participants](bpmn/onboarding.svg)

BPMN 2.0 source: [`bpmn/onboarding.bpmn`](bpmn/onboarding.bpmn). It opens in any BPMN modeler (Camunda Modeler,
bpmn.io), or locally in [`bpmn/viewer.html`](bpmn/viewer.html).

| Step | Call | Component |
|---|---|---|
| Issuer | `POST /participants` (IssuerService admin API) | the issuer's DID is published automatically |
| Credential types | `POST /attestations`, `POST /credentialdefinitions` | database attestation, three credential definitions |
| Participants | `POST /v1/participants` (IdentityHub identity API) | participant context, EC key, STS account, DID document |
| Holders | `POST /holders` + attestation claims (BPN, membership) | IssuerService |
| Credentials | `POST /credentials/request` → DCP `CredentialRequestMessage` → `CredentialMessage` | IdentityHub ↔ IssuerService (VCDM 2.0 JOSE) |
| Directory | `POST /bpn-directory` | BDRS |
| Connectors | `docker compose up` with STS client, trusted issuer and BDRS settings | provider, consumer |
| Data planes | `PUT /v4/dataplanes`: siglet for `HttpData-PULL`, tx-data-proxy for `HttpData-PUSH` | Management API v4 |

## Industry Core data exchange through the Industry Core Hub

`./ichub-journey.sh` runs this exchange through ICHub's own API: Bob shares a catalog part with Alice, Alice finds
Bob's registry by BPN, finds the twin by part number and reads its three aspects. Every contract and every data
access goes over the EDC 1.0 connectors.

![Industry Core data exchange through the Industry Core Hub](bpmn/ichub-data-exchange.svg)

BPMN 2.0 source: [`bpmn/ichub-data-exchange.bpmn`](bpmn/ichub-data-exchange.bpmn).

| # | ICHub API call | What happens on EDC 1.0 |
|---|---|---|
| 1 | `POST /v1/partner-management/business-partner` | Alice is registered as Bob's business partner |
| 2 | `POST /v1/part-management/catalog-part` | catalog part with manufacturer part id |
| 3 | `POST /v1/share/catalog-part` | twin + PartTypeInformation, SingleLevelBomAsPlanned, SingleLevelUsageAsPlanned; assets, policies and contract definitions over Management API v4; shell and submodel descriptors in the registry, `customerPartId` visible to Alice's BPN only |
| 4 | `POST /v1/discover/registries` | discovery: connector discovery (`/v4/connectordiscovery/dspversionparams`), catalog request filtered by `dct:type` DigitalTwinRegistry; DCP presentation verified by Bob's connector, BPN checked in BDRS |
| 5 | `POST /v1/discover/shells` | EDR negotiation and transfer for the registry; lookup by part number through tx-data-proxy (siglet token, `Edc-Bpn` header) |
| 6 | `POST /v1/discover/shell/submodels` | for each aspect: catalog + EDR negotiation from the `subprotocolBody`, then `GET <href>` with the token; tx-data-proxy forwards to Bob's submodel dispatcher |

Configuration that the exchange needs on EDC 1.0 (all in `industry-core/ichub/make_config.py` and `ichub.sh`):
- one host name for Bob's Management API and DSP endpoint (`provider-gw`), because ICHub derives both from it;
- the unversioned DSP base URL in discovery (`…/api/v1/dsp`); connector discovery adds the 2025-1 version path;
- a usage policy per aspect in the consumer's governance (the journey passes it in the request);
- agreements for SingleLevelBomAsPlanned / SingleLevelUsageAsPlanned 3.0.0 next to PartTypeInformation.

## Test results

All runs after a full reset (`./stack.sh down && ./stack.sh up && ./ichub.sh up`), 2 Dec 2026.

### Dataspace Protocol and DCP TCKs

The fork's TCK harnesses (`edc-tests/e2e/dsp-tck-tests`, `edc-tests/e2e/dcp-tck-tests`) were ported to EDC 1.0 (commit
`c006ac86` on `edc-1.0`, local) and run against an embedded runtime built from the fork's control plane:

```bash
cd ../forks/tractusx-edc
export DOCKER_HOST=unix://$HOME/.orbstack/run/docker.sock TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock
./gradlew :edc-tests:e2e:dsp-tck-tests:test :edc-tests:e2e:dcp-tck-tests:test -DincludeTags="EndToEndTest"
```

| TCK | Version | Result | Areas |
|---|---|---|---|
| Dataspace Protocol TCK | 1.0.3 (also 1.0.1) | **65 of 65** | metadata 1, catalog 3, contract negotiation provider 15 / consumer 16, transfer process provider 15 / consumer 15 |
| Decentralized Claims Protocol TCK, verifier | 1.2.2 | **22 of 22** | self-issued ID token checks (4.3.x), presentation response checks (5.x): valid, more credentials than requested, missing, revoked, not yet valid, expired, schema violation, wrong holder |

In the DCP run every negative case is rejected for the reason the case is about (for example "The JWT id … was
already used", "Credential expired.", "Not all credential subject IDs match …").

Scope: both harnesses test the fork's control plane in an embedded runtime (with PostgreSQL for the DSP TCK), not
the stack's containers. The DCP run covers the verifier suite, that is the connector's DCP verification; the DCP
TCK's credential service and issuer suites against IdentityHub and IssuerService 1.0 are not run yet.

What it took on EDC 1.0:
- **Participant context.** The embedded runtimes need a `SingleParticipantContextSupplier`; a small test extension
  (`edc-tests/runtime/participant-context-provider`) builds it from `edc.participant.id` and
  `edc.participant.context.id`.
- **Class path.** `aws-s3-core` 0.18.0 (EDC Technology AWS has no 1.0 release yet) brings the 0.18 participant
  context SPI, whose `ParticipantContext` shadowed the 1.0 class: excluded in the test fixtures.
- **Dataspace profiles.** EDC 1.0 keeps the participant id extraction function and the trusted issuers in each
  dataspace profile; the tests wrap the profiles instead of the former registries.
- **DCP TCK 1.2.2 instead of 1.0.2.** 1.0.2 is built on Jackson 2 and json-schema-validator 2.0, EDC 1.0 on Jackson 3
  and json-schema-validator 3.0; on one class path the TCK's credential service failed. 1.2.2 uses the same
  libraries as EDC 1.0 and contains the TCK's own JTI fix.
- **capabilityInvocation.** Since 1.2 the DCP TCK accepts a presentation query only when the verifier's signing key
  is a `capabilityInvocation` method of its DID document (DCP 1.0, section 4.3). The test's DID document now lists
  it, like the documents IdentityHub publishes.

The Tractus-X TCKs run through TestLab: see the next table.

### Regression of the stack

Every suite ran twice after a full reset: once after the critical fixes, and once more with all images of the HIGH
fixes (patched registry, siglet, Python helpers, Vault, echo, ICHub on FastAPI 0.165 / Starlette 1.10, TestLab runner
on Starlette 1.x).

| Suite | Command | Umbrella 0.12.3 | EDC 1.0 stack |
|---|---|---|---|
| Data exchange, EDR, push, refusals | `./e2e.sh` | – | 18/18 |
| Tractus-X EDC E2E TCK (TestLab) | `./tck.sh` | – | 4/4 |
| TestLab connector-dtr-smoke (offer guard skipped by design) | `./smoke.sh` | 17/17 | 17/17 |
| CX-0126 Part Type TCK v2.1.1 (4 tests, 35 checks) | `./cx0126.sh` | 4/4 | 4/4 |
| Bruno data exchange | `bru run -r --env edc10-local` | – | 18/18 requests, 41/41 tests |
| Bruno Industry Core (positive and negative) | `bru run --env edc10-local --sandbox safe -r` | – | 38/38 requests, 73/73 tests |
| Industry Core Hub journey | `./ichub-journey.sh` | not deployed | 9/9 |
| Dataspace Protocol TCK 1.0.3 | fork harness (above) | – | 65/65 |
| DCP TCK 1.2.2, verifier suite | fork harness (above) | – | 22/22 |

## Bruno collections

Two collections, both in the Bruno app's workspace and runnable from the command line:

| Collection | Content | Run |
|---|---|---|
| [`bruno/tractusx-edc10-industry-core`](../../bruno/tractusx-edc10-industry-core) | Industry Core end to end: Bob provides a registry and a PartTypeInformation submodel as connector assets with an Alice-only access policy and the Industry Core usage policy; Alice finds the registry in Bob's catalog, the twin by part number and reads the submodel; 8 refusals; cleanup | `bru run --env edc10-local --sandbox safe -r` |
| [`bruno/tractusx-edc10-data-exchange`](../../bruno/tractusx-edc10-data-exchange) | Data exchange on EDC 1.0: catalog, negotiation, EDR, pull, push, refusals | `bru run -r --env edc10-local` |

The Industry Core collection is organised in five folders. Each request carries its own documentation (Bruno's
*Docs* tab) and tests; the collection's documentation explains the roles and the journey.

| Folder | Requests | What it shows |
|---|---|---|
| `00-Preflight` | 2 | the registry answers; both connectors have a pull data plane |
| `01-Provide` | 9 | submodel stored; registry and PartTypeInformation offered as assets; access policy (Alice only), registry and Industry Core usage policies; offers published; twin registered with `customerPartId` for Alice only |
| `02-Consume` | 11 | registry found in Bob's catalog, registry contract (EDR), registry address and token, twin by part number, twin read, PartTypeInformation offer found in the submodel descriptor, Industry Core contract, submodel token, PartTypeInformation fetched |
| `03-Refusals` | 8 | no token; forged token; unknown twin; part type is no part instance; the id for another customer stays hidden; a partner the twin is not shared with finds nothing; a usage purpose Bob did not offer is refused; an unpublished asset is not in the catalog |
| `04-Cleanup` | 8 | twin, contract definitions and policies deleted; assets in use by agreements cannot be deleted (409) |


## Security

Details in [`../SECURITY.md`](../SECURITY.md). In short, after `./security-scan.sh` on 2 Dec 2026:

- **CRITICAL: 25 → 2.** Both are Spring MVC findings in the Digital Twin Registry (CVE-2026-47884, CVE-2026-47890).
  They are not exploitable in the registry, which has no view rendering and no SSE, and they are fixed only in
  Spring 7 (upstream registry on Spring Boot 4).
- **HIGH: every finding with a fixed version is fixed.**
  - Jackson 2.23.0 in the fork and the IdentityHub/IssuerService launchers.
  - Upgraded base images for PostgreSQL, Vault, the registry, nginx, echo, the ICHub frontend and the Python helpers.
  - The registry's libraries on fixed patch releases; siglet with the fixed libssl3.
  - ICHub and TestLab on FastAPI/Starlette 1.x and fixed Python packages; pip removed where nothing needs it.
- **What is left:** Debian packages without a fixed version (ICHub backend and TestLab runner on `python:*-slim`) and
  go-jose v3 in Vault.
- **CVE-2026-126086** (presentation validation): fixed in EDC 1.0.0-RC8 and in EDC 0.18.2 (BDRS).
- Every port of the stack is bound to `127.0.0.1`; the credentials are local test values.

## NOTICE

This work is licensed under the [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/legalcode).

- SPDX-License-Identifier: CC-BY-4.0
- SPDX-FileCopyrightText: 2026 Contributors to the Eclipse Foundation
