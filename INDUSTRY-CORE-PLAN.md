# Plan: the Industry Core on Tractus-X EDC 1.0

Goal: run the Industry Core tests against two Tractus-X EDC control planes on Eclipse EDC 1.0.0-RC8 (this stack),
and run the same tests against the 0.12.3 umbrella. A test that passes on 0.12.3 and fails on 1.0 is then a migration
finding, not a test or setup problem.

## What "the whole Industry Core" means here

| Building block | Standard | 0.12.3 umbrella | EDC 1.0 stack today |
|---|---|---|---|
| Data exchange over the connector (catalog, negotiation, pull, EDR) | CX-0018 | yes | yes (TCK 4/4, Bruno 18/18) |
| Digital Twin Registry as a connector asset (`cx-taxo:DigitalTwinRegistry`) | CX-0002, CX-0126/0127 | DTR 0.12.0, `local` profile | **missing** |
| Submodel server behind a connector asset | CX-0126/0127 | simple-data-backend | yes (`submodelserver`) |
| Partner visibility in the DTR (`Edc-Bpn` header set by the data plane) | CX-0002 | Tractus-X data plane | **missing**: `tx-data-proxy` does not set it |
| BPN → DID resolution | CX-0018 | BDRS | **broken**: BDRS 0.7.0 rejects VCDM 2.0 presentations |
| Push transfer (`HttpData-PUSH`) | CX-0018 | Tractus-X data plane | **missing**: siglet moves no data |
| Notifications through the data plane | IC notifications | yes | untested |
| Industry Core Hub (provider and consumer journey) | IC KIT | not deployed | not deployed |

## Tests to run

1. **TestLab `connector-dtr-smoke`** (`repos/tractusx-testlab/tests/e2e/connector-dtr-smoke`, 18 tests). It covers the
   connector, the DTR (direct and as a counterparty over the data plane), the Industry Core journey (upload a submodel,
   register the twin, pull it back), notifications, push, BPN discovery, and API-file checks.
2. **Industry Core Part Type TCK, CX-0126 v2.1.1** (`repos/tractusx-testlab/docs/examples/industry-core-part-type-v2.1.1`).
   It needs Industry Core data on the provider: part type twins with PartTypeInformation and, optionally,
   SingleLevelBomAsPlanned and SingleLevelUsageAsPlanned. Its license is "all rights reserved", so it runs locally only.
3. **The 4 Tractus-X EDC E2E tests** (`./tck.sh`) and the Bruno collection, as regression checks after every change.
4. **Industry Core Hub** (`repos/industry-core-hub`), the reference app. The provider side creates catalog parts, twins
   and shares; the consumer side discovers and reads them.
5. Not in scope: the IRS and the central discovery services (Discovery Finder, BPN Discovery). No local deployment
   has them today.

There is no Part Instance TCK (CX-0127) locally. The smoke test's Industry Core journey covers the part instance
flow in part.

## Phases

### Phase 0: baseline on the 0.12.3 umbrella
- Run `connector-dtr-smoke` and the CX-0126 TCK with `practice/umbrella-run-config.yaml` (the DTR is already there).
- Record pass/fail per test. That table is the target for 1.0.
- Finish the open housekeeping: put `edc-1.0-stack/` and `bruno/tractusx-edc10-data-exchange/` under git.
  Leave out jars, build output and generated configs.

### Phase 1: Industry Core building blocks in the 1.0 stack
- **DTR:** add `tractusx/sldt-digital-twin-registry:0.12.0` to `docker-compose.yml`, configured like the umbrella:
  - `local` profile, so no Keycloak.
  - Postgres database `dtr`.
  - `REGISTRY_USE_GRANULAR_ACCESS_CONTROL=false`.
  - Wildcard prefix `PUBLIC_READABLE`.
- **`Edc-Bpn` header:** `tx-data-proxy` sets it on every forwarded request, with the consumer's BPN.
  - The BPN comes from the identity in the siglet token check, mapped DID → BPN by a table in the stack.
  - The stack's DIDs and BPNs are fixed, so it does not need BDRS.
- **TestLab run config:** extend `practice/edc10-run-config.yaml` with `infrastructure.{sut,engine}.dtr.base_url`,
  `dtr_internal_url`, the BPNs and the mock address, as the umbrella config does.
- **Push:** register `HttpData-PUSH` in siglet, and give `tx-data-proxy` the push leg: on a start message it reads
  the source and posts it to the destination. If siglet cannot hand the flow to the proxy, push stays a known gap
  until the data plane port (M4d).

### Phase 2: smoke TCK on 1.0
- Run all 18 tests and fix what is ours:
  - SDK dialect `neptune`: DTR discovery by `dct:type`, the EDR flow for the DTR asset, the offer `@id` and
    `knownConnectors` findings.
  - TestLab binding.
  - Stack config.
- Expected to fail until Phase 4: `bpn_discovery.yaml` (BDRS). `push_transfer.yaml` is expected to fail if Phase 1
  left push open.

### Phase 3: Industry Core data and the CX-0126 TCK
- Seed part type twins on the provider: submodels in the submodel server, a submodel asset per aspect with its
  semantic ID, and shell and submodel descriptors in the DTR. Seed with a TestLab setup TCK built from the
  `industry_core_journey.yaml` steps, so the seeding itself goes through the 1.0 connector.
