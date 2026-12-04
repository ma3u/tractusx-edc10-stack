# Contribution plan: EDC 1.0 and Industry Core tests

Status 4 Dec 2026. The work sits in public forks and repos of `ma3u`. One PR is open in upstream Tractus-X:
[bpn-did-resolution-service#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (item 2).
Nothing else has been proposed yet. This page says what goes where, in which order, and what to agree with the
maintainers first.

## Terms

"Upstream" depends on where you stand, so this page always names it:

- **Upstream Eclipse EDC:** [eclipse-edc](https://github.com/eclipse-edc) (Connector, IdentityHub, IssuerService).
  It is the upstream of Tractus-X EDC.
- **Upstream Tractus-X EDC:** [eclipse-tractusx/tractusx-edc](https://github.com/eclipse-tractusx/tractusx-edc),
  downstream of Eclipse EDC and the upstream of our fork. The other `eclipse-tractusx` repositories (BDRS, TestLab,
  SDK, Industry Core Hub, umbrella, starter kit) are **upstream Tractus-X** in the same sense.
- **Our forks:** the `ma3u` repositories, the private downstream of Tractus-X EDC. The code is there today.

## Principles

- **Small PRs, one topic each.** No single "EDC 1.0" mega PR.
- **Issue or discussion before code** where the maintainers have to decide something: a migration, a new API dialect, a new place for collections.
- **Independent pieces go first.** Whatever works on today's releases can be reviewed now. Whatever needs EDC 1.0 waits for the migration decision.
- **Every commit is signed off** (`git commit -s`). The author is `ma3u` and the email is the one on the Eclipse account. The `eclipsefdn/eca` check must be green.

## Prerequisite: the ECA

- The last PR to upstream Eclipse EDC, [eclipse-edc/Connector#6211](https://github.com/eclipse-edc/Connector/pull/6211), had `eclipsefdn/eca` failing. That was before the account email change.
- The PR is closed: a maintainer pointed to issue [#6210](https://github.com/eclipse-edc/Connector/issues/6210). It can't serve as the test, because re-running checks on a closed PR doesn't help.
- **Check:** sign in at https://accounts.eclipse.org, confirm the ECA is valid and the GitHub user `ma3u` is linked.
- The first PR of wave 1 then shows whether the check passes.

## Evidence

The full regression on the local stack (`edc-1.0-stack`, EDC 1.0.0-RC8) is green, and the same suites run in CI on every push (run #10 on 4 Dec: 512 passed, 0 failed, 1 skipped):

| Suite | Result |
|---|---|
| E2E, offer to data and refusals (`e2e.sh`) | 18 / 18 |
| Tractus-X EDC E2E TCK via TestLab (`tck.sh`) | 4 / 4 |
| TestLab connector-dtr-smoke (`smoke.sh`) | 17 passed, 1 skipped |
| TestLab CX-0126 suites (`cx0126.sh`) | all suites pass |
| ICHub journey (`ichub-journey.sh`) | all checks pass |
| DCP TCK 1.2.2 against IdentityHub and IssuerService (`dcp-tck.sh`) | 19 / 19, 35 / 35, 41 / 41 |
| Bruno: data exchange | 18 requests, 41 / 41 tests |
| Bruno: Industry Core (CX-0126, CX-0127, partner, BOM as planned, serialized parts, negotiation step by step, registry API, Unique ID Push) | 148 requests, 330 / 330 tests (`bru run -r --env edc10-local --sandbox safe`, 4 Dec) |
| Bruno: onboarding and identity | 33 requests, 80 / 80 tests |

Details: [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md).

## Wave 1: works on today's releases, can go now

| # | Piece | Upstream target | Source in our forks | Type | Size |
|---|---|---|---|---|---|
| 1 | CX-0126 part type twin, PartTypeInformation and TC-17 (specific asset id visibility) | upstream Tractus-X: [eclipse-tractusx/tractusx-testlab](https://github.com/eclipse-tractusx/tractusx-testlab) | ma3u/tractusx-testlab `b2d74f2` | PR | 3 cases, +605 |
| 2 | BDRS accepts VCDM 2.0 presentations (JOSE) and reads VCDM 2.0 bitstring status lists | upstream Tractus-X: [eclipse-tractusx/bpn-did-resolution-service](https://github.com/eclipse-tractusx/bpn-did-resolution-service) | ma3u/bpn-did-resolution-service `feat/vcdm2-presentations` (2 commits) | PR [#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560), open | +331 |
| 3 | ICHub: the registry returns `supplementalSemanticIds: []` but rejects it on write, so re-sharing a twin fails | upstream Tractus-X: [eclipse-tractusx/industry-core-hub](https://github.com/eclipse-tractusx/industry-core-hub) | part of `52cd1061` | bug-fix PR | small |
| 4 | ICHub: `provider.connector.require_https` switch (default `true`) for local http stacks | industry-core-hub | part of `52cd1061` | PR | small |
| 5 | ICHub: HIGH dependency findings (anyio, certifi, cryptography, urllib3, …; remove the unused python-jose and ecdsa) | industry-core-hub | `52cd1061`, `1ceccd8b` without the SDK branch pin | PR | small |
| 6 | Finding: IssuerService approves an issuance without attested claims, then retries the mapping up to 80 times while the holder stays `REQUESTED` | upstream Eclipse EDC: [eclipse-edc/IdentityHub](https://github.com/eclipse-edc/IdentityHub) | onboarding collection, folder 03 | issue | - |
| 7 | Finding: the issuer admin API can't delete a holder whose id is a DID (`%3A` in the path gives 400/404) | upstream Eclipse EDC: eclipse-edc/IdentityHub | onboarding collection | issue | - |
| 8 | Finding: the BDRS management API stores a malformed BPN (204) | upstream Tractus-X: bpn-did-resolution-service | onboarding collection, folder 03 | issue | - |

Notes:

- **Item 1** passes against the 0.12.3 umbrella and against EDC 1.0. It doesn't depend on the SDK work.
- **Item 2** is backward compatible: the presentation format follows the data model version. Without it, no EDC 1.0 participant can use BDRS. That makes it the first building block of the migration.
- **Items 3–5** come out of one local commit and are split by topic for review.
- **Items 6–8:** search for duplicates first. Each issue needs the exact versions (IdentityHub and IssuerService 1.0.0-RC8; BDRS from the 0.7.0 line with the VCDM 2.0 fix), steps to reproduce from the Bruno requests, the expected and the actual result.

## Wave 2: the EDC 1.0 migration (agree first, then a PR series)

- **State of upstream Tractus-X EDC:** `eclipse-tractusx/tractusx-edc` main is on Eclipse EDC 0.18.2. Issue [#2933](https://github.com/eclipse-tractusx/tractusx-edc/issues/2933), the 0.18.2 integration, was closed on 1 Dec. No issue for EDC 1.0 exists yet.
- **Related:** issue [#2839](https://github.com/eclipse-tractusx/tractusx-edc/issues/2839), "Adapt test cases to use management api v4" (open, assigned).
- **Step 1:** open an issue or discussion in upstream Tractus-X EDC, "Migration to Eclipse EDC 1.0", that offers our fork as a reference.
  - The fork is [ma3u/tractusx-edc `edc-1.0`](https://github.com/ma3u/tractusx-edc/tree/edc-1.0): 44 commits, 280 files, +7182 / −3061.
  - It has passed all the suites above.
  - Ask for the target release, the owner, and whether a PR series is welcome.
- **Step 2:** if yes, a series in this order. It follows the port branches, and each PR builds and tests on its own.

| # | PR | Main commits |
|---|---|---|
| 9 | Migration analysis (docs) and build aliases for the consolidated EDC 1.0 modules | `bffdd33b`, `ccdb6f43` |
| 10 | SPI layer and DSP 0.8 backport on EDC 1.0 dsp-lib, Jackson 3 | `292079fc`, `fa421a54`, `f43597d8`, `55654443` (Jackson 2.23.0), Jackson 3 chores |
| 11 | Policy: compile against 1.0, `DataUsageEndDefinition` in the policy monitor, list right operands (`RightOperandValues`), validator lookups without a participant context | `690c97a7`, `f16b1df4`, `46d988a5`, `c7cb84be` |
| 12 | DCP: Catena-X scopes as Eclipse EDC DCP scopes, trusted issuers on the dataspace profiles, STS per participant context, expired cached presentations | `5ecd27ad`, `358c8ae2`, `c9f001bd`, `169db154`, `a99c26f0`, `f2e4137e` |
| 13 | EDR: store and SQL index on 1.0, EDR API on Management API v4/v5, token from the consumer's data plane | `9abd4362` … `1b570967` |
| 14 | Agreements retirement (native 1.0), connector discovery on v4/v5, retire the data flow properties provider (breaking) | `52790de9`, `d1076df3`, `0534afb5` |
| 15 | Schema migration to EDC 1.0, runtime on the single participant base | `c660be28`, `c79c5516` |
| 16 | DSP and DCP TCK runs against the 1.0 runtime (could also help with #2839) | `c006ac86`, `e378f776` |

- **The two EDC 1.0 fixes:**
  - The list-operand fix (`46d988a5`) and the presentation cache fix (`f2e4137e`) only bite on EDC 1.0. That's why they belong to the series.
  - Before Thursday, check whether 0.18.2 shows the same behaviour. If it does, they become two small standalone bug-fix PRs in wave 1.

- **Not in the series: the data plane.** Upstream Eclipse EDC 1.0 removed the data-plane framework, `data-plane-spi`
  and the legacy signalling; only DPS 1.0 remains. The Tractus-X data plane, its proxy, public API v2 and token refresh
  have no base left. Our fork uses siglet for the tokens and a small proxy that sets `Edc-Bpn`. A Tractus-X data plane
  on DPS is a maintainer decision of its own (options A, B and C in
  [ANALYSIS.md](https://github.com/ma3u/tractusx-edc/blob/edc-1.0/docs/edc-1.0-migration/ANALYSIS.md)).

## Wave 3: depends on wave 2

| # | Piece | Upstream target | Source in our forks | Type |
|---|---|---|---|---|
| 17 | SDK dialect for EDC 1.0 Management API v4 (working name `neptune`): policies the way v4 validates them, retire/unretire, push destination in `dataplaneMetadata`; plus a variant for the 0.8 line | upstream Tractus-X: [eclipse-tractusx/tractusx-sdk](https://github.com/eclipse-tractusx/tractusx-sdk) | ma3u/tractusx-sdk `feat/edc-1.0-management-api-v4` (6 commits, +2891), `feat/edc-1.0-neptune-0.8.x` | issue first (name, version line), then PR |
| 18 | TestLab binds EDC 1.0 connectors through the new dialect; agreement retirement over v4 | tractusx-testlab | `fff9f16`, `b7d4387`, `c2eba71` | PR after 17 |
| 19 | ICHub on the SDK release with the new dialect (drop the branch pin) | industry-core-hub | rest of `1ceccd8b` | PR after an SDK release |

## Wave 4: collections and the local stack (agree where they live)

| # | Piece | Candidate home in upstream Tractus-X | Question to settle |
|---|---|---|---|
| 20 | Bruno collections: data exchange, Industry Core, onboarding and identity | [tractus-x-umbrella `docs/common/api/bruno`](https://github.com/eclipse-tractusx/tractus-x-umbrella/tree/main/docs/common/api/bruno) (has the data-exchange and IdentityHub collections today); ICHub `docs/api/bruno`; or tutorial-resources | Our collections are Bruno 3 OpenCollection YAML, generated by `tools/generate.py`. The umbrella uses classic `.bru` files. Which format and which repo? Collections for EDC 1.0 fit only once the umbrella ships EDC 1.0. Until then, keep them in the ma3u repos and link them from the docs. |
| 21 | Docker Compose stack for EDC 1.0 with IdentityHub, IssuerService, BDRS, DTR, ICHub and the test scripts | [tractusx-starter-kit](https://github.com/eclipse-tractusx/tractusx-starter-kit) (Docker Compose, v0.0.1) | Is an "EDC 1.0 preview" profile welcome there, or does it stay a standalone repo? |
| 22 | CX-0127 (serialized parts, BOM as built, usage as built) and CX-0126 BOM-as-planned checks as TestLab cases | tractusx-testlab | Today they exist only as Bruno tests. Port them to the TCK format once item 1 is merged. |

## Not ready yet

- PCF, CCM and Ecopass through ICHub.
- Serialized parts through ICHub.
- BDRS against a 0.12.3 participant.

## For Stuttgart (Thu 3 / Fri 4 Dec)

Questions for Stephan Bauer and the maintainers:

1. Owners for Eclipse EDC 1.0 in upstream Tractus-X EDC: Lars (lgblaumeiser), Mathias (matbmoser), Andrii (AndrYurk), the GitHub contributors? Is there a plan or timeline, and is a PR series from our fork welcome (wave 2)?
2. Reviewers: who reviews tractusx-edc, the SDK and TestLab? Can Stephan be named as reviewer for the Industry Core tests?
3. Where should the Bruno collections live, and in which format (item 20)?
4. Is the SDK dialect name and version line OK (item 17)?
5. Is an EDC 1.0 profile in the starter kit wanted (item 21)?
6. The data plane: who builds a Tractus-X data plane on DPS 1.0, and in which repository?

The branches and texts for wave 1 are ready in [contrib/](contrib/README.md). After the answers, open wave 1 in this order: 2 (BDRS), 1 (TestLab), 6–8 (issues), 3–5 (ICHub). Then wave 2.
