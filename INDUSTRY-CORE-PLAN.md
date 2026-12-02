# Plan: the Industry Core on Tractus-X EDC 1.0

Goal: run the Industry Core tests against two Tractus-X EDC control planes on Eclipse EDC 1.0.0-RC8 (this stack),
and run the same tests against the 0.12.3 umbrella. A test that passes on 0.12.3 and fails on 1.0 is then a migration
finding, not a test or setup problem.

Status of 1 Dec 2026. All fixes are local commits under the ma3u identity; nothing is pushed.

## Progress

- [x] **Phase 0: baseline on the 0.12.3 umbrella**
  - [x] TestLab smoke suite against the umbrella: 17/17
  - [x] CX-0126 TCK against the umbrella (moved to Phase 3, because it needs seeded data): 4/4
  - [x] `edc-1.0-stack/` and both Bruno collections under git (local repos)
- [x] **Phase 1: Industry Core building blocks in the 1.0 stack**
  - [x] Digital Twin Registry 0.12.0, `local` profile, configured like the umbrella
  - [x] `Edc-Bpn` and `Edc-Contract-Agreement-Id` headers in `tx-data-proxy` (DID → BPN map)
  - [x] TestLab run config with registry, helpers and mock server (`practice/edc10-run-config.yaml`)
  - [x] Push transfers: `tx-data-proxy` as `HttpData-PUSH` data plane on both sides
- [x] **Phase 2: TestLab smoke suite on 1.0** (17/17)
  - [x] SDK `neptune`: agreement retirement over v4 (`a4e5d23`), push destination in `dataplaneMetadata` (`b894276`)
  - [x] TestLab: v4 retirement, version-neutral `dataplane_callback.yaml` (`b7d4387`)
  - [x] Stack: 2xx answered as 200 like the Tractus-X data plane, push destination from the flow metadata
- [x] **Phase 3: Industry Core data and the CX-0126 TCK**
  - [x] `industry-core/seed_part_type.py` seeds a CX-0126 part type on a v3 or v4 provider; `cx0126.sh`
  - [x] CX-0126 TC-16 on both sides
  - [x] Three new CX-0126 cases in TestLab (`b2d74f2`): part type twin, PartTypeInformation, TC-17 visibility
  - [ ] TC-17 from the side of a partner without a release (needs a second consumer connector)
  - [ ] SingleLevelBomAsPlanned / SingleLevelUsageAsPlanned and Unique ID Push cases
- [x] **Phase 4: BPN resolution (BDRS)**
  - [x] BDRS accepts VCDM 2.0 presentations and reads VCDM 2.0 status lists
    (`repos/bpn-did-resolution-service`, branch `feat/vcdm2-presentations`: `c065f05`, `575d80d`)
  - [x] `bpn_discovery.yaml` passes on 1.0
  - [ ] BDRS ported to EDC 1.0 (Jackson 3, new artifact layout, trusted issuers in dataspace profiles)
  - [ ] Patched BDRS run against 0.12.3 connectors (VCDM 1.1 path; covered by unit tests only)
- [x] **Phase 5: Industry Core Hub on 1.0** (`./ichub.sh up`, `./ichub-journey.sh`: 9/9)
  - [x] SDK `neptune` on ICHub's SDK line: branch `feat/edc-1.0-neptune-0.8.x` (v0.8.5 + neptune, `2320949`)
  - [x] SDK `neptune` fixes found by ICHub, on both SDK branches: Catena-X policies in the form v4 validates
    (`9060e35`), a single filter criterion (`be6d2b8`), default proxy parameters of assets (`6802449`)
  - [x] ICHub (`repos/industry-core-hub`, branch `feat/edc-1.0-local-stack`, `52cd1061`): `require_https` switch,
    re-sharing a twin, dependency fixes
  - [x] Stack: discovery-mock (IdP, Discovery Finder, EDC Discovery), provider-gw (one hostname for management and DSP),
    generated ICHub config (`industry-core/ichub/make_config.py`)
  - [x] Provider journey: business partner → catalog part → share: twin with PartTypeInformation,
    SingleLevelBomAsPlanned, SingleLevelUsageAsPlanned; registry and submodel offers on the EDC 1.0 provider
  - [x] Consumer journey: registries by BPN → twin by part number → 3 submodels read over EDC 1.0 contracts
  - [x] Frontend: the Catalog Parts page shows the shared parts (`localhost:19300`)
  - [ ] Serialized parts (PartInstance twins), the other KIT add-ons (PCF, CCM, Ecopass), ICHub's own test suite