- Run the CX-0126 TCK. Its inputs are the shell ID, the BPNs, the usage policy
  (`FrameworkAgreement=DataExchangeGovernance:1.0`, `UsagePurpose=cx.core.industrycore:1`) and the expected
  semantic IDs.
- Compare with the Phase 0 result.

### Phase 4: BPN resolution (BDRS)
- Check whether a BDRS build on EDC 1.0 exists (tractusx-bdrs-server). If it does, use it in the stack.
- If not, two options:
  - **Port BDRS:** move its presentation verification to EDC 1.0 in a fork. This is the real fix and an upstream
    contribution.
  - **Local stop-gap:** the connectors resolve BPNs from a static table, enough to run the BPN-addressed tests.
- Then rerun `bpn_discovery.yaml` and the BPN-based catalog requests.

### Phase 5: Industry Core Hub on 1.0
- Build the ICHub backend with the local SDK branch (it pins `tractusx_sdk==0.8.2`, which has no `neptune`).
- Set `connector.dataspace.version: neptune` and the 1.0 management paths (`/management`, `/v4`).
- Run the backend and frontend in the stack, pointed at the provider, consumer and DTR.
- Walk the provider journey: create a catalog part → twin → share with the consumer BPN.
- Walk the consumer journey: discover the DTR, look up the twin, read the submodel.
- The consumer journey normally starts at the Discovery Finder. Without it, use the direct connector address if
  ICHub allows it; otherwise stub it with TestLab's discovery mock.

### Phase 6: results
- A matrix of every test (rows) × umbrella 0.12.3 and EDC 1.0 (columns), and for each 1.0 failure: the cause and
  where the fix belongs (fork, SDK, TestLab, siglet, BDRS, ICHub).
- Fixes go to the fork or to local branches. Nothing is pushed or opened upstream without an explicit go.

## Risks

- **BDRS:** if there is no EDC 1.0 BDRS, Phase 4 becomes a port of its own.
- **Push:** siglet 0.1.7 only issues tokens. Real push needs the Tractus-X data plane on the dataplane SDK (M4d).
- **ICHub:** it may depend on SDK behaviour that `neptune` does not cover yet, and on the central discovery services.
- **Stack resets:** IdentityHub keeps keys in memory, so every compose change means `./stack.sh down && ./stack.sh up`.
  DTR and seed data must be recreated by script, not by hand.

## Status (1 Dec 2026)

| Test | Umbrella 0.12.3 | EDC 1.0 stack |
|---|---|---|
| TestLab connector-dtr-smoke (17 tests, offer guard skipped by design) | 17/17 | 17/17 |
| 4 Tractus-X EDC E2E TCK tests | | 4/4 |
| Bruno `tractusx-edc10-data-exchange` | | 18/18 requests |
| Bruno `tractusx-edc10-industry-core` (positive and negative) | | 38/38 requests, 73/73 tests |
| CX-0126 Part Type TCK v2.1.1 (4 tests, 35 checks), data seeded by `industry-core/seed_part_type.py` | 4/4 | 4/4 |

Open on 1.0:
- BDRS (Phase 4) fixed on BDRS's EDC 0.18.2 line, local branch `feat/vcdm2-presentations` of
  `repos/bpn-did-resolution-service`: VCDM 2.0 presentations are verified as `VC2_0_JOSE`, and bitstring status
  lists secured as `application/vc+jwt` are read (claim set instead of the `vc` claim, as in EDC 1.0). A full port of
  BDRS to EDC 1.0 (Jackson 3, the new artifact layout, trusted issuers in dataspace profiles) is still open. The
  VCDM 1.1 path is covered by unit tests, not yet run against the 0.12.3 umbrella.
- CX-0126: the published TCK held only TC-16 (search by `digitalTwinType`). TestLab commit `b2d74f2` adds three
  cases: the part type twin (mandatory specificAssetIds, urn:uuid globalAssetId, PartTypeInformation descriptor over
  DSP), PartTypeInformation (negotiated as the twin says, checked against the aspect model, the twin's ids and the
  BoM/usage split) and TC-17 (a partner sees only ids public or released to it). Not covered: TC-17 from an
  unreleased partner's side (needs a second engine connector), SingleLevelBomAsPlanned / SingleLevelUsageAsPlanned
  and Unique ID Push.
- Registry config: `PUBLIC_READABLE` covers only the id types in `REGISTRY_EXTERNAL_SUBJECT_ID_WILDCARD_ALLOWED_TYPES`
  (manufacturerPartId, digitalTwinType in umbrella and stack), so a public `manufacturerId` is hidden from partners.
  The seed releases it to the consumer.

Push fixed: EDC 1.0 drops a v4 transfer request's `dataDestination`, so the SDK dialect `neptune` also sends it as
`dataplaneMetadata` property `dataDestination`, which reaches the consumer data plane on prepare.

Fixes from Phases 0 and 1 (local commits, not pushed): SDK `neptune` retire/unretire (`a4e5d23`), TestLab v4
retirement and a version-neutral `dataplane_callback.yaml` (`b7d4387`), stack: DTR, `Edc-Bpn`, push data plane.
