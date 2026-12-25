# Tractus-X EDC 1.0 local stack

[![EDC 1.0 stack tests](https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml/badge.svg)](https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml)

Two Tractus-X EDC control planes ported to Eclipse EDC **1.0.0** (fork `ma3u/tractusx-edc`, branch `edc-1.0.0`)
exchanging data over DSP 2025-1 with DCP, next to the 0.12.3 umbrella on OrbStack. Local test credentials only.

The Industry Core on this stack (onboarding and ICHub data exchange as sequence diagrams, TCK and regression results, Bruno
collections, security): [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md).
Ask the local ICHub from Claude Code through its MCP add-on: [docs/ichub-mcp-claude-code.md](docs/ichub-mcp-claude-code.md).
The Community Days E2E exercise (*One green check for every product*) on this stack, and the CI that runs it all:
[docs/e2e-exercise-and-ci.md](docs/e2e-exercise-and-ci.md).
Azure Blob Storage and ADLS Gen2 as a Data Plane Signaling data plane on EDC 1.0 (Azurite locally):
[docs/azure-dataplane-on-edc10.md](docs/azure-dataplane-on-edc10.md).
Team 07's exercise (the Industry Core Hub E2E test) on EDC 1.0, every step with screenshots and live links:
[docs/team-07-industry-core-hub-on-edc10.md](docs/team-07-industry-core-hub-on-edc10.md).
The talk for the Tractus-X Community Days, *EDC 0.x to 1.0: what changes, and what to plan for*, with narration (key N)
and captions (key C): [ma3u.github.io/tractusx-edc10-stack](https://ma3u.github.io/tractusx-edc10-stack/), source in
[presentation/](presentation/), narration from [tools/narrate-deck.py](tools/narrate-deck.py).

```bash
cp ../forks/tractusx-edc/edc-controlplane/edc-controlplane-postgresql-hashicorp-vault/build/libs/edc-controlplane-postgresql-hashicorp-vault.jar jars/
./stack.sh up      # infrastructure, onboarding, connectors (about 1 minute)
./e2e.sh           # offer -> catalog -> negotiation -> transfer -> EDR -> data -> refusals -> POST /v4/edrs (18 checks)
./azure-e2e.sh     # Azure Storage / ADLS Gen2 push and pull between the connectors, Azurite as account (24 checks)
./tck.sh           # the 4 Tractus-X EDC E2E TCK tests via TestLab (SDK dialect "neptune", Management API v4)
./smoke.sh         # TestLab's connector-dtr-smoke suite: connector, DTR, Industry Core journey (17 tests)
./cx0126.sh        # seeds part types and instances (industry-core/seed_part_type.py), runs the CX-0126 Part Type TCK
                   # and industry-core/: cx0126-partner (TC-17 as Charlie), cx0126-planned (BOM as planned),
                   # cx0127-built (serialized parts, CX-0127)
./dcp-tck.sh       # DCP TCK 1.3.0 credential service and issuer suites against IdentityHub and IssuerService (95 tests)
./dps-tck.sh       # Data Plane Signaling TCK 1.3.4 against siglet and tx-data-proxy (33 passed, 7 known siglet failures)
./security-scan.sh # trivy over every image and jar of the stack (see SECURITY.md)
./ichub.sh up      # Industry Core Hub on the stack: backend (localhost:19800/docs) and frontend (localhost:19300)
./ichub-journey.sh # ICHub journey on EDC 1.0: share a part type, then discover and read it as a partner (10 checks)
./ichub-mcp.sh     # ICHub's MCP add-on: list its 19 tools, call one (Claude Code: docs/ichub-mcp-claude-code.md)
./plain.sh up      # participant "plain": the upstream EDC 1.0 image + the Tractus-X profile, no Tractus-X EDC code
./plain.sh test    # its 45 Catena-X policy cases and the gate against the Tractus-X connectors (14 checks; run ./e2e.sh once before, it creates the provider's offers)
./stack.sh down    # the stack is ephemeral: IdentityHub and IssuerService keep their keys in memory
```

| Component | Image / build | Role |
|---|---|---|
| provider, consumer, partner | `edc-controlplane-postgresql-hashicorp-vault.jar` of the `edc-1.0.0` branch (`CONNECTOR_JAR=edc-runtime-memory.jar`: in memory) | Tractus-X control planes of Bob, Alice and Charlie, single participant runtime, Management API v4 (`x-api-key: password`) on `localhost:19181` / `29181` / `39181`; one PostgreSQL database each (schema by the fork's Flyway migrations at start), secrets in Vault under `secret/<connector>/` |
| identityhub | `runtimes/identity-hub` (upstream `identityhub-bom` 1.0.0 + SQL, schema from `identityhub-migrations:1.0.0`) | wallets, DIDs (`did:web:identityhub%3A7083:<participant>`) and STS of Bob, Alice and Charlie; on `localhost:17081` (Identity API), `17082` (credentials API, DCP), `17083` (DIDs), `17084` (STS) |
| issuerservice | `runtimes/issuerservice` (upstream `issuerservice-bom` 1.0.0 + SQL, schema from `issuerservice-migrations:1.0.0`) | issues MembershipCredential, BpnCredential and DataExchangeGovernanceCredential over DCP issuance (database attestation); on `localhost:10013` (admin; `ISSUER_ADMIN_PORT` when 10013 is taken), `10012` (DCP issuance), `10016` (its DID) |
| siglet-provider, siglet-consumer, siglet-partner | `images/siglet`: siglet 0.1.8 on distroless with the fixed libssl3 | data planes over Data Plane Signaling: issue (provider) and cache (consumer, partner) the access tokens of pull transfers |
| tx-data-proxy | `tx-data-proxy/proxy.py` on `images/python` | the data endpoint behind siglet: verifies the token with siglet, forwards to the asset's `baseUrl` |
| bdrs | `bdrs-server-memory.jar` of `repos/bpn-did-resolution-service`, branch `feat/vcdm2-presentations` | BPN to DID directory; accepts VCDM 2.0 presentations and status lists; on `localhost:18581` (management), `18582` (directory) |
| backend | `images/echo`: `mendhak/http-https-echo:43`, upgraded | provider backend, echoes every request |
| dtr | `images/dtr`: `sldt-digital-twin-registry:0.12.0`, upgraded, libraries on fixed patch releases | the provider's Digital Twin Registry (`local` profile, no OAuth2), AAS API on `localhost:14243/api/v3` |
| tck-submodel, tck-stub | `repos/tractusx-testlab/.../connector-dtr-smoke/ci` (profile `tck`) | helpers of the TestLab smoke suite |
| submodelserver | TestLab's `submodel_server.py` (stdlib) on `images/python` (`python:3.13-alpine`, upgraded, no pip, non-root) | provider submodel store used by the Bruno collection `bruno/tractusx-edc10-data-exchange` (`localhost:19080`) |
| ichub-backend, ichub-frontend | backend built from `repos/industry-core-hub` (branch `feat/edc-1.0-local-stack`) with the SDK branch `feat/edc-1.0-neptune-0.8.x`; frontend built by `ichub.sh` from the same checkout (its committed state, the fork's Dockerfile) | Industry Core Hub as Bob: shares part types through the provider connector and registry, discovers and reads partners' twins through the consumer connector (profile `ichub`) |
| discovery-mock | `industry-core/discovery-mock/discovery_mock.py` (stdlib) | the central IdP, Discovery Finder and EDC Discovery ICHub's consumer side calls |
| provider-gw | `images/gateway` (nginx) | the provider connector under one hostname (`/management`, `/api/v1/dsp`), as ICHub expects |
| plain (profile `plain`) | upstream `ghcr.io/eclipse-edc/controlplane:1.0.0` (release image of eclipse-edc/Connector) + [tractusx-profile/](tractusx-profile/) | fourth participant (BPNL000000000004) without Tractus-X EDC code: Tractus-X profile as configuration, CEL policy set seeded through Management API v5 (OAuth2, `./plain.sh token`) on `localhost:49181/api/mgmt`, DSP on `49182` |
| plain-migrations, plain-db, plain-jwks, siglet-plain | upstream `controlplane-migrations:1.0.0` (Flyway); `postgres` (database `plain`); `images/python`; siglet | schema of plain, its local OAuth2 issuer (JWKS) for Management API v5, its data plane |
| azure-dataplane-provider, azure-dataplane-consumer | `runtimes/azure-dataplane` (EDC 1.0 boot runtime + Eclipse Dataplane Core SDK 1.4.0 + Azure Storage SDK) | Data Plane Signaling data planes for `AzureStorage-PUSH/-PULL` and `AzureDataLake-PUSH/-PULL`: copy blobs, hand out SAS tokens; the provider's datasets on `localhost:19184/admin/datasets` (`x-api-key: password`) |
| azurite | `mcr.microsoft.com/azure-storage/azurite:3.35.0` | Azure Blob Storage emulator, the storage account of both sides (`localhost:10000`, account `devstoreaccount1`) |
| postgres, vault | `images/postgres` (`postgres:17.12-alpine`, upgraded, without `gosu`), `images/vault` (`hashicorp/vault:2.2`, upgraded) | IdentityHub/IssuerService stores and attestation table; transit key of siglet |

## Repositories

The stack expects its sibling checkouts next to it (`../forks`, `../repos`, `../bruno`). The work is on these branches:

| Repository | Branch | What |
|---|---|---|
| [ma3u/tractusx-edc10-stack](https://github.com/ma3u/tractusx-edc10-stack) | `main` | this stack |
| [ma3u/tractusx-edc](https://github.com/ma3u/tractusx-edc/tree/edc-1.0) | `edc-1.0` (RC9), `edc-1.0.0` | Tractus-X EDC on Eclipse EDC 1.0.0-RC9, and on the final 1.0.0 |
| [ma3u/bpn-did-resolution-service](https://github.com/ma3u/bpn-did-resolution-service/tree/feat/vcdm2-presentations) | `feat/vcdm2-presentations` | BDRS with VCDM 2.0 presentations and status lists |
| [ma3u/tractusx-sdk](https://github.com/ma3u/tractusx-sdk/tree/feat/edc-1.0-management-api-v4) | `feat/edc-1.0-management-api-v4`, `feat/edc-1.0-neptune-0.8.x` | SDK dialect `neptune` (Management API v4), on `main` and on ICHub's 0.8 line |
| [ma3u/tractusx-testlab](https://github.com/ma3u/tractusx-testlab/tree/feat/edc-1.0-management-api-v4) | `feat/edc-1.0-management-api-v4` | TestLab on Management API v4, CX-0126 cases |
| [ma3u/industry-core-hub](https://github.com/ma3u/industry-core-hub/tree/feat/edc-1.0-local-stack) | `feat/edc-1.0-local-stack` | Industry Core Hub on the stack |
| [ma3u/tractusx-edc10-industry-core](https://github.com/ma3u/tractusx-edc10-industry-core) | `main` | Bruno collection: Industry Core end to end |
| [ma3u/tractusx-edc10-data-exchange](https://github.com/ma3u/tractusx-edc10-data-exchange) | `main` | Bruno collection: data exchange |
| [ma3u/tractusx-edc10-onboarding](https://github.com/ma3u/tractusx-edc10-onboarding) | `main` | Bruno collection: onboarding and identity (IdentityHub, IssuerService, BDRS) |

## What `stack.sh up` does

1. **Issuer:** participant context and DID, database attestation over `custom_attestation_claims`, and credential definitions for the three Catena-X credentials.
2. **Provider and consumer in the IdentityHub:** participant context, EC key, STS account, and a published DID document with CredentialService and DataService endpoints.
3. **Holders at the issuer:** a holder entry plus attestation claims (BPN, Catena-X membership, DataExchangeGovernance 1.0) for each participant.
4. **Credential requests:** the IdentityHub sends a DCP credential request, and the IssuerService delivers VCDM 2.0 JOSE credentials.
5. **BDRS:** registers the BPN → DID entries.
6. **Connector config:** writes `config/<participant>.properties` with the STS client secret and the trusted issuer, then starts both connectors.
7. **Data planes:** registers each siglet, `tx-data-proxy` and the Azure data plane with its control plane (`PUT /v4/dataplanes`).

## Findings on EDC 1.0 (status of this stack)

**From 1.0.0-RC9 to the final 1.0.0** ([issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2)):

- **Database schema:** `edc.sql.schema.autocreate` is gone. Each component has a Flyway image
  (`identityhub-migrations`, `issuerservice-migrations`, `controlplane-migrations`); the runtimes wait for it
  (`service_completed_successfully`). The IssuerService database already holds the attestation table before the first
  migration, so Flyway baselines at version 0 (`FLYWAY_BASELINE_ON_MIGRATE`).
- **Key and service ids:** IdentityHub 1.0.0 wants key ids and DID service endpoint ids as DID URLs
  (`did:web:…#key-1`, `did:web:…#dsp`); the super-user seed and `stack.sh` use them now.
- **Database attestations:** the operator allows tables (`edc.issuer.attestations.database.<alias>.datasource/.table`),
  rows belong to a participant context (column `participant_context_id`), and an attestation lists the `columns` that
  become claims.
- **DCP profiles:** a credential definition names one DCP profile (`vc20-bssl/jwt`); with exactly one profile
  configured (`edc.issuer.dcp.profile`) the definitions need none.
- **HashiCorp vault:** an extension behind the feature flag `edc.feature.vault=hashicorp`.
- **VC 2.0 presentations:** IdentityHub 1.0.0 wraps the VP JWT of VC 2.0 credentials once more in an
  `EnvelopedVerifiablePresentation` JWT, unless `edc.iam.presentation.vcdm20.plain.enabled=true`. The stack keeps the
  default, which its connectors accept (`e2e.sh`); DCP TCK 1.3.0 reads only the plain VP JWT, so the TCK runtime sets
  the flag. TCK 1.3.0 also delivers
  VC 2.0 JOSE credentials by default (1.2.2: VC 1.1 JWT), and IdentityHub stores a credential only in a format that
  was requested: the TCK hooks request both. DCP TCK 1.3.0 and 1.2.2: 95/95.
- **Policies:** set operators (`isAnyOf`, `isAllOf`, `isNoneOf`, `isPartOf`) bind the right operand as a list
  ([#6355](https://github.com/eclipse-edc/Connector/pull/6355)); a comma separated string, the form Tractus-X policies
  use, arrives as a list of one string. The CEL expressions of the Tractus-X profile split every element now: plain on
  the upstream image `ghcr.io/eclipse-edc/controlplane:1.0.0` passes the 45 policy cases and the gate (11/11).
- **SQL persistence:** EDC 1.0 loads the SQL stores and HashiCorp Vault only when their feature is selected
  (`edc.feature.persistence=postgres`, `edc.feature.vault=hashicorp`); without them the fork's
  `edc-controlplane-postgresql-hashicorp-vault` stopped at start (no `QueryExecutor` for the Tractus-X SQL stores).
  The launcher now selects both itself (env and system properties still override). The runtime no longer creates
  tables ([#6339](https://github.com/eclipse-edc/Connector/pull/6339)); the fork's migration `V1_12_0` adds the tables
  of the newer upstream stores (CEL expressions, partners, participant contexts, dataspace profiles, tasks, …), so the
  connector schema has every upstream 1.0.0 table except the two the runtime does not use. The 1.0 SQL BOM had also
  brought back the federated catalog cache, which the launcher excludes again. With PostgreSQL the connectors pass
  e2e (18/18) and the plain gate (11/11), and keep entities, data planes and EDRs across a restart.
- **TestLab and ICHub on EDC 1.0.0 with PostgreSQL:** `tck.sh` 4/4, `cx0126.sh` all suites, the ICHub journey 10/10 and
  its MCP add-on pass. `smoke.sh` passes 16 of 17 and since 21 Dec skips the 17th as a known finding (`KNOWN= ./smoke.sh`
  runs it): its `dataplane-callback` test lets one connector negotiate with
  itself, and EDC 1.0.0 stores one agreement per participant context
  (`UNIQUE (agr_agreement_id, agr_participant_context_id)`), so the consumer side of that negotiation fails to store the agreement. The
  in-memory store allows it, which is why it passed on RC9. Details:
  [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md#edc-100-20-december-2026).
- **Data planes:** the connector ships no data plane framework any more (`data-plane-*` ends at 0.18.2); data planes
  are separate Data Plane Signaling services, built with the Eclipse Dataplane Core SDKs (siglet: Rust SDK; the Azure
  data plane: Java SDK). See [docs/azure-dataplane-on-edc10.md](docs/azure-dataplane-on-edc10.md).

**Earlier (RC8/RC9):**


- **Management API v3 → v4:** a Tractus-X connector runs as an EDC 1.0 single participant runtime with Management API v4 and API key auth. v5 needs OAuth2 principals.
- **IdentityHub/IssuerService launchers:**
  - The upstream 1.0 bundles have no super-user seeding any more; `runtimes/superuser-seed` adds it back.
  - The HashiCorp vault is configured per participant context in 1.0, so this stack uses in-memory vaults.
- **Credential format:**
  - The IssuerService 1.0 signs credentials as **VCDM 2.0 JOSE**, and holders must request `VC2_0_JOSE`.
  - BDRS 0.7.0 (EDC 0.18.2) rejects VCDM 2.0 presentations ("No verifier could handle the input data"), and its
    revocation check cannot read VCDM 2.0 status list credentials (`application/vc+jwt`). The stack runs BDRS from
    the local branch `feat/vcdm2-presentations` (still EDC 0.18.2), which fixes both; `./stack.sh bdrs` registers
    the BPNs again after BDRS was recreated.
- **Scope alias:**
  - Tractus-X connectors ask for `org.eclipse.tractusx.vc.type:<Type>:read`.
  - IdentityHub 1.0 only knows `org.eclipse.dspace.dcp.vc.type`.
  - `config/identityhub.properties` maps the alias with `edc.identityhub.scope.*`.
- **Data plane:**
  - siglet issues and verifies tokens but serves no data; `tx-data-proxy` stands in for the Tractus-X data plane.
  - siglet 0.1.7 signs access tokens with the transit key `signing-siglet` regardless of `vault.signing_key_name`.
- **EDR token:**
  - On the consumer, the access token stays in the data plane (siglet's token cache, `GET /tokens/<participant>/<transfer id>`).
  - Since fork commit `1b570967` the EDR API reads it from there when `tx.edc.edr.dataplane.token.url` is set; `stack.sh` sets it.
  - `/v4/edrs/{id}/dataaddress` returns the endpoint and the token again, and siglet renews the token.
- **EDR negotiation:** `POST /v4/edrs` resolves the requested profile among the runtime's profiles (fork commit `02f37a77`).
- **Presentation cache:**
  - EDC 1.0 validates cached presentations again, including the JWT `exp`.
  - Before fork commit `f2e4137e`, every DSP request failed with 401 once the cached presentation had expired (a few minutes after the first exchange).
- **`Edc-Bpn` header:**
  - The Digital Twin Registry decides on `Edc-Bpn` which twins a partner may see.
  - Tractus-X 0.12 put the consumer BPN into the data flow (`TxDataFlowPropertiesProvider`). The EDC 1.0 signaling
    flow controller has no such hook: it passes only the asset's `dataplaneMetadata`.
  - `tx-data-proxy` maps the token's `counterPartyId` (DID) to the BPN (`BPN_BY_DID`) and sets `Edc-Bpn` and
    `Edc-Contract-Agreement-Id`. It never forwards a client's `Edc-Bpn`; for a DID it cannot map it sends none, and
    the registry then shows only `PUBLIC_READABLE` ids (fails closed).
- **List right operands:** EDC 1.0 transforms a JSON-LD array of several values into a `List<String>` (one value into
  a plain `String`). The cx-policy functions read only the 0.x `{"@value": …}` shapes, so `BusinessPartnerNumber
  isAnyOf [two BPNs]` was rejected with 400 and would not have evaluated; fork commit `46d988a5` reads every shape
  (`RightOperandValues`).
- **Push transfers:**
  - `tx-data-proxy` is registered as `HttpData-PUSH` data plane on both sides (`/signaling/<side>`).
  - EDC 1.0 keeps no `dataDestination` of a v4 transfer request: the consumer's data plane chooses the destination on
    `prepare`, and the request's `dataplaneMetadata` is what reaches it there. The SDK dialect `neptune` therefore also
    sends the destination as `dataplaneMetadata` property `dataDestination` (SDK commit on the local branch), and the
    consumer side of `tx-data-proxy` returns it on prepare. The provider side reads the source and posts it there.
- **Agreement retirement:** `POST /v4/contractagreements/{id}/retire` (204, 409 when retired already) replaces
  `/v3/contractagreements/retirements`. Its body needs `reason` in the EDC vocabulary
  (`"@context": {"@vocab": "https://w3id.org/edc/v0.0.1/ns/"}`): the management context does not define it, and the
  request fails with 400. A retired agreement refuses the next transfer (TERMINATED); `/unretire` makes it valid again.
- **Agreement ids:** provider and consumer store the same agreement under **different ids** (for example Bob
  `b660f9a3…`, Alice `c6445aa9…` for one negotiation). Bob finds his copy by asset id, not by Alice's agreement id;
  retire and unretire need the provider's id. Bruno IC `08-Negotiation-step-by-step/14`.
- **Suspend and resume:** `POST /v4/transferprocesses/{id}/suspend` works (SUSPENDED on both sides), but a suspended
  transfer cannot be ended: siglet answers **resume** with 500 "SDK error" (provider TERMINATING, consumer RESUMED)
  and the **terminate** of a suspended transfer the same way (consumer TERMINATING, provider SUSPENDED). Terminating a
  running transfer works.
- **Data plane answers:** like the Tractus-X data plane, `tx-data-proxy` answers 200 for any 2xx of the backend.
- **Base image:** the Java services run on the glibc Temurin image, because the BouncyCastle LTS native library does not load on Alpine (musl).
- **Security:** see [SECURITY.md](SECURITY.md). Every port is bound to `127.0.0.1`; three images were replaced or
  hardened, which brought the critical findings from 21 to 2 (both not exploitable in the registry).
- **Industry Core Hub:** runs on the stack with the SDK dialect `neptune` carried onto ICHub's SDK line (0.8.5). What it
  took is in [INDUSTRY-CORE-PLAN.md](INDUSTRY-CORE-PLAN.md), Phase 5.
- **Tractus-X profile instead of an own control plane:** the EDC core team recommends upstream images plus a profile (a
  set of configuration, [#1](https://github.com/ma3u/tractusx-edc10-stack/issues/1)). What still needs code goes into a
  [thin Tractus-X image](tractusx-image/README.md), the upstream image plus a few extensions. The
  participant `plain` runs that: the upstream control plane image with the Tractus-X profile
  ([tractusx-profile/](tractusx-profile/README.md)), that is the Catena-X dataspace settings as configuration and the
  28 Catena-X left operands as CEL expressions. It passes 45 of 45 policy cases and its gate against the Tractus-X EDC 1.0 connectors
  (14 of 14: policy rules, catalog by BPN and partner group, negotiation, pull transfer, plain as consumer, persistence). Interop findings and what is not done are in its README.
- **Contributing upstream:** what goes to which Eclipse repository, and in which order, is in
  [CONTRIBUTION-PLAN.md](CONTRIBUTION-PLAN.md).
- **Demo:** preparation, a 15-minute flow and troubleshooting for the Tractus-X Community Days are in
  [DEMO-RUNBOOK.md](DEMO-RUNBOOK.md).
