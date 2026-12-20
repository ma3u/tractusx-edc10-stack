# Contribution plan: EDC 1.0 and Industry Core tests

Status 20 Dec 2026. The work sits in public forks and repos of `ma3u`. From now on it goes upstream as a
**Sopra Steria contribution** under Apache 2.0, see [Sopra Steria as the contributor](#sopra-steria-as-the-contributor).
Upstream so far:

- [bpn-did-resolution-service#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (item 2)
  is open and waits for review. Since 18 Dec its commits carry the Sopra Steria address and headers, and all checks
  are green, `eclipsefdn/eca` included.
- From the move to EDC 1.0.0 (19 Dec): IdentityHub's TCK tests fail with DCP TCK 1.3.0
  ([IdentityHub#1388](https://github.com/eclipse-edc/IdentityHub/issues/1388), fix in
  [IdentityHub#1389](https://github.com/eclipse-edc/IdentityHub/pull/1389), open, CI waits for a maintainer), and
  DCP TCK 1.3.0 declares an unused Titanium JSON-LD 2.0.0 that breaks runtimes embedding the TCK
  ([dcp-tck#257](https://github.com/eclipse-dataspacetck/dcp-tck/issues/257), open).
- [tractusx-edc#3198](https://github.com/eclipse-tractusx/tractusx-edc/pull/3198) (item 24) was closed by Lars on
  18 Dec: [#3210](https://github.com/eclipse-tractusx/tractusx-edc/pull/3210) makes it obsolete, and he prefers to
  drop DSP 0.8 altogether ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)).
- The EDC team answered our question on a Tractus-X profile in
  [Connector discussion #6341](https://github.com/eclipse-edc/Connector/discussions/6341) on 9 Dec: it is the intended
  shape for EDC 1.0.
- **Decision, 20 Dec: no Tractus-X EDC release on EDC 1.0, only the Tractus-X profile** on the upstream EDC images
  (route B in [Two routes](#two-routes)). The profile is the biggest change of the migration. Our Tractus-X EDC fork
  stays the test reference and the source of findings; its PR series (route A) is no longer offered.
- Two issues on the upstream image, opened 9 Dec:
  [eclipse-cfm/platform-images#26](https://github.com/eclipse-cfm/platform-images/issues/26) (health check) and
  [#27](https://github.com/eclipse-cfm/platform-images/issues/27) (DSP settings for the virtual control plane).

This page says what goes where, in which order, and what to agree with the maintainers first.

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
- **Every commit is signed off** (`git commit -s`) by `Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>`,
  the address that holds the ECA. The `eclipsefdn/eca` check must be green.
- **Every touched file names Sopra Steria** in its license header (below).

## Sopra Steria as the contributor

The work relates to professional work on data spaces, so the IP belongs to Sopra Steria (Lars Geyer-Blaumeiser's mail
of 7 Dec, Sopra Steria Open Source Policy sections 4.2 and 4.4). Agreed with the Group OSPO (meeting and mail of
15 Dec, Sébastien Dinot):

- **Contributor and licence:** Sopra Steria contributes to Eclipse under Apache 2.0. The decision lies with the German
  legal entity: Sopra Steria Germany, through the CTO Germany (Ganen Sethupathy).
- **Address:** commits, sign-off and the ECA use the professional address `matthias.buchhorn@sopra.com`, not the
  private address. The Eclipse Foundation signs one ECA per person, tied to the professional address.
- **Headers:** the copyright holder is Sopra Steria, the author may be named. In Tractus-X syntax
  (`Copyright (c) <year> <legal entity>`):
  - a changed upstream file gets one more line: `Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/`;
  - a new file gets that line next to `Contributors to the Eclipse Foundation`, plus
    `Author: Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>`.
  - [tools/sopra-steria-header.py](tools/sopra-steria-header.py) does both, idempotently, and runs as the exec step of
    `git rebase <base> -x ...` over a branch.
  - tractusx-edc's checkstyle header (`resources/java.header`, for `.java` and `.kts`) allows only copyright lines
    before the NOTICE paragraph, so the `Author:` line fails `checkstyleMain` there. New files in the fork carry the
    Sopra Steria copyright line without the author line (since 20 Dec); the tool must skip the author line for
    tractusx-edc before the wave 2 rewrite.
- **OSPO paperwork:** one contribution request form per open source project, asked as a recurring contribution (the
  beneficiary, the project and the context stay the same). If the Eclipse Foundation asks for a company CLA, it goes
  to the agency manager with the Group OSPO in copy.
- **No warranty:** it is a free contribution. Sopra Steria gives no guarantees; review and maintenance lie with the
  open source community under the projects' governance.
- **Cooperation:** Sopra Steria is interested in working with the community in funded projects, e.g. IPCEI-AI and
  Dataspace Hub Germany.

State, 20 Dec:

| Step | State |
|---|---|
| Wave 1 branches re-authored and headers added (items 1–5, see [contrib/](contrib/README.md)) | done; pushed to the forks (18 Dec), old heads kept locally as `refs/backup/web-de/<branch>` |
| `matthias.buchhorn@sopra.com` on the Eclipse account, ECA valid, GitHub `ma3u` linked; the address verified on GitHub | done 18 Dec (ECA 3.1 valid until 18 Dec 2029) |
| Approval by Sopra Steria Germany | given 18 Dec by Ganen Sethupathy (CTO Germany) |
| Contribution request forms (OSPO) | open (Matthias) |
| Push the rewritten branches, revalidate `eclipsefdn/eca` on #560 | done 18 Dec: all checks of #560 green |
| Wave 2: move the fork to the final EDC 1.0 release, then contribute | EDC 1.0.0 released 18 Dec; fork and stack on 1.0.0 (branches `edc-1.0.0`), checks in [issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2). 20 Dec: connectors on PostgreSQL and Vault (three fixes in the fork), TestLab and ICHub re-run; Bruno not yet |

The ECA check on #560 is green: wave 1 can go on (items 1, 3–8 and 27 are not opened yet).

## Evidence

**On the final EDC 1.0.0** (20 Dec, branch `edc-1.0.0`, connectors on PostgreSQL and HashiCorp Vault): `e2e.sh`
18 / 18, also after a restart of all three connectors; DCP TCK 1.3.0 and 1.2.2 against IdentityHub and IssuerService
95 / 95 each; DPS TCK 1.3.4 33 passed, 0 failed, 7 known siglet cases; the Tractus-X profile on the upstream image
`ghcr.io/eclipse-edc/controlplane:1.0.0` 45 / 45 policy cases and the gate 11 / 11; TestLab `tck.sh` 4 / 4,
`cx0126.sh` all suites, `smoke.sh` 16 passed, 1 failed, 1 skipped (item 27); the ICHub journey 10 / 10 and its MCP
add-on. The Bruno collections are not re-run on 1.0.0 yet.

The full regression on the local stack (`edc-1.0-stack`, EDC 1.0.0-RC8, 4 Dec) is green, and the same suites run in CI on every push (run #10 on 4 Dec: 512 passed, 0 failed, 1 skipped):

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
| 27 | Finding: on EDC 1.0.0 with SQL stores a participant can't negotiate with itself. `edc_contract_agreement` is `UNIQUE (agr_agreement_id, agr_participant_context_id)`, so the provider side of a negotiation inside one participant context fails; the in-memory store allows it. TestLab's `dataplane-callback` smoke test does exactly that (engine connector to its own DSP endpoint) | tractusx-testlab (a second participant as the partner); possibly upstream Eclipse EDC: Connector (memory and SQL store disagree) | `smoke.sh` on the stack, 20 Dec | issue, target to decide | - |

Notes:

- **Item 1** passes against the 0.12.3 umbrella and against EDC 1.0. It doesn't depend on the SDK work.
- **Item 2** is backward compatible: the presentation format follows the data model version. Without it, no EDC 1.0 participant can use BDRS. That makes it the first building block of the migration.
- **Items 3–5** come out of one local commit and are split by topic for review.
- **Items 6–8:** search for duplicates first. Each issue needs the exact versions (reproduced on IdentityHub and IssuerService 1.0.0-RC8: reproduce again on 1.0.0 before opening; BDRS from the 0.7.0 line with the VCDM 2.0 fix), steps to reproduce from the Bruno requests, the expected and the actual result.

## Wave 2: the EDC 1.0 migration as the Tractus-X profile (agree first)

**Timing:** Eclipse EDC 1.0.0 was released on 18 Dec 2026. The profile runs on the upstream release image
`ghcr.io/eclipse-edc/controlplane:1.0.0`. Our Tractus-X EDC fork moved to EDC 1.0.0 on branch `edc-1.0.0` and
stays the reference the profile is tested against. Nothing from the release candidates goes upstream. What is verified on 1.0.0 and what is still open:
[issue #2](https://github.com/ma3u/tractusx-edc10-stack/issues/2).

**The maintainers' roadmap** (Lars Geyer-Blaumeiser, EDC workshop at the Community Days and mail of 7 Dec), and where
our work fits:

| # | Maintainers' step | Our pieces |
|---|---|---|
| 1 | Update to upstream 1.0.0 without loss of functionality: (a) backport the data plane and reimplement it on the DPS API; (b) Management API v3 backport or straight to v4/v5; (c) drop DSP 0.8 ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)); (d) check the extensions against upstream changes | (d): what breaks, found by porting our fork (PRs 9–16 of route A, now a reference only). (b): the SDK dialect targets v4 (items 17, 18); the profile's participant serves v5. (c): the profile speaks DSP 2025-1 only, as #2840 wants. (a): not covered, see below. |
| 2 | Adopt upstream mechanisms: downstream functionality as CEL snippets; upstream features such as the BPNL from the stored credentials | Route B: the profile and its CEL policy set (item 23), 45 / 45 policy cases |
| 3 | Decide the runtime strategy: the upstream single runtime, or an own runtime with the features the X-initiatives need (e.g. connector discovery) | Route B: the upstream image with the Tractus-X profile, no own distribution (decided 20 Dec; the EDC team's intended shape) |
| 4 | Design a data plane without the gateway/proxy ("secret door"); the upstream siglet approach will most likely not fit IT infrastructures with standard IP policies | Not solved by us. Our fork uses siglet and a small proxy only to keep the stack testable. We offer the test suites and our findings for the design; the design itself is the maintainers' lead. |

Lars is clear that there is no Catena-X relevant solution without the data plane. So the profile and the test suites
are offered as groundwork for steps 2 and 3, and the fork's findings for step 1(d), not as a finished migration.

- **State of upstream Tractus-X EDC** (checked 20 Dec in `gradle/libs.versions.toml` of each tag): Tractus-X EDC
  0.12.0–0.12.4 build on Eclipse EDC 0.15.1 (0.12.4, 18 Dec: a security fix), Tractus-X EDC 0.13.0 (27 Aug) on
  Eclipse EDC 0.17.0, and main (Tractus-X EDC 0.14.0-SNAPSHOT) on Eclipse EDC 0.18.2 since 1 Dec
  ([#2933](https://github.com/eclipse-tractusx/tractusx-edc/issues/2933)). No issue for EDC 1.0 exists yet.
- **Related:** [#2839](https://github.com/eclipse-tractusx/tractusx-edc/issues/2839), "Adapt test cases to use
  management api v4", was closed on 18 Dec by [#3209](https://github.com/eclipse-tractusx/tractusx-edc/pull/3209).
- **Step 1:** open an issue or discussion in upstream Tractus-X EDC, "Migration to Eclipse EDC 1.0", that proposes the
  Tractus-X profile on the upstream images instead of a Tractus-X EDC release (item 23), with the profile and this
  stack as references.
  - The evidence of what breaks is our Tractus-X EDC fork on EDC 1.0.0,
    [ma3u/tractusx-edc `edc-1.0.0`](https://github.com/ma3u/tractusx-edc/tree/edc-1.0.0): 50 commits, 292 files,
    +7727 / −3170. It has passed the suites above.
  - Ask for the owner, the repository that carries the profile, and where what still needs code goes.
- **Route A, for reference only:** the series our fork would split into. Not offered since 20 Dec; kept here because
  it lists what changed for each Tractus-X EDC extension.

| # | PR | Main commits |
|---|---|---|
| 9 | Migration analysis (docs) and build aliases for the consolidated EDC 1.0 modules | `bffdd33b`, `ccdb6f43` |
| 10 | SPI layer and DSP 0.8 backport on EDC 1.0 dsp-lib, Jackson 3 | `292079fc`, `fa421a54`, `f43597d8`, `55654443` (Jackson 2.23.0), Jackson 3 chores |
| 11 | Policy: compile against 1.0, `DataUsageEndDefinition` in the policy monitor, list right operands (`RightOperandValues`), validator lookups without a participant context | `690c97a7`, `f16b1df4`, `46d988a5`, `c7cb84be` |
| 12 | DCP: Catena-X scopes as Eclipse EDC DCP scopes, trusted issuers on the dataspace profiles, STS per participant context, expired cached presentations | `5ecd27ad`, `358c8ae2`, `c9f001bd`, `169db154`, `a99c26f0`, `f2e4137e` |
| 13 | EDR: store and SQL index on 1.0, EDR API on Management API v4/v5, token from the consumer's data plane | `9abd4362` … `1b570967` |
| 14 | Agreements retirement (native 1.0), connector discovery on v4/v5, retire the data flow properties provider (breaking) | `52790de9`, `d1076df3`, `0534afb5` |
| 15 | Schema migration to EDC 1.0, runtime on the single participant base; on 1.0.0 the launcher selects the SQL and Vault features, and `V1_12_0` adds the tables of the newer upstream stores | `c660be28`, `c79c5516`; on `edc-1.0.0`: `a9ee2243`, `11680212` |
| 16 | DSP and DCP TCK runs against the 1.0 runtime (could also help with #2839) | `c006ac86`, `e378f776` |

- **The two EDC 1.0 fixes:**
  - The list-operand fix (`46d988a5`) and the presentation cache fix (`f2e4137e`) only bite on EDC 1.0. That's why they belong to the series.
  - Before Thursday, check whether 0.18.2 shows the same behaviour. If it does, they become two small standalone bug-fix PRs in wave 1.

- **Not in the series: the data plane.** Upstream Eclipse EDC 1.0 removed the data-plane framework, `data-plane-spi`
  and the legacy signalling; only DPS 1.0 remains. The Tractus-X data plane, its proxy, public API v2 and token refresh
  have no base left. Our fork uses siglet for the tokens and a small proxy that sets `Edc-Bpn`. A Tractus-X data plane
  on DPS is a maintainer decision of its own (options A, B and C in
  [ANALYSIS.md](https://github.com/ma3u/tractusx-edc/blob/edc-1.0/docs/edc-1.0-migration/ANALYSIS.md)).

### Two routes

- **Route A, port Tractus-X EDC to 1.0:** the PR series 9–16 above. Tractus-X EDC stays a distribution. Not pursued
  (20 Dec).
- **Route B, the Tractus-X profile on the upstream image: the route we take** (20 Dec). No Tractus-X EDC release.
  Confirmed by the EDC team on 9 Dec ([#6341](https://github.com/eclipse-edc/Connector/discussions/6341)).
  - Dataspace settings are configuration: profile, vocabulary, trusted issuer, DCP scopes, cached JSON-LD contexts.
  - Policies are CEL expressions. Upstream adds a loader from configuration
    ([#6345](https://github.com/eclipse-edc/Connector/issues/6345)); partners and partner groups stay a seed per participant.
  - What still needs code (presentation cache, connector discovery, DID self-registration) is proposed to upstream
    Eclipse EDC first. Only what upstream declines would go into a small image built from the upstream BOM (item 25).
  - In this stack: participant `plain` on the upstream release image `ghcr.io/eclipse-edc/controlplane:1.0.0`
    (before 20 Dec: `eclipse-cfm/platform-images/controlplane`), 45 / 45 policy cases, gate 11 / 11.
    Source: [tractusx-profile/](tractusx-profile/README.md).
- Route B makes most of PRs 11 and 12 profile data instead of code. Which repository carries the profile is the
  maintainers' decision.

| # | Piece for route B | Upstream target | Source in our forks | Type | State |
|---|---|---|---|---|---|
| 23 | The Tractus-X profile: `profile.env`, the CEL policy set (28 left operands), the partner seed | upstream Tractus-X: tractusx-edc, or a repository of its own | [tractusx-profile/](tractusx-profile/) | proposal in the step 1 issue | runs in this stack |
| 24 | The token interceptor tells DSP 0.8 by the message, not by `/2025-1` in the URL, so any profile name works | tractusx-edc | ma3u/tractusx-edc `edc-1.0` (`63d0b64a`), on upstream `main` as `fix/token-interceptor-profile-name` | PR [#3198](https://github.com/eclipse-tractusx/tractusx-edc/pull/3198), closed | superseded by [#3210](https://github.com/eclipse-tractusx/tractusx-edc/pull/3210) and the DSP 0.8 removal ([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)); keep only in the fork |
| 25 | An image with what upstream declines of the remaining code, built from the upstream BOM | tractusx-edc | to build only if needed | after 23 | upstream first |
| 26 | `/v5/celexpressions/test` accepts any right operand, not only a string ([#6346](https://github.com/eclipse-edc/Connector/issues/6346)) | upstream Eclipse EDC: Connector | - | - | fixed upstream in 1.0.0; `seed.py test` sends lists as lists |

Follow-ups in the profile once upstream lands its part:

- [#6347](https://github.com/eclipse-edc/Connector/issues/6347) is in 1.0.0: set operators bind the right operand as a
  list. A comma separated string stays one element, so the CEL expressions keep the split and apply it to every element
  (done 20 Dec; 3 of the 45 cases failed before).
- Load the CEL expressions from configuration: [#6345](https://github.com/eclipse-edc/Connector/issues/6345) is in
  1.0.0, not tried yet.
- Rename the profile after item 24; remove the probably redundant `edc.iam.trustedissuer.cx.id`. Each needs a test run
  of the gate. (`edc.dsp.callback.virtual` replaces `web.http.protocol.virtual`: done.)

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
