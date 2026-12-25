# The Industry Core on Tractus-X EDC 1.0

This document describes how the Industry Core runs on a local Tractus-X EDC 1.0 stack (EDC 1.0.0, Management API
v4), how participants are onboarded, which calls the Industry Core Hub makes, and how the stack was tested: the
Dataspace Protocol, DCP and Data Plane Signaling TCKs, the Tractus-X TCKs, the Bruno collections and a vulnerability
scan.

It complements:
- [`../README.md`](../README.md): how to start the stack and what `stack.sh up` does;
- [`../INDUSTRY-CORE-PLAN.md`](../INDUSTRY-CORE-PLAN.md): the plan with its phases and progress;
- [`../SECURITY.md`](../SECURITY.md): the vulnerability scan in detail.

## Components

| Component | Version / branch | Role |
|---|---|---|
| Tractus-X EDC | fork `ma3u/tractusx-edc`, branch `edc-1.0.0` (EDC 1.0.0; `edc-1.0`: RC9) | provider and consumer connectors, classic single participant runtimes, Management API v4 |
| IdentityHub, IssuerService | EDC 1.0.0 (`runtimes/`) | wallets, DIDs, STS; issues Membership, BPN and DataExchangeGovernance credentials (VCDM 2.0 JOSE) |
| BDRS | `feat/vcdm2-presentations` (EDC 0.18.2) | BPN to DID directory; verifies VCDM 2.0 presentations |
| siglet, tx-data-proxy | siglet 0.1.8, stack's `tx-data-proxy` | data plane: siglet issues and checks EDR tokens, the proxy forwards PULL requests and pushes PUSH transfers |
| Digital Twin Registry | 0.12.0 | Bob's registry, behind his connector |
| Industry Core Hub | backend `feat/edc-1.0-local-stack`, frontend `main` | Bob's provider UI/API and Alice's consumer side |
| Tractus-X SDK | `feat/edc-1.0-neptune-0.8.x` (ICHub), `feat/edc-1.0-management-api-v4` (TestLab) | Management API v4 client ("neptune") |
| plain | upstream release image `ghcr.io/eclipse-edc/controlplane:1.0.0` + `tractusx-profile/` | a Catena-X participant without Tractus-X EDC code, Management API v5; see [Tractus-X profile on the upstream EDC image](#tractus-x-profile-on-the-upstream-edc-image-7-december-2026) |

## Onboarding of the participants

`./stack.sh up` onboards the provider (Bob, `BPNL000000000001`), the consumer (Alice, `BPNL000000000002`) and a
partner (Charlie, `BPNL000000000003`): it creates the issuer, the participant contexts with keys, DIDs and STS
accounts, issues the three credentials over DCP, registers each BPN in BDRS, starts the connectors and registers their
data planes. Charlie is a member Bob lets into his registry but releases no part ids to (CX-0126 TC-17 from his side);
he only pulls, so he gets no push data plane. `./stack.sh partner` adds him to a stack that is already running.

```mermaid
sequenceDiagram
    autonumber
    actor Op as Operator (stack.sh)
    participant IS as IssuerService 1.0
    participant DB as PostgreSQL (attestations)
    participant IH as IdentityHub 1.0
    participant BDRS as BDRS
    participant EDC as Connector (EDC 1.0)
    participant DP as siglet / tx-data-proxy

    Note over Op,IS: Issuer
    Op->>IS: POST /api/identity/v1/participants (issuer context, IssuerService endpoint)
    IS-->>Op: issuer DID did:web:issuerservice… published
    Op->>IS: POST /api/admin/v1/participants/{issuer}/attestations (database attestation)
    Op->>IS: POST …/credentialdefinitions (Membership, BPN, DataExchangeGovernance)

    loop provider (Bob, BPNL…01) and consumer (Alice, BPNL…02)
        Note over Op,IH: Participant in the IdentityHub
        Op->>IH: POST /api/identity/v1/participants (EC key, CredentialService + DSP endpoints)
        IH-->>Op: participant context, STS client secret
        Op->>IH: POST …/participants/{ctx}/dids/publish
        Note over Op,DB: Holder at the issuer
        Op->>IS: POST /api/admin/v1/participants/{issuer}/holders
        Op->>DB: INSERT custom_attestation_claims (BPN, membership, governance 1.0)
        Note over Op,IS: Credentials over DCP (VCDM 2.0 JOSE)
        Op->>IH: POST …/participants/{ctx}/credentials/request
        IH->>IS: DCP CredentialRequestMessage (self-issued ID token)
        IS->>DB: read attestation claims
        IS->>IH: DCP CredentialMessage: Membership, BPN, DataExchangeGovernance
        IH-->>IH: store credentials in the wallet
        Op->>IH: GET …/participants/{ctx}/credentials (wait for 3)
        Note over Op,BDRS: BPN directory
        Op->>BDRS: POST /api/management/bpn-directory {bpn, did}
    end

    Note over Op,EDC: Connectors
    Op->>EDC: write config/{ctx}.properties (participant id + context, STS client, trusted issuer, BDRS), docker compose up
    EDC->>IH: resolve own DID document
    loop provider and consumer
        Op->>EDC: PUT /management/v4/dataplanes siglet-{ctx} (HttpData-PULL)
        Op->>EDC: PUT /management/v4/dataplanes tx-pusher-{ctx} (HttpData-PUSH)
        EDC-)DP: Data Plane Signaling registered (siglet :8081, tx-data-proxy /signaling/{ctx})
    end
```

Source: [`sequences/onboarding.mmd`](sequences/onboarding.mmd) (Mermaid; GitHub renders it, `mmdc` exports SVG/PNG).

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

```mermaid
sequenceDiagram
    autonumber
    actor U as User (ichub-journey.sh)
    participant HUB as Industry Core Hub
    participant DISC as discovery-mock
    participant CEDC as Alice's connector (consumer)
    participant WAL as IdentityHub + BDRS
    participant PEDC as Bob's connector (provider-gw)
    participant DP as siglet + tx-data-proxy
    participant DTR as Bob's Digital Twin Registry

    Note over U,DTR: Provider side: Bob shares a part type with Alice
    U->>HUB: POST /v1/partner-management/business-partner (Alice, BPNL…02)
    U->>HUB: POST /v1/part-management/catalog-part (manufacturerPartId)
    U->>HUB: POST /v1/share/catalog-part (Alice, customerPartId)
    HUB->>HUB: generate PartTypeInformation, SingleLevelBomAsPlanned, SingleLevelUsageAsPlanned
    HUB->>PEDC: Management API v4: assets, policies, contract definitions (registry + 3 aspects)
    HUB->>DTR: POST /shell-descriptors (shell + 3 submodel descriptors, customerPartId for BPNL…02 only)
    HUB-->>U: twin with 3 aspects

    Note over U,DTR: Consumer side: find Bob's registry by BPN
    U->>HUB: POST /v1/discover/registries {counterPartyId: BPNL…01}
    HUB->>DISC: token, Discovery Finder, EDC Discovery (BPNL…01)
    DISC-->>HUB: DSP base URL http://provider-gw:8080/api/v1/dsp
    HUB->>CEDC: POST /v4/connectordiscovery/dspversionparams
    CEDC->>PEDC: GET /.well-known/dspace-version
    CEDC-->>HUB: DSP 2025-1 address, Bob's DID
    HUB->>CEDC: POST /v4/catalog/request (dct:type DigitalTwinRegistry)
    CEDC->>WAL: STS: self-issued token with access token
    CEDC->>PEDC: DSP CatalogRequestMessage + token
    PEDC->>WAL: DCP presentation query (Alice's CredentialService), BDRS: DID → BPN
    WAL-->>PEDC: VCDM 2.0 presentation (Membership, BPN, DataExchangeGovernance)
    PEDC-->>CEDC: catalog filtered by the access policy
    CEDC-->>HUB: registry offer(s)

    Note over U,DTR: Find the twin by part number
    U->>HUB: POST /v1/discover/shells {manufacturerPartId}
    HUB->>CEDC: POST /v4/edrs (negotiation + transfer, registry offer)
    CEDC->>PEDC: DSP ContractRequest … Agreement, TransferRequest
    PEDC->>DP: Data Plane Signaling: start, siglet issues the access token
    CEDC-->>HUB: EDR (endpoint + token)
    HUB->>DP: POST /lookup/shellsByAssetLink, GET /shell-descriptors/{id} (Bearer EDR token)
    DP->>DP: verify token with siglet, add Edc-Bpn: BPNL…02
    DP->>DTR: forward to the asset's baseUrl
    DTR-->>HUB: twin as Alice may see it (customerPartId included)
    HUB-->>U: shell descriptor

    Note over U,DTR: Read the three aspects
    U->>HUB: POST /v1/discover/shell/submodels {id, governance per aspect}
    loop PartTypeInformation, SingleLevelBomAsPlanned, SingleLevelUsageAsPlanned
        HUB->>CEDC: catalog request + POST /v4/edrs (asset id from subprotocolBody)
        CEDC->>PEDC: DSP negotiation + transfer (usage policy checked against governance)
        CEDC-->>HUB: EDR
        HUB->>DP: GET {href} (Bearer EDR token)
        DP->>HUB: forward to Bob's /v1/submodel-dispatcher/…
        HUB-->>DP: aspect document
        DP-->>HUB: aspect document
    end
    HUB-->>U: 3 submodels (same catenaXId)
```

Source: [`sequences/ichub-data-exchange.mmd`](sequences/ichub-data-exchange.mmd).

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

All runs after a full reset (`./stack.sh down && ./stack.sh up && ./ichub.sh up`), 2 Dec 2026. The run on EDC 1.0.0-RC9 of
7 December 2026 is below, under [EDC 1.0.0-RC9, 7 December 2026](#edc-100-rc9-7-december-2026), and what has run on the
final release so far under [EDC 1.0.0, 20 December 2026](#edc-100-20-december-2026).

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
the stack's containers. The DCP run covers the verifier suite, that is the connector's DCP verification.

The DCP TCK's credential service and issuer suites run against the stack's IdentityHub and IssuerService with
`./dcp-tck.sh` (a compose project of its own, `docker-compose.dcp-tck.yml`). The two runtimes are in-memory variants
of `runtimes/identity-hub` and `runtimes/issuerservice` (same upstream BOMs as the stack) with the hooks
IdentityHub's own TCK tests install: `runtimes/identity-hub-tck` creates the holder and accepts the TCK's scope format,
`runtimes/issuerservice-tck` creates the issuer, the TCK's holder, an attestation and the two credential definitions
the TCK asks for.

| DCP TCK 1.2.2 package | Against | Result |
|---|---|---|
| `presentation.cs`, Verifiable Presentation Protocol (the TCK queries) | IdentityHub | **19 of 19** |
| `issuance.cs`, Credential Issuance Protocol (the TCK issues) | IdentityHub | **35 of 35** |
| `issuance.issuer`, Credential Issuance Protocol (the TCK is the holder) | IssuerService | **41 of 41** |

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

![Bruno regression](image.png)
EDC 1.0 Tests for EDC 1.0 overview



Every suite ran twice after a full reset: once after the critical fixes, and once more with all images of the HIGH
fixes (patched registry, siglet, Python helpers, Vault, echo, ICHub on FastAPI 0.165 / Starlette 1.10, TestLab runner
on Starlette 1.x).

| Suite | Command | Umbrella 0.12.3 | EDC 1.0 stack |
|---|---|---|---|
| Data exchange, EDR, push, refusals | `./e2e.sh` | – | 18/18 |
| Tractus-X EDC E2E TCK (TestLab) | `./tck.sh` | – | 4/4 |
| TestLab connector-dtr-smoke (offer guard skipped by design) | `./smoke.sh` | 17/17 | 17/17 |
| CX-0126 Part Type TCK v2.1.1 (4 tests, 35 checks) | `./cx0126.sh` | 4/4 | 4/4 |
| CX-0126 TC-17 as Charlie, the partner without a release (4 checks) | `./cx0126.sh` (`industry-core/cx0126-partner`) | – | 1/1 |
| CX-0126 SingleLevelBomAsPlanned / UsageAsPlanned (20 checks) | `./cx0126.sh` (`industry-core/cx0126-planned`) | – | 2/2 |
| CX-0127 serialized parts: SerialPart, BomAsBuilt, UsageAsBuilt (30 checks) | `./cx0126.sh` (`industry-core/cx0127-built`) | – | 3/3 |
| CX-0126 Unique ID Push connect-to-parent through the provider's data plane (8 checks) | `./cx0126.sh` (`industry-core/cx0126-uniqueid`) | – | 1/1 |
| Bruno data exchange | `bru run -r --env edc10-local` | – | 18/18 requests, 41/41 tests |
| Bruno Industry Core (positive and negative; partner, BOM as planned, serialized parts, Unique ID Push) | `bru run --env edc10-local --sandbox safe -r` | – | 148/148 requests, 330/330 tests |
| Bruno onboarding and identity (positive and negative) | `tools/sync-secrets.sh && bru run --env edc10-local --sandbox safe -r` | – | 33/33 requests, 80/80 tests |
| Industry Core Hub journey | `./ichub-journey.sh` | not deployed | 9/9 (10/10 since Bob is registered in his own ICHub, 4 Dec) |
| Dataspace Protocol TCK 1.0.3 | fork harness (above) | – | 65/65 |
| DCP TCK 1.2.2, verifier suite | fork harness (above) | – | 22/22 |
| DCP TCK 1.2.2, credential service and issuer suites | `./dcp-tck.sh` | – | 19/19, 35/35, 41/41 |
| Industry Core Hub backend unit tests | pytest in the ICHub image | – | 637 passed, 15 skipped |

On 4 December 2026 the TestLab suites ran again on the running stack (no reset), with the same results: `./tck.sh`
4/4, `./smoke.sh` 17/17, `./cx0126.sh` 4/4, 1/1, 2/2, 3/3. Since then they run in GitHub Actions on every push, together
with `./e2e.sh`, the three Bruno collections (`bru run`, JUnit results as an artifact), the ICHub journey and the MCP
add-on: workflow
[`.github/workflows/stack-tests.yml`](../.github/workflows/stack-tests.yml), runs on
[GitHub](https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml).

The rows from `./e2e.sh` to `./dcp-tck.sh` ran once more after a full reset with the cx-policy fix (fork `46d988a5`)
and the third participant, all green. The two Bruno rows with the partner, BOM, serialized part and identity folders
ran after `./stack.sh down && ./stack.sh up` with the identity ports published (below), each twice in a row.

### EDC 1.0.0, 20 December 2026

Eclipse EDC 1.0.0 was released on 18 Dec. The stack's branch `edc-1.0.0` runs the connectors (fork branch `edc-1.0.0`),
IdentityHub and IssuerService on 1.0.0, with the upstream Flyway migration images, and plain on the upstream release
image `ghcr.io/eclipse-edc/controlplane:1.0.0`. Changes and their state:
[issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2).

| Suite | Command | Result |
|---|---|---|
| Data exchange, EDR, push, refusals | `./e2e.sh` | 18/18 (also with `edc.iam.presentation.vcdm20.plain.enabled=true` in IdentityHub, and with plain running) |
| DCP TCK 1.3.0, credential service and issuer suites | `./dcp-tck.sh` | 19/19, 35/35, 41/41 |
| DCP TCK 1.2.2, same suites | `DCP_TCK_VERSION=1.2.2 ./dcp-tck.sh` | 19/19, 35/35, 41/41 |
| DPS TCK 1.3.4: siglet provider, siglet consumer, siglet HTTP profile, tx-data-proxy | `./dps-tck.sh` | 33 passed, 0 failed, 7 known (8 + 3, 8 + 3, 5 + 1, 12/12) |
| Catena-X policy set on the upstream image | `./plain.sh test`, step 1 | 45/45 |
| Gate: plain against the Tractus-X connectors, both directions, restart | `./plain.sh test` | 11/11 |
| Connectors on PostgreSQL and Vault: e2e, restart of all three, e2e again, plain gate | `./e2e.sh`, `docker compose restart`, `./plain.sh test` | 18/18, all entities, data planes and the EDR kept, 18/18, 11/11 |
| Tractus-X EDC E2E TCK via TestLab | `./tck.sh` | 4/4 |
| TestLab connector-dtr-smoke | `./smoke.sh` | 16 passed, 1 failed, 1 skipped: `dataplane-callback`, see below |
| TestLab CX-0126: part type twin, PartTypeInformation, TC-17, BOM as planned, CX-0127 | `./cx0126.sh` | 4/4, 1/1, 2/2, 3/3, 1/1 |
| Industry Core Hub journey (SDK dialect neptune, 0.8 line) | `./ichub.sh up && ./ichub-journey.sh` | 10/10 |
| ICHub MCP add-on | `./ichub-mcp.sh tools`, `./ichub-mcp.sh call get_connector_info` | 19 tools; connector info: EDC 1.0, Management API v4, DSP 2025-1 |

Four findings on the way:

- **Set operators bind the right operand as a list** ([Connector #6355](https://github.com/eclipse-edc/Connector/pull/6355)).
  A comma separated string, the form Tractus-X policies use, arrives as a list of one string. Three policy cases
  failed (a BPN list, two regions, two usage restrictions) until the CEL expressions split every element of the list;
  see [tractusx-profile/](../tractusx-profile/README.md#the-policy-set). The test endpoint takes lists now
  ([#6346](https://github.com/eclipse-edc/Connector/issues/6346)), so `seed.py test` sends them as lists; the 45 cases
  also pass with every list sent as one comma separated string.
- **DCP TCK 1.3.0** delivers VC 2.0 JOSE credentials and reads only the plain VP JWT; see the README. Upstream:
  [IdentityHub #1389](https://github.com/eclipse-edc/IdentityHub/pull/1389) and
  [dcp-tck #257](https://github.com/eclipse-dataspacetck/dcp-tck/issues/257).

- **A participant can't negotiate with itself on SQL stores.** TestLab's `dataplane-callback` test lets the engine
  connector negotiate with its own DSP endpoint (consumer to consumer, one participant context). EDC 1.0.0 keeps one
  agreement per participant context: `edc_contract_agreement` has `UNIQUE (agr_agreement_id,
  agr_participant_context_id)`. The consumer side stores the agreement, the provider side of the same negotiation
  hits the key (`duplicate key value violates unique constraint`) and the negotiation ends `TERMINATED`. The
  in-memory store keys by `agr_id` and lets it pass, which is why the test passed on RC9 (memory runtime). Twice
  the same result; nothing in this stack causes it, so the test fails on every EDC 1.0 connector with SQL
  persistence. A fix belongs to TestLab (a second participant as the partner) or to EDC (memory and SQL store
  should agree); not decided yet.

Not run again on 1.0.0 yet: the fork's DSP and DCP verifier harnesses and the Bruno collections. Their last results
are the RC9 run below. `ichub.sh up` waits for the backend now; before, `ichub-journey.sh` run right after it could
start before the backend answered (CI waited in the workflow).

**SQL persistence.** Since 20 Dec the connectors run the fork's `edc-controlplane-postgresql-hashicorp-vault`: one
PostgreSQL database per connector, the schema from the fork's Flyway migrations at start (V1_0_0 to V1_12_0), the
STS client secret and the EDR tokens in Vault under `secret/<connector>/`. Before the gate, `docker compose restart`
of all three connectors: assets, policies, contract definitions, negotiations, agreements, transfers, the
registered data planes and the consumer's EDR were all still there, the EDR API answered with the data address,
and e2e passed again (18/18) without registering the data planes again. Three things were fixed in the fork on the
way (branch `edc-1.0.0`):
- EDC 1.0 loads the SQL stores and HashiCorp Vault only when `edc.feature.persistence=postgres` and
  `edc.feature.vault=hashicorp` are set; without them the runtime stopped at start. The launcher selects both itself
  now (`PostgresqlHashicorpVaultFeatures`, a configuration extension: env and system properties still override).
- The runtime no longer creates tables (#6339), and the migrations ended at the RC8 schema. `V1_12_0` adds the
  tables of the newer upstream stores, copied from upstream's `V1.0.0__init.sql`; compared on two scratch
  databases, the connector schema now has every upstream 1.0.0 table except the target node directory and the
  federated catalog, which this runtime does not use.
- The 1.0 SQL BOM brought the federated catalog cache back into the launcher (the exclusion in
  `edc-controlplane-base` does not reach it); the launcher excludes it again.
`CONNECTOR_JAR=edc-runtime-memory.jar ./stack.sh up` still runs the in-memory runtime.

### EDC 1.0.0-RC9, 7 December 2026

The stack on EDC **1.0.0-RC9** (fork `88f1b344` on `edc-1.0`, stack `54b097a`): connectors, IdentityHub and
IssuerService on RC9. Started from empty containers on the laptop (`tools/stacks.sh start edc10` in the Bruno
workspace, that is `./stack.sh up && ./ichub.sh up`), then every suite once, in this order:

| Suite | Command | Result |
|---|---|---|
| Data exchange, EDR, push, refusals | `./e2e.sh` | 18/18 |
| Tractus-X EDC E2E TCK (TestLab) | `./tck.sh` | 4/4 |
| TestLab connector-dtr-smoke (offer guard skipped by design) | `./smoke.sh` | 17/17, 1 skipped |
| CX-0126 Part Type TCK, TC-17 as Charlie, BOM as planned, CX-0127 serialized parts, Unique ID Push | `./cx0126.sh` | 4/4, 1/1, 2/2, 3/3, 1/1 |
| Bruno data exchange | `bru run -r --env edc10-local` | 18/18 requests, 41/41 tests |
| Bruno Industry Core | `bru run --env edc10-local --sandbox safe -r` | 148/148 requests, 330/330 tests |
| Bruno onboarding and identity | `tools/sync-secrets.sh && bru run --env edc10-local --sandbox safe -r` | 33/33 requests, 80/80 tests |
| Industry Core Hub journey | `./ichub-journey.sh` | 10/10 |
| ICHub MCP add-on | `./ichub-mcp.sh tools`, `./ichub-mcp.sh call get_connector_info` | passed |
| DCP TCK 1.2.2, credential service and issuer suites | `./dcp-tck.sh` | 19/19, 35/35, 41/41 |

In all **512 passed, 0 failed, 1 skipped** across the suites that CI runs, plus 95 of 95 in the DCP TCK. GitHub Actions
ran the same suites on RC9 the same morning, from empty volumes:
[run #13](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47776955144), 512 passed, 0 failed, 1 skipped, in
14 min 36 s.

#### All TCKs on RC9

The fork's two harnesses ran on RC9 the same afternoon, with the command from
[Dataspace Protocol and DCP TCKs](#dataspace-protocol-and-dcp-tcks). On RC9 they first did not boot: the e2e fixtures
pull in `aws-s3-core` 0.18.0, whose `S3CoreExtension` uses a transfer-spi type that RC9 removed
(`NoClassDefFoundError: ProcessRemoteMessage`). The TCKs use no S3, so both harnesses now keep `aws-s3-core` off their
test runtime class path (fork `1034de31`). Together with the stack runs above, every TCK there is for this stack:

| TCK | Version | Against | Result |
|---|---|---|---|
| Dataspace Protocol TCK | 1.0.3 | fork control plane, embedded, PostgreSQL | **65/65** (metadata 1, catalog 3, negotiation 15 + 16, transfer 15 + 15) |
| DCP TCK, verifier | 1.2.2 | fork control plane, embedded | **22/22** |
| DCP TCK, credential service (presentation, issuance) | 1.2.2 | IdentityHub RC9 | **19/19, 35/35** |
| DCP TCK, issuer | 1.2.2 | IssuerService RC9 | **41/41** |
| Tractus-X EDC E2E TCK (TestLab) | – | running stack | **4/4** |
| CX-0126 Part Type TCK v2.1.1 | 2.1.1 | running stack | **4/4** |
| Data Plane Signaling TCK, control plane (CP_C, CP_P) | 1.3.3 | fork control plane, embedded, in memory | **11/11** |
| Data Plane Signaling TCK, push (DP_P_PUSH, DP_C_PUSH) | 1.3.3 | `tx-data-proxy` | **12/12** |
| Data Plane Signaling TCK, HTTP pull profile | 1.3.3 | siglet 0.1.7 | **5/5** |
| Data Plane Signaling TCK, pull (DP_P_PULL, DP_C_PULL) | 1.3.3 | siglet 0.1.7, provider and consumer | **4/11, 4/11** |

In all 226 of 240 TCK cases passed. The 14 that did not are all siglet's, 7 on each siglet; none is in the
connectors, the identity services or `tx-data-proxy`.

#### Data Plane Signaling TCK

dps-tck 1.3.3 is the release RC9 pins. It checks the signaling between a control plane and its data planes, from
either side: the TCK plays the data plane against a control plane, and the control plane against a data plane.

**Control plane.** `edc-tests/e2e/dps-tck-tests` in the fork runs the TCK in JUnit against an embedded
`edc-runtime-memory`, the runtime this stack ran until 20 Dec (module `edc-tests/runtime/runtime-dps`, after the upstream
`system-tests/tck/dps-tck-*`). The TCK is registered as the data plane, an agreement between the TCK's participants
is stored, and the TCK gets a webhook to start a transfer as the consumer. All 11 cases pass: the provider control
plane sends start, suspend, resume, terminate and completed to its data plane, the consumer sends prepare and takes
the started notification with the provider's data address, both handle a data plane that answers 202 and calls back.

```bash
cd ../forks/tractusx-edc
./gradlew :edc-tests:e2e:dps-tck-tests:test -DincludeTags="EndToEndTest"
```

**Data planes.** `./dps-tck.sh` runs the TCK's container on the stack's network, as the control plane of each data
plane (needs the running stack; also a step in CI):

| Target | Package | Result |
|---|---|---|
| `siglet-provider`, `siglet-consumer` as they run (transfer type `HttpData-PULL`) | `dataplane.pull` | 4/11 each |
| a throwaway siglet whose endpoint type is the profile's IRI | `dataplane.http.pull` | 5/5 |
| a throwaway `tx-data-proxy` whose control plane is the TCK (`DPS_TCK_SENTINELS=true`) | `dataplane.push` | 12/12 |

The 7 siglet cases that fail, on both siglets:

- **4: a siglet bug.** Suspend or terminate of a flow that holds no token answers 500 (DP_P_PULL:02-02, a terminate
  after a suspend; DP_C_PULL:01-02, 02-01, 02-02, a consumer flow after prepare). In siglet 0.1.7 (and on main as of
  7 December) `cleanup_tokens` ignores `TokenNotFound` from `revoke_token`, but then calls `remove_token`, which fails
  with "Token not found" as well. In the stack a control plane would get this 500 when it terminates a suspended
  pull transfer, or a consumer's pull transfer before it started.
- **3: a test hook siglet does not have.** The TCK cannot make a data plane answer asynchronously or finish a pull by
  itself, so it names sentinel agreements, `async` and `complete`, that the data plane under test must honour through
  a hook (as the upstream data plane SDK's TCK test does). siglet answers synchronously and never completes a pull:
  DP_P_PULL:04-01, DP_C_PULL:04-01 (async), DP_C_PULL:03-01 (complete). Not a fault of siglet.

What the TCK found in this stack, and what changed:

- **`tx-data-proxy` failed all 12 push cases.** It answered on paths other than the specification's, without the
  data flow's id or state, kept no state, sent empty callbacks and an empty `endpointProperties` (which the DSP
  schema forbids). It now serves `<base>/dataflows/…` (the short paths stay), keeps each flow's state with
  `GET …/status`, answers and calls back with a `DataFlowStatusMessage` and leaves out empty endpoint properties. Its
  `DPS_TCK_SENTINELS` mode, only for the TCK's instance, honours the sentinels and pushes nothing (`./e2e.sh`,
  `./smoke.sh` check the delivery).
- **A push transfer never reached COMPLETED.** A small push was done before the provider had released the transfer
  process, so its completed callback got 409 ("already leased") and was dropped; the transfer stayed STARTED. The
  proxy now repeats a callback that gets 409 for up to 5 s. `./smoke.sh` "Transfer, pushed": the provider's transfer
  process is COMPLETED now, STARTED before.
- **The siglets' endpoint type.** `config/siglet-*.toml` give pull data addresses the endpoint type `HTTP`; the HTTP
  pull profile asks for `https://w3id.org/dspace-sig/profile/http-pull`. With that type siglet passes the profile
  (5/5); with `HTTP` its first case fails. The stack keeps `HTTP` for now; switching needs the pull suites run again.

After these changes `./e2e.sh` 18/18, Bruno data exchange 41/41 and `./smoke.sh` 17/17 (1 skipped) again.

Not run again on RC9: the ICHub backend unit tests; their last results are in the table above.

### Tractus-X profile on the upstream EDC image, 7 December 2026

The EDC core team recommends upstream images and a *profile*, a set of configuration loaded into the runtime
([#1](https://github.com/ma3u/tractusx-edc10-stack/issues/1)). What still needs code goes into a
[thin Tractus-X image](../tractusx-image/README.md), added on 25 December. The Tractus-X profile carries
what Tractus-X EDC added for Catena-X. The stack runs it as a fourth participant, `plain` (BPNL000000000004): the upstream control plane image
`ghcr.io/eclipse-cfm/platform-images/controlplane` (EDC 1.0.0-SNAPSHOT, pinned by digest; since 1.0.0 the release
image `ghcr.io/eclipse-edc/controlplane:1.0.0`, see [EDC 1.0.0](#edc-100-20-december-2026)) with PostgreSQL and its
Flyway migration image, HashiCorp Vault and a siglet, and not one Tractus-X EDC module.

The profile, [tractusx-profile/](../tractusx-profile/README.md), has two halves:

- **Configuration**, loaded at start-up: the DSP 2025-1 dataspace profile with the Catena-X vocabulary and JSON-LD
  contexts, the trusted issuer, the DCP scopes and the cached JSON-LD documents (`edc.dataspace.profiles.*`,
  `edc.iam.dcp.scopes.*`, `edc.jsonld.document.*`).
- **The policy set**, seeded through Management API v5: one CEL expression for each of the 28 Catena-X left operands
  that Tractus-X EDC's `cx-policy` evaluates (credentials, BPN, partner groups instead of BPN groups, contract terms,
  dates and durations). Upstream has no configuration loader for CEL expressions or partners.

```bash
./plain.sh up      # migrations, runtime, participant context, policy seed, demo partners and offers
./plain.sh test    # policy cases and the gate (plain-e2e.sh)
```

| Check | Result |
|---|---|
| Catena-X policy cases on the image's CEL engine (`POST /v5/celexpressions/test`) | **45/45** |
| Catalog of plain: the Tractus-X consumer (BPN list, partner group tier1) sees both offers, the partner (tier2) none | passed |
| Negotiations under FrameworkAgreement, UsagePurpose, ContractReference, DataUsageEndDate | 2 × FINALIZED |
| HttpData-PULL transfer, access token from `siglet-plain` | STARTED, token held by the consumer |
| plain as consumer (Management API v5): catalog and negotiation with the Tractus-X provider | FINALIZED |
| Restart: 28 expressions and the offers still there (PostgreSQL) | passed |
| Gate `plain-e2e.sh` | **11/11** (12/12 since 20 Dec, with the check that the policies load from configuration) |
| The stack's `./e2e.sh` with plain running | 18/18 |

Interop, Tractus-X EDC 1.0 with a plain connector:

- **`token-interceptor`.** Tractus-X EDC stripped `Bearer ` from DSP calls unless the URL contained `/2025-1`, so the
  profile had to be named `2025-1`. Fixed in my port (`63d0b64a`); since 20 Dec the profile is named `tractusx`.
- **JSON-LD.** Tractus-X sends the `tractusx/auth/v1.0.0` context, which plain needs as a cached document.
- **Scope alias.** IdentityHub accepts only the `org.eclipse.dspace.dcp.vc.type` alias.
- **BPN.** It is read from the BpnCredential (Tractus-X uses BDRS).
- **DCP scopes.** POLICY scopes were not applied to the provider's agreement message, so all DCP scopes are DEFAULT.

On the image itself: `/api/check/health` answers 404 with PostgreSQL (readiness works), and the CEL test endpoint
takes right operands as strings only.

The EDC team's answer, 9 December 2026 ([Connector discussion #6341](https://github.com/eclipse-edc/Connector/discussions/6341)): this is the intended shape of a
profile. A loader for CEL expressions from configuration is coming
([#6345](https://github.com/eclipse-edc/Connector/issues/6345)); partners and partner groups stay a seed per
participant. POLICY scopes apply only to catalog, contract and transfer requests by design, so DEFAULT scopes, the
same in every participant, are the right fix ([docs PR](https://github.com/eclipse-edc/eclipse-edc.github.io/pull/280)).
The `2025-1` name is a workaround to fix in Tractus-X EDC. What stays code (presentation cache, DID/BPN discovery)
needs a Tractus-X image built from the BOM, which CFM can still deploy. The right operand of the set operators will
always be a list ([#6347](https://github.com/eclipse-edc/Connector/issues/6347)), and the CEL test endpoint's
schema is a bug ([#6346](https://github.com/eclipse-edc/Connector/issues/6346)).

Adopted on 20 Dec 2026, on EDC 1.0.0: the CEL expressions load from configuration (`tractusx-profile/policies/cx-policy.properties`),
the profile is named `tractusx`, and the global `edc.iam.trustedissuer.cx.id` is gone. Gate 12/12, the 45 policy cases,
`e2e.sh` 18/18.

Not done:

- token-checked data access for plain;
- the DSP, DCP and DPS TCKs against the image;
- migration of Tractus-X 0.x data (BPN groups to partner groups);
- Helm values;
- `Dismantler.activityType`/`allowedBrands`;
- the pre-2025 policy vocabulary.

## Bruno collections

Three collections, all in the Bruno app's workspace and runnable from the command line:

| Collection | Content | Run |
|---|---|---|
| [`bruno/tractusx-edc10-industry-core`](https://github.com/ma3u/tractusx-edc10-industry-core) | Industry Core end to end: Bob provides a registry and a PartTypeInformation submodel as connector assets with an Alice-only access policy and the Industry Core usage policy; Alice finds the registry in Bob's catalog, the twin by part number and reads the submodel; 8 refusals; Charlie, a partner with registry access but no released ids; bill of material as planned (CX-0126); serialized parts and bill of material as built (CX-0127); cleanup; the contract negotiation step by step on the Management API v4; the rest of the AAS Registry API; Unique ID Push both ways, through the receiver's data plane | `bru run --env edc10-local --sandbox safe -r` |
| [`bruno/tractusx-edc10-onboarding`](https://github.com/ma3u/tractusx-edc10-onboarding) | The identity layer: IdentityHub (DID documents, wallets, STS, DCP presentation query), IssuerService (DCP issuance), BDRS (BPN → DID); onboarding a new participant; 8 refusals; cleanup | `tools/sync-secrets.sh && bru run --env edc10-local --sandbox safe -r` |
| [`bruno/tractusx-edc10-data-exchange`](https://github.com/ma3u/tractusx-edc10-data-exchange) | Data exchange on EDC 1.0: catalog, negotiation, EDR, pull, push, refusals | `bru run -r --env edc10-local` |

The Industry Core collection is organised in eleven folders. Each request carries its own documentation (Bruno's
*Docs* tab) and tests; the collection's documentation explains the roles and the journey.

| Folder | Requests | What it shows |
|---|---|---|
| `00-Preflight` | 2 | the registry answers; all three connectors have a pull data plane |
| `01-Provide` | 10 | submodel stored; registry and PartTypeInformation offered as assets; access policies (Alice only for the submodels, Alice and Charlie for the registry: a two-BPN list operand), registry and Industry Core usage policies; offers published; twin registered with `customerPartId` for another customer only |
| `02-Consume` | 11 | registry found in Bob's catalog, registry contract (EDR), registry address and token, twin by part number, twin read, PartTypeInformation offer found in the submodel descriptor, Industry Core contract, submodel token, PartTypeInformation fetched |
| `03-Refusals` | 8 | no token; forged token; unknown twin; part type is no part instance; the id for another customer stays hidden; a partner the twin is not shared with finds nothing; a usage purpose Bob did not offer is refused; an unpublished asset is not in the catalog |
| `04-Partner` | 7 | Charlie (own connector): the registry offer is in his catalog, the PartTypeInformation offer is not; registry contract and token; a lookup by Alice's part number with `Edc-Bpn` set to Alice's BPN finds nothing; the twin shows only public ids; with Alice's offer id the negotiation is TERMINATED ("Policy in scope catalog not fulfilled") |
| `05-BOM-as-planned` | 8 | Bob offers SingleLevelBomAsPlanned 3.0.0 and a screw part type with SingleLevelUsageAsPlanned 2.0.0, adds the BOM descriptor to the twin; Alice reads the BOM, follows the child item to the screw's twin and its usage back to the housing |
| `06-Serialized-parts` | 13 | Bob offers SerialPart 3.0.0, SingleLevelBomAsBuilt and SingleLevelUsageAsBuilt 3.0.0 of a housing and a screw, registers both PartInstance twins; Alice finds the housing by part number + serial number + `PartInstance`, reads both SerialParts and follows the BOM as built down and the usage as built back up |
| `07-Cleanup` | 18 | 4 twins, 8 contract definitions and 4 policies deleted; assets in use by agreements cannot be deleted (409) |
| `08-Negotiation-step-by-step` | 28 | its own offer; the Management API v4 without the EDR shortcut: `POST /contractnegotiations`, state until FINALIZED, the negotiation, its agreement, the query; the agreement by id and its negotiation; Bob's copy of the agreement (its own id on EDC 1.0); `POST /transferprocesses`, state until STARTED, the transfer, its EDR and the data; terminate (TERMINATED) and query; Bob retires the agreement, Alice's next transfer is TERMINATED, Bob reinstates it; offer withdrawn, asset kept (409). Not suspend and resume: siglet cannot end a suspended transfer (see the README's findings) |
| `09-Registry-API` | 16 | its own twin; `GET /description`; `PUT` the twin; submodel descriptors listed, read, replaced, deleted; asset links read, added (POST adds), found with `POST /lookup/shellsByAssetLink` (as Charlie: nothing), deleted; `POST /submodel-descriptor/authorized` (registered URL 200, unknown 403); twin deleted (GET 404) |
| `10-Unique-ID-Push` | 27 | its own inboxes, both directions. Connect-to-parent with the roles turned round: Alice offers her inbox (`cx-taxo:UniqueIdPushConnectToParentNotification`, version 2.1, for Bob only, purpose `cx.core.industrycore:1`), Bob finds it in her catalog by type, signs and POSTs the notification through Alice's data plane (200); her backend got it with `Edc-Bpn` = Bob under her agreement; refused: the same messageId again (409), Charlie's BPN as sender (403), another receiver (422), no `listOfItems` (400), no token (401); Charlie does not see the inbox; another purpose is TERMINATED. Connect-to-child: Bob offers his inbox, Alice pushes a SingleLevelUsageAsBuilt-shaped entry (200), Bob's backend got it from Alice; a ConnectToParent context there is 400. Offers and policies deleted, assets kept (409) |

In 05 and 06 each aspect is one request for Bob (the submodel; a script creates its asset and offer) and one for Alice
(a pre-request script negotiates the offer the twin names, as 02-Consume does step by step).

The receiver's backend in 10 is [`industry-core/uniqueid-inbox`](../industry-core/uniqueid-inbox/uniqueid_inbox.py)
(service `uniqueid-inbox`, `127.0.0.1:19083`): one inbox per BPN, answers as the KIT's OpenAPI specifies (201, 400, 403,
405, 409, 422) and shows what it received, with the `Edc-Bpn` and the agreement id the data plane added. The sender is
checked against `Edc-Bpn`, which the receiver's data plane sets from the contract, not against the header alone. On EDC
1.0 the consumer connector can provide and the provider connector can consume: the notification goes through
`siglet-consumer` and `tx-data-proxy /consumer` like any pull, and the data plane passes the backend's 4xx through.

The onboarding collection covers the identity components the connectors rely on:

| Folder | Requests | What it shows |
|---|---|---|
| `00-Preflight` | 3 | IdentityHub has the participant contexts, the issuer the holders, BDRS the three BPNs |
| `01-Identity` | 8 | Bob's DID document (EC P-256 key, no private part, CredentialService and DataService); his wallet: three VCDM 2.0 JOSE credentials from the stack's issuer; the issuer's DID document and records (status list entries); STS token with an access token for a MembershipCredential query; DCP presentation query (an enveloped presentation with exactly that credential); BDRS directory with Bob's presentation |
| `02-Onboard` | 10 | Dave, new every run: participant context, DID published and resolvable, STS works, holder at the issuer, MembershipCredential requested; the issuer approves without attested claims, so no credential; BPN in BDRS and resolvable |
| `03-Refusals` | 8 | Identity API without or with a wrong key, STS with a wrong secret, presentation query without a token or with Dave's token at Bob's credential service, credential request of a participant the issuer does not know (request `ERROR`), BDRS directory without or with a made-up presentation, an unpublished DID: all refused |
| `04-Cleanup` | 4 | Dave and Eve removed from BDRS, the issuer and IdentityHub |

The identity APIs it calls are published on `127.0.0.1` by `docker-compose.yml`: IdentityHub 17081 (Identity API),
17082 (credentials API, DCP), 17083 (DIDs), 17084 (STS); IssuerService 10013 (admin), 10012 (DCP issuance), 10016 (its
DID); BDRS 18581 (management), 18582 (directory). `did:web` documents are found by host, so the requests send
`Host: identityhub:7083` or `Host: issuerservice:10016`. Bob's STS secret is new on every `stack.sh up`:
`tools/sync-secrets.sh` copies it from `.secrets/provider` into the collection's `.env` (ignored by git).

What the onboarding collection found:
- **IssuerService approves a request it cannot fulfil.** Dave is a registered holder but has no row in the attestation
  table. The issuance process becomes `APPROVED` with empty claims, then fails on the credential definition's required
  mappings ("Failed to apply mapping definition") and is retried up to 80 times; Dave's request stays `REQUESTED` and
  he is never told. A request without attested claims should be rejected.
- **BDRS accepts any string as a BPN.** The management API stores a malformed BPN (204) without checking its format.
- **Holders with a DID as id cannot be deleted** through the issuer's admin API: the encoded `%3A` in the path is
  refused (400/404). The collection gives Dave a plain holder id.


### In the Bruno app

Bruno Desktop 3.4 on the stack, 2 Dec 2026, environment `edc10-local`.

The click path through the collection "Tractus-X EDC 1.0 Industry Core", put together from screenshots of the app.
The same animation is slide 11 of the
[Community Days deck](https://ma3u.github.io/MinimumViableHealthDataspacev2/presentations/tractus-x-community-days/#/10);
the [demo runbook](../DEMO-RUNBOOK.md#bruno-click-path) uses it in the demo.

![Bruno click path: collection, environment, one request, its tests, the Runner with 77 passed](screenshots/bruno-click-path.gif)

| Step | Click | What you see |
|---|---|---|
| 1 | Sidebar: **Tractus-X EDC 1.0 Industry Core** | the collection's *Overview*: 148 requests, the documentation with roles, journey and what is tested |
| 2 | Top right: the environment selector → **edc10-local** | the local stack: Bob, Alice and Charlie on EDC 1.0.0 (recorded on RC8) |
| 3 | Sidebar: **00-Preflight → 02-All three connectors have a pull data plane**, then **Send** | `200 OK`: the data planes of the provider |
| 4 | Response tab **Tests** | "Tests (4), Passed: 4, Failed: 0" |
| 5 | Tab **Runner** → **Run 148 Requests** | the requests run in order, each with its status and checks |
| 6 | Wait about 110 s | "All 148 · Passed 148 · Failed 0"; the last lines are `10-Unique-ID-Push`, ending with `409 Conflict` (the inbox assets are kept) |

The Runner at the end, recorded on 2 Dec with 77 of 77 requests and 186 of 186 tests, before
`08-Negotiation-step-by-step` and `09-Registry-API` were added. Since 3 Dec the collection has 121 requests and 271
tests, since 4 Dec (with `10-Unique-ID-Push`) 148 requests and 330 tests, all passing.

![Runner: 77 of 77 requests pass](screenshots/bruno-runner-77-passed.jpg)

The collection's documentation (collection settings, *Docs*): roles, journey and how to run it.

![Collection documentation](screenshots/bruno-collection-docs.png)

`02-Consume/06-Read the digital twin`: Alice reads Bob's twin through his data plane with the registry token of her
contract. The `manufacturerPartId` is released to her BPN (`externalSubjectId`); a `customerPartId` Bob keeps for
another customer is not in her view (`03-Refusals/05`).

![Consume: the twin as Alice sees it](screenshots/bruno-consume-read-twin.png)

`03-Refusals/02-A forged token is refused`: a token Bob's data plane did not sign gets 401 from siglet. The request's
*Docs* tab says what the refusal shows.

![Refusal: a forged token](screenshots/bruno-refusal-forged-token.png)

The environments use `127.0.0.1`, not `localhost`: the stack binds its ports to `127.0.0.1` only, and the Bruno app
resolves `localhost` to `::1` first.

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