- [x] **Phase 6: results** (table below)
- [x] **Bruno E2E for the Industry Core** (`bruno/tractusx-edc10-industry-core`, in the Bruno app's workspace)
  - [x] Positive journey and 8 refusals: 38 requests, 73 tests, in Bruno's safe script mode
  - [x] Steps 02-Consume/04 and /10 work when sent on their own (`5960ad5`)
  - [x] Same fix for the data exchange collection (`bruno/tractusx-edc10-data-exchange`, commit `d2838d0`)
- [x] **Security: vulnerability scan and critical fixes** ([SECURITY.md](SECURITY.md))
  - [x] All images and jars scanned (`./security-scan.sh`): 21 critical → 2, and both remaining ones are not exploitable
  - [x] CVE-2026-126086 checked: its fixes are in EDC 1.0.0-RC8 and in EDC 0.18.2 (BDRS)
  - [x] Host ports bound to `127.0.0.1`
  - [x] HIGH findings with a fix: Jackson 2.23.0 in the fork and `runtimes/`, upgraded base images, ICHub and TestLab
    Python dependencies, pip removed from the helper images (see [SECURITY.md](SECURITY.md))
  - [ ] HIGH findings without a fix in reach: registry on Spring Boot 4, Debian packages without a fixed version (upstream)
- [x] **Dataspace Protocol and DCP TCKs** against the fork (commit `c006ac86`), see
  [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md#dataspace-protocol-and-dcp-tcks)
  - [x] DSP TCK 1.0.3: 65/65
  - [x] DCP TCK 1.2.2, verifier suite (the connector's DCP verification): 22/22
  - [ ] DCP TCK credential service and issuer suites against IdentityHub and IssuerService
- [x] **Documentation** ([docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md)): sequence diagrams of the
  onboarding and of the ICHub data exchange, test results, security
  - [x] Screenshots of the Industry Core collection in the Bruno app ([docs/screenshots](docs/screenshots))

## Results

| Test | Umbrella 0.12.3 | EDC 1.0 stack |
|---|---|---|
| TestLab connector-dtr-smoke (17 tests; offer guard skipped by design) | 17/17 | 17/17 |
| CX-0126 Part Type TCK v2.1.1 (4 tests, 35 checks), data from `industry-core/seed_part_type.py` | 4/4 | 4/4 |
| 4 Tractus-X EDC E2E TCK tests (`./tck.sh`) | – | 4/4 |
| `./e2e.sh` (data exchange, EDR, refusals) | – | 18/18 |
| Dataspace Protocol TCK 1.0.3 (fork harness, embedded runtime) | – | 65/65 |
| DCP TCK 1.2.2, verifier suite (fork harness) | – | 22/22 |
| Bruno `tractusx-edc10-data-exchange` | – | 18/18 requests, 41/41 tests |
| Bruno `tractusx-edc10-industry-core` (positive and negative) | – | 38/38 requests, 73/73 tests |
| Industry Core Hub journey (`./ichub-journey.sh`) | not deployed | 9/9 |

All rows were run again on the hardened stack after a full reset.

## EDC 1.0 components: what runs in this stack

| Component | In the stack | Notes |
|---|---|---|
| Tractus-X EDC control plane on EDC 1.0.0-RC8 | ✅ provider and consumer | Fork `ma3u/tractusx-edc`, branch `edc-1.0`; single participant runtime, Management API v4 |
| IdentityHub 1.0.0-RC8 | ✅ | `runtimes/identity-hub` (upstream BOM + SQL + super-user seed); wallets, DIDs, STS |
| IssuerService 1.0.0-RC8 | ✅ | `runtimes/issuerservice`; DCP issuance with database attestation, VCDM 2.0 |
| Data plane | ✅ siglet 0.1.7 + `tx-data-proxy` | siglet issues tokens over Data Plane Signaling; the proxy serves pull data and moves push data. The Tractus-X data plane on the dataplane SDK (M4d) is not built yet |
| BDRS | ✅ patched (EDC 0.18.2) | Not yet on EDC 1.0 (Phase 4) |
| Digital Twin Registry, submodel server | ✅ | DTR 0.12.0 hardened; TestLab's submodel server |
| Industry Core Hub | ✅ | backend on the `neptune` SDK (0.8.x line), released frontend; central discovery services mocked |
| **Connector Fabric Manager (CFM)** | ❌ not installed | `eclipse-cfm/cfm` (v0.1.0, 24 Nov 2026) provisions *virtual* connectors and their components. This stack runs classic single participant runtimes (decision "target Management API v4"), so CFM is not needed here; it becomes relevant with the virtual connector and Management API v5 |
| Virtual connector / Management API v5 | ❌ | v5 needs OAuth2 principals; TestLab/SDK target v4 |
| **Dataspace Protocol TCK** (`eclipse-dataspacetck/dsp-tck`, v1.0.3) | ✅ 65/65 | Run by the fork's harness (`edc-tests/e2e/dsp-tck-tests`) against an embedded runtime of the fork's control plane with PostgreSQL, not against the stack's containers |
| **Decentralized Claims Protocol TCK** (`eclipse-dataspacetck/dcp-tck`, v1.2.2) | ✅ verifier 22/22; ❌ credential service, issuer | The fork's harness runs the verifier suite against the connector. The credential service and issuer suites against IdentityHub and IssuerService are not run yet |
| Tractus-X TCKs via TestLab | ✅ | smoke suite, Tractus-X EDC E2E, CX-0126 |

## What "the whole Industry Core" means here

| Building block | Standard | 0.12.3 umbrella | EDC 1.0 stack |
|---|---|---|---|
| Data exchange over the connector (catalog, negotiation, pull, EDR) | CX-0018 | ✅ | ✅ |
| Digital Twin Registry as a connector asset (`cx-taxo:DigitalTwinRegistry`) | CX-0002, CX-0126 | ✅ | ✅ |
| Submodel server behind a connector asset | CX-0126 | ✅ | ✅ |
| Partner visibility in the DTR (`Edc-Bpn`) | CX-0002 | ✅ Tractus-X data plane | ✅ `tx-data-proxy` (DID → BPN map) |
| BPN → DID resolution | CX-0018 | ✅ BDRS 0.7.0 | ✅ patched BDRS |
| Push transfer (`HttpData-PUSH`) | CX-0018 | ✅ | ✅ `tx-data-proxy` |
| Notifications through the data plane | IC notifications | ✅ | ✅ |
| Industry Core Hub | IC KIT | not deployed | ✅ backend and frontend, journey 9/9 |
| IRS, Discovery Finder, BPN Discovery | IC KIT | not deployed | not in scope |

## Findings on EDC 1.0 (from this plan)

- **`Edc-Bpn`:** Tractus-X 0.12 passed the consumer BPN to the data plane (`TxDataFlowPropertiesProvider`). The EDC 1.0
  signaling flow controller has no such hook; it passes only the asset's `dataplaneMetadata`.
- **Push:** EDC 1.0 drops a v4 transfer request's `dataDestination`; the consumer data plane chooses the destination
  on prepare. The SDK `neptune` dialect now also sends it as `dataplaneMetadata` property `dataDestination`.
- **Agreement retirement:** `POST /v4/contractagreements/{id}/retire` (204, 409 when retired already) replaces the
  Tractus-X `/v3/contractagreements/retirements` API.
- **Credential format:** IdentityHub/IssuerService 1.0 issue VCDM 2.0 JOSE. BDRS 0.7.0 could neither verify the
  presentations nor read the VCDM 2.0 status lists.
- **Registry config:** `PUBLIC_READABLE` covers only the id types in `REGISTRY_EXTERNAL_SUBJECT_ID_WILDCARD_ALLOWED_TYPES`
  (manufacturerPartId, digitalTwinType in umbrella and stack), so a public `manufacturerId` is hidden from partners.
- **CX-0126 TCK:** the published TCK held only TC-16; TestLab commit `b2d74f2` adds three cases.

### Phase 5: what the Industry Core Hub needed on EDC 1.0

| Finding | Where it belongs | Done here |
|---|---|---|
| ICHub pins SDK 0.8.2; `neptune` existed only on the SDK's 0.9 line, which has breaking API changes for ICHub | SDK | `neptune` carried onto v0.8.5 |
| Tractus-X EDC validates v4 policy definitions against the Catena-X JSON schemas on the JSON as written (since tractusx-edc 0.13.0, #2960): full-IRI left operands (`https://w3id.org/catenax/2025/9/policy/UsagePurpose`) and a single value for `isAnyOf` are rejected with 400, although they mean the same | SDK (`neptune` writes the schema form) | yes |
| `neptune` sent a single filter criterion as the list of its keys, and dropped the default proxy parameters of assets | SDK | yes |
| The connector-discovery API (`/v4/connectordiscovery/dspversionparams`) wants the unversioned DSP base address; a twin's `dspEndpoint` must be that address, not the `/2025-1` one | ICHub config, IC KIT guidance | config |
| ICHub accepts only https for `href` and `dspEndpoint`, and builds the DSP endpoint from the management hostname | ICHub | `require_https` switch, provider-gw |
| ICHub's sample config does not start: the file system adapter takes `root_path` (not `path`), agreements for SingleLevelBomAsPlanned / SingleLevelUsageAsPlanned 3.0.0 are missing, `hostname` must end in `/v1`; the frontend's `ICHUB_BACKEND_URL` too, and it validates `PARTICIPANT_ID` and a 32-character `API_KEY` even without authorisation | ICHub | stack config |
| Re-sharing a twin fails: the registry returns `supplementalSemanticIds: []` and rejects it on write (minItems 1) | ICHub | yes |
| ICHub answers a duplicate business partner with 500 | ICHub | no |
| Reading submodels needs a `governance` (accepted policies per aspect) from the caller | ICHub API | in the journey |
| The consumer side needs the central IdP, Discovery Finder and EDC Discovery | Catena-X core services | discovery-mock |

## Next

1. DCP TCK credential service and issuer suites against IdentityHub and IssuerService 1.0.
2. ICHub: serialized parts (PartInstance twins) and its own test suite on the `neptune` SDK.
3. BDRS on EDC 1.0; the remaining HIGH findings of [SECURITY.md](SECURITY.md) need upstream releases.
4. Push the branches (fork, SDK ×2, TestLab, BDRS, ICHub) to ma3u forks and open PRs, after review.
